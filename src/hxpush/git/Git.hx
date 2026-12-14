package hxpush.git;

import hxpush.secrets.Redact;
import sys.io.Process;
import sys.thread.Deque;
import sys.thread.Thread;

typedef GitResult = {
	var code:Int;
	var out:String;
	var err:String;
}

typedef RemoteRepo = {
	var host:String;
	var path:String;
}

/**
	Thin wrapper over the user's own `git`. This is how the tool gets the user's configured identity,
	SSH keys and credential helpers without handling them.

	Rules:
	- Always `git -C <dir>`; never change the process working directory.
	- Never pass secrets as arguments (they show up in process lists).
	- Never log command output that could contain a token. Run output through hxpush.secrets.Redact first.
**/
class Git {
	public final dir:String;

	var checked = false;

	static final LFS = [
		"git-lfs clean -- %f", "git-lfs smudge -- %f", "git-lfs smudge --skip -- %f", "git-lfs filter-process",
		"git-lfs filter-process --skip"
	];

	public function new(dir:String)
		this.dir = dir;

	public function run(args:Array<String>):GitResult {
		var r = exec(args);
		return {code: r.code, out: StringTools.rtrim(r.out.toString()), err: r.err};
	}

	function exec(args:Array<String>):{code:Int, out:haxe.io.Bytes, err:String} {
		if (!checked && ["config", "rev-parse", "check-ref-format"].indexOf(args[0]) < 0) {
			refuseForeignPrograms();
			checked = true;
		}
		Sys.putEnv("GIT_TERMINAL_PROMPT", "0");
		var safe = [
			"-C", dir, "-c", "core.fsmonitor=false", "-c", "log.showSignature=false", "-c", "protocol.ext.allow=never"
		];
		var p = new Process(hxpush.secrets.Exec.locate("git"), safe.concat(args));
		#if !eval
		p.stdin.close(); // under eval this makes exitCode() throw process_exit now and then
		#end
		var errors = new Deque<String>();
		Thread.create(() -> errors.add(p.stderr.readAll().toString()));
		var out = p.stdout.readAll();
		var err = errors.pop(true);
		var code = p.exitCode();
		p.close();
		return {code: code, out: out, err: StringTools.rtrim(err)};
	}

	/** A zip of the files at `ref`, without what .gitattributes marks export-ignore. `folder` limits it to a subfolder. **/
	public function archive(ref:String, folder = ""):haxe.io.Bytes {
		var r = exec(["archive", "--format=zip", "--", folder == "" ? ref : '$ref:$folder']);
		if (r.code != 0)
			throw Redact.scrub('git archive failed: ${r.err}');
		return r.out;
	}

	/** Contents of a file at `ref`, or null when it is not there. **/
	public function show(ref:String, path:String):Null<String> {
		var r = exec(["show", '$ref:$path']);
		return r.code == 0 ? r.out.toString() : null;
	}

	public function unstage(paths:Array<String>):Void
		run(["reset", "-q", "--"].concat(paths));

	function refuseForeignPrograms():Void {
		var programs = ~/^(filter\..+\.(clean|smudge|process)|core\.(sshcommand|askpass|gitproxy)|gpg\.(.+\.)?program|credential\.(.+\.)?helper|diff\.external|diff\..+\.(textconv|command)|core\.alternaterefscommand|remote\..+\.(uploadpack|receivepack)|merge\..+\.driver)$/i;
		for (line in run(["config", "--show-scope", "--list"]).out.split("\n")) {
			var tab = line.indexOf("\t");
			var scope = line.substr(0, tab);
			if (scope != "local" && scope != "worktree")
				continue;
			var equals = line.indexOf("=", tab);
			var key = line.substring(tab + 1, equals < 0 ? line.length : equals);
			if (programs.match(key) && !(StringTools.startsWith(key, "filter.lfs.") && LFS.indexOf(line.substr(equals + 1)) >= 0))
				throw 'This folder\'s git settings start a program ($key). If you set that yourself, move it to your global git settings.';
		}
	}

	/** Hook scripts git would run here, by name, with a digest of each. **/
	public function hooks():Array<{name:String, digest:String}> {
		var found:Array<{name:String, digest:String}> = [];
		var r = run(["rev-parse", "--git-path", "hooks"]);
		if (r.code != 0 || r.out == "")
			return found;
		var folder = haxe.io.Path.isAbsolute(r.out) ? r.out : haxe.io.Path.join([dir, r.out]);
		if (!sys.FileSystem.exists(folder) || !sys.FileSystem.isDirectory(folder))
			return found;
		var names = sys.FileSystem.readDirectory(folder);
		names.sort(Reflect.compare);
		for (name in names) {
			var file = '$folder/$name';
			if (!StringTools.endsWith(name, ".sample") && !sys.FileSystem.isDirectory(file))
				found.push({name: name, digest: haxe.crypto.Sha256.make(sys.io.File.getBytes(file)).toHex()});
		}
		return found;
	}

	public function isValidBranchName(branch:String):Bool
		return branch != "" && !StringTools.startsWith(branch, "-") && run(["check-ref-format", 'refs/heads/$branch']).code == 0;

	function must(args:Array<String>):String {
		var r = run(args);
		if (r.code != 0)
			throw Redact.scrub('git ${args[0]} failed: ${r.err == "" ? r.out : r.err}');
		return r.out;
	}

	public function isRepo():Bool
		return run(["rev-parse", "--is-inside-work-tree"]).code == 0;

	public function currentBranch():String
		return run(["rev-parse", "--abbrev-ref", "HEAD"]).out;

	public function isClean():Bool
		return run(["status", "--porcelain", "--ignore-submodules=dirty"]).out == "";

	/** Nearest tag reachable from HEAD that matches the glob. **/
	public function lastTag(glob = "*"):Null<String> {
		var r = run(["describe", "--tags", "--abbrev=0", "--match", glob]);
		return r.code == 0 ? r.out : null;
	}

	public function tagExists(tag:String):Bool
		return run(["rev-parse", "--quiet", "--verify", 'refs/tags/$tag']).code == 0;

	public function isValidTagName(tag:String):Bool
		return !StringTools.startsWith(tag, "-") && run(["check-ref-format", 'refs/tags/$tag']).code == 0;

	/** Commit subjects since `since` (a tag), newest first. Feed these to ReleaseNotes.build. **/
	public function subjectsSince(since:Null<String>):Array<String> {
		var range = since == null ? "HEAD" : '$since..HEAD';
		var r = run(["log", range, "--no-merges", "--pretty=format:%s"]);
		return r.out == "" ? [] : r.out.split("\n");
	}

	public function remoteUrl(name = "origin"):Null<String> {
		var r = run(["remote", "get-url", name]);
		return r.code == 0 ? r.out : null;
	}

	public function add(paths:Array<String>):Void
		must(["add", "--"].concat(paths));

	public function commit(message:String):Void
		must(["commit", "-m", message]);

	/** Commits one file and nothing else that happens to be staged. False when the file has no changes. **/
	public function commitFile(path:String, message:String):Bool {
		if (must(["status", "--porcelain", "--", path]) == "")
			return false;
		add([path]);
		must(["commit", "-m", message, "--", path]);
		return true;
	}

	public function setting(name:String):String
		return run(["config", "--get", name]).out;

	public function tag(name:String, message:String):Void
		must(["tag", "-a", "-m", message, "--", name]);

	/** Puts the release tag on the last commit. A tag already on an older commit is never moved. **/
	public function tagHead(name:String, message:String):Void {
		if (!tagExists(name))
			tag(name, message);
		else if (!isHeadTagged(name))
			throw 'tag $name is already on another commit';
	}

	public function head():String
		return run(["rev-parse", "HEAD"]).out;

	/** True when the tag points at the last commit. **/
	public function isHeadTagged(name:String):Bool {
		var tagged = run(["rev-parse", "--quiet", "--verify", 'refs/tags/$name^{commit}']);
		return tagged.code == 0 && tagged.out == must(["rev-parse", "HEAD"]);
	}

	/** Pushes the branch and the tag together, so the remote gets both or neither. **/
	public function push(remote:String, branch:String, tag:String):Void
		must(["push", "--atomic", "--", remote, 'refs/heads/$branch', 'refs/tags/$tag']);

	/** True when the remote answers, using your own SSH keys or credential helper without asking for anything. **/
	public function canReach(remote = "origin"):Bool {
		Sys.putEnv("GCM_INTERACTIVE", "never");
		var ssh = Sys.getEnv("GIT_SSH_COMMAND");
		if ((ssh == null || ssh == "") && setting("core.sshCommand") == "")
			Sys.putEnv("GIT_SSH_COMMAND", "ssh -o BatchMode=yes -o ConnectTimeout=10");
		return run(["ls-remote", "--heads", "--", remote]).code == 0;
	}

	/** Host and repository path of an https, ssh or scp style remote. Null for anything else, such as a local path. **/
	public static function parseRemote(url:String):Null<RemoteRepo> {
		var web = ~/^(?:https?|ssh|git):\/\/(?:[^\/@]+@)?([^\/:]+)(?::\d+)?\/(.+?)(?:\.git)?\/?$/;
		var scp = ~/^(?:[^\/@:]+@)?([^\/:]{2,}):(?!\/\/)(.+?)(?:\.git)?\/?$/;
		for (re in [web, scp])
			if (re.match(url))
				return {host: re.matched(1), path: re.matched(2)};
		return null;
	}
}
