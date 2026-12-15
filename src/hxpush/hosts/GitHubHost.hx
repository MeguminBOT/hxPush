package hxpush.hosts;

import hxpush.git.Git;
import hxpush.hosts.Connection.Reply;
import hxpush.hosts.GitHost.HostRelease;

/** Release pages on github.com. **/
class GitHubHost implements GitHost {
	static inline var API = "https://api.github.com";

	final repo:String;
	final token:String;

	public function new(repo:String, token:String) {
		this.repo = repo;
		this.token = token;
	}

	/** "owner/name" when the remote is a repository on github.com, otherwise null. **/
	public static function repoOf(remote:Null<String>):Null<String> {
		var parsed = remote == null ? null : Git.parseRemote(remote);
		if (parsed == null || ["github.com", "www.github.com", "ssh.github.com"].indexOf(parsed.host.toLowerCase()) < 0)
			return null;
		return ~/^[A-Za-z0-9_.-]+\/(?!\.\.?$)[A-Za-z0-9_.-]+$/.match(parsed.path) ? parsed.path : null;
	}

	public static function headers(token:String):Map<String, String>
		return Connection.headers("github", token);

	/**
		GitHub does not say what a fine-grained token may do, so this asks for a release without a tag name: refused as
		incomplete when the token may create releases, and as forbidden when it may not.
	**/
	public function check():Void {
		var found = Connection.send('$API/repos/$repo', headers(token));
		switch found.status {
			case 200:
			case 301, 307, 308:
				throw '$repo was renamed or moved on GitHub. Update the address of origin.';
			default:
				throw problem(found);
		}
		var details = parse(found);
		if (details != null && details.archived == true)
			throw '$repo is archived on GitHub, so it cannot get a release';
		var reply = Connection.send('$API/repos/$repo/releases', headers(token), "{}");
		if (reply.status != 422)
			throw problem(reply);
	}

	/** Needs the tag to be there already: without it, GitHub would make the tag itself, on whatever commit is last. **/
	public function createRelease(release:HostRelease):String {
		var existing = find(release.tag);
		if (existing != null)
			return existing;
		var tag = Connection.send('$API/repos/$repo/git/ref/tags/${path(release.tag)}', headers(token));
		if (tag.status == 404)
			throw 'tag ${release.tag} is not on GitHub. Does origin push somewhere else?';
		if (tag.status != 200)
			throw problem(tag);
		var reply = Connection.send('$API/repos/$repo/releases', headers(token), haxe.Json.stringify({
			tag_name: release.tag,
			name: release.tag,
			body: release.bodyMarkdown,
			make_latest: "legacy"
		}));
		if (reply.status != 201)
			throw problem(reply);
		return address(reply);
	}

	function find(tag:String):Null<String> {
		var reply = Connection.send('$API/repos/$repo/releases/tags/${path(tag)}', headers(token));
		return switch reply.status {
			case 200: address(reply);
			case 404: null;
			default: throw problem(reply);
		}
	}

	static function path(tag:String):String
		return [for (part in tag.split("/")) StringTools.urlEncode(part)].join("/");

	function address(reply:Reply):String {
		var release = parse(reply);
		return release != null && Std.isOfType(release.html_url, String) ? release.html_url : 'https://github.com/$repo/releases';
	}

	static function parse(reply:Reply):Dynamic
		return try haxe.Json.parse(reply.body) catch (e:Dynamic) null;

	function problem(reply:Reply):String {
		var body = parse(reply);
		var said:String = body != null && Std.isOfType(body.message, String) ? body.message : "";
		if (reply.status == 401)
			return "GitHub rejected the saved token. It may have expired: connect GitHub again in Accounts.";
		if (said.toLowerCase().indexOf("rate limit") >= 0)
			return "GitHub is limiting requests right now. Try again in a few minutes.";
		if (reply.status == 403 || reply.status == 404)
			return 'The GitHub token cannot create releases in $repo. It needs access to that repository with Contents set to Read and write.'
				+ (said == "" || said == "Not Found" ? "" : ' GitHub said: $said');
		var details:Array<Dynamic> = body != null && Std.isOfType(body.errors, Array) ? body.errors : [];
		var reasons = [for (d in details) if (d != null) Std.isOfType(d.message, String) ? d.message : '${d.field} ${d.code}'];
		return 'GitHub answered with status ${reply.status}' + (said == "" ? "" : ': $said') + (reasons.length == 0 ? "" : ' (${reasons.join(", ")})');
	}
}
