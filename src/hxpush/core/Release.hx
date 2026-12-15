package hxpush.core;

import hxpush.core.Config.ResolvedLibrary;
import hxpush.core.Config.UnfinishedRelease;
import hxpush.core.Manifest.ManifestTools;
import hxpush.core.Pipeline.ReleasePlan;
import hxpush.git.Git;
import hxpush.haxelib.HaxelibClient;
import hxpush.hosts.GitHost;
import hxpush.secrets.Redact;
import sys.FileSystem;
import sys.io.File;

typedef HaxelibLogin = {
	var username:String;
	var hash:String;
	var site:String;
}

/**
	Carries out a release plan from Pipeline.prepare, in its order. Each finished step is recorded, so a release that
	stops part way continues where it stopped when it is run again.
**/
class Release {
	/**
		`hosts` holds a GitHost for each host release step in the plan, by its id.
		`log` gets every line; `onStep`, when given, gets each step as it starts instead of its name as a line.
	**/
	public static function run(plan:ReleasePlan, library:ResolvedLibrary, notes:Null<String>, login:Null<HaxelibLogin>,
			hosts:Map<String, GitHost>, log:String->Void, ?onStep:(number:Int, total:Int, name:String) -> Void):Void {
		if (plan.problems.length > 0)
			throw plan.problems.join("; ");
		var cfg = library.config;
		var git = new Git(cfg.path);
		var submits = Pipeline.has(plan.steps, HaxelibSubmit);
		if (submits && login == null)
			throw "Connect your haxelib account first";
		for (step in plan.steps)
			switch step {
				case HostRelease(id) if (!hosts.exists(id)):
					throw '${Pipeline.label(step, plan.tag)}: that account is not connected';
				default:
			}
		var haxelib = submits ? new HaxelibClient(login.site) : null;

		var progress:UnfinishedRelease = plan.resume ? Config.unfinishedRelease(cfg.path) : null;
		if (progress == null) {
			var text = notes == null || StringTools.trim(notes) == "" ? plan.notesPlain : StringTools.replace(notes, "\r\n", "\n");
			progress = {
				path: cfg.path,
				version: plan.version,
				tag: plan.tag,
				commit: "",
				notes: text,
				markdown: text == plan.notesPlain ? plan.notesMarkdown : text,
				done: []
			};
			if (Pipeline.has(plan.steps, HostRelease("github"))) {
				log("Checking with GitHub");
				hosts.get("github").check();
			}
			if (submits) {
				log("Checking with haxelib");
				var manifest = ManifestTools.load(Config.fileInside(cfg.path, cfg.manifestPath, "manifestPath"));
				manifest.version = plan.version;
				manifest.releasenote = text;
				HaxelibClient.checkZip(git.archive("HEAD", haxe.io.Path.directory(cfg.manifestPath)), manifest);
				haxelib.check(manifest, login.username, login.hash);
			}
			if (cfg.beforeCommand != "") {
				log('Running ${cfg.beforeCommand}');
				if (command(cfg.beforeCommand, cfg.path, log) != 0)
					throw "The command before the release failed, so nothing was released";
			}
		}

		for (i => step in plan.steps) {
			var name = Pipeline.label(step, plan.tag, cfg.updateChangelog);
			if (onStep != null)
				onStep(i + 1, plan.steps.length, name);
			else
				log(name);
			try {
				switch step {
					case WriteFiles:
						writeAndCommit(plan, library, progress);
					case CommitAndTag:
						git.tagHead(plan.tag, 'Release ${plan.version}\n\n${progress.notes}');
					case Push:
						git.push("origin", cfg.branch, plan.tag);
					case HostRelease(id):
						log(hosts.get(id).createRelease({tag: plan.tag, bodyMarkdown: progress.markdown == null ? progress.notes : progress.markdown}));
					case HaxelibSubmit:
						submit(git, cfg.manifestPath, plan, haxelib, login, log);
				}
			} catch (e:Dynamic) {
				var reason = StringTools.trim(Std.string(e));
				if (progress.done.length > 0 && !StringTools.endsWith(reason, "."))
					reason += ".";
				throw Redact.scrub('$name failed: $reason'
					+ (progress.done.length == 0 ? "" : " The steps before it are done: run the release again to finish it."));
			}
			progress.done.push(Pipeline.key(step));
			if (progress.commit == "")
				progress.commit = git.head();
			Config.saveUnfinishedRelease(cfg.path, progress);
		}
		Config.saveUnfinishedRelease(cfg.path, null);

		if (cfg.afterCommand != "") {
			log('Running ${cfg.afterCommand}');
			if (command(cfg.afterCommand, cfg.path, log) != 0)
				log("The command after the release failed. The release itself is done.");
		}
		log('Released ${plan.version}');
	}

	/** Writes haxelib.json and the changelog and commits just those. Puts both files back if the commit fails. **/
	static function writeAndCommit(plan:ReleasePlan, library:ResolvedLibrary, progress:UnfinishedRelease):Void {
		var cfg = library.config;
		var git = new Git(cfg.path);
		var files = [cfg.manifestPath];
		if (cfg.updateChangelog)
			files.push(cfg.changelogPath);
		var before = new Map<String, Null<String>>();
		for (file in files) {
			var full = Config.fileInside(cfg.path, file, file == cfg.manifestPath ? "manifestPath" : "changelogPath");
			before.set(file, FileSystem.exists(full) ? File.getContent(full) : null);
		}
		try {
			var manifestFile = Config.fileInside(cfg.path, cfg.manifestPath, "manifestPath");
			var manifest = ManifestTools.load(manifestFile);
			manifest.version = plan.version;
			manifest.releasenote = progress.notes;
			ManifestTools.save(manifestFile, manifest);
			if (cfg.updateChangelog) {
				var file = Config.fileInside(cfg.path, cfg.changelogPath);
				var old = before.get(cfg.changelogPath);
				var source = old == null || old == "" ? "# Changelog\n\n## [Unreleased]\n" : StringTools.replace(old, "\r\n", "\n");
				var section = '## [${plan.version}] - ${Changelog.today()}\n\n${progress.markdown}';
				var text = Changelog.insertSection(source, section);
				File.saveContent(file, old != null && old.indexOf("\r\n") >= 0 ? StringTools.replace(text, "\n", "\r\n") : text);
			}
			git.add(files);
			git.commit('Release ${plan.version}');
		} catch (e:Dynamic) {
			git.unstage(files);
			for (file => text in before) {
				var full = Config.fileInside(cfg.path, file, file == cfg.manifestPath ? "manifestPath" : "changelogPath");
				if (text == null) {
					if (FileSystem.exists(full))
						FileSystem.deleteFile(full);
				} else
					File.saveContent(full, text);
			}
			throw e;
		}
	}

	static function submit(git:Git, manifestPath:String, plan:ReleasePlan, haxelib:HaxelibClient, login:HaxelibLogin,
			log:String->Void):Void {
		var folder = haxe.io.Path.directory(manifestPath);
		var json = git.show(plan.tag, manifestPath);
		if (json == null)
			throw '$manifestPath is missing at ${plan.tag}';
		var manifest:Manifest = haxe.Json.parse(json);
		if (manifest.version != plan.version)
			throw '$manifestPath at ${plan.tag} has version ${manifest.version}, not ${plan.version}';
		var versions = haxelib.versions(manifest.name);
		if (versions != null && versions.indexOf(manifest.version) >= 0) {
			log('${manifest.name} ${manifest.version} is already on haxelib');
			return;
		}
		var zip = git.archive(plan.tag, folder);
		log('Uploading ${manifest.name} ${manifest.version} (${Math.ceil(zip.length / 1024)} KB)');
		log(haxelib.submit(zip, manifest, login.username, login.hash));
	}

	/** Runs one of the library's own commands in its folder through the system shell. Returns the exit code. **/
	static function command(line:String, dir:String, log:String->Void):Int {
		var shell = Sys.systemName() == "Windows" ? 'cd /d "$dir" && $line' : "cd -- '" + StringTools.replace(dir, "'", "'\\''") + "' && " + line;
		var p = new sys.io.Process(shell);
		p.stdin.close();
		var errors = new sys.thread.Deque<String>();
		sys.thread.Thread.create(() -> errors.add(p.stderr.readAll().toString()));
		var out = p.stdout.readAll().toString() + errors.pop(true);
		var code = p.exitCode();
		p.close();
		for (text in StringTools.rtrim(out).split("\n"))
			if (StringTools.trim(text) != "")
				log(Redact.scrub(StringTools.rtrim(text)));
		return code;
	}
}
