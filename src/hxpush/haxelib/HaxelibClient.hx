package hxpush.haxelib;

typedef LibrarySummary = {
	var name:String;
	var latestVersion:String;
}

typedef LibraryList = {
	var libraries:Array<LibrarySummary>;
	var warning:String;
}

/**
	Everything that talks to lib.haxe.org (or a custom haxelib server), over Haxe remoting.

	Login checks and listing work. Submitting is not implemented.
**/
class HaxelibClient {
	final url:String;

	public function new(url = "https://lib.haxe.org/api/3.0/index.n")
		this.url = url;

	/** The server only ever receives this hash, never the password. It is as sensitive as the password. **/
	public static function hashPassword(password:String):String
		return haxe.crypto.Md5.encode(password);

	public function userExists(username:String):Bool
		return call("isNewUser", [username]) == false;

	/** Valid yes/no only. **/
	public function loginIsValid(username:String, passwordHash:String):Bool
		return call("checkPassword", [username, passwordHash]) == true;

	/**
		The API only lists libraries the user owns, so co-developed ones are read from the profile page. When the page
		cannot be read, the owned ones are returned with a warning.
	**/
	public function listLibraries(username:String):LibraryList {
		var user:Dynamic = call("user", [username]);
		var names:Array<String> = [for (name in (user.projects : Iterable<String>)) name];
		var warning = "";
		var site = url.substr(0, url.indexOf("/api/"));
		var page = try projectsOnPage(get('$site/u/${StringTools.urlEncode(username)}')) catch (e:Dynamic) null;
		if (page == null)
			warning = "Only libraries you own are listed. The profile page could not be read.";
		else {
			var known = [for (name in names) name.toLowerCase()];
			for (name in page)
				if (known.indexOf(name.toLowerCase()) < 0)
					names.push(name);
		}
		names.sort((a, b) -> Reflect.compare(a.toLowerCase(), b.toLowerCase()));
		return {libraries: [for (name in names) {name: name, latestVersion: latestVersion(name)}], warning: warning};
	}

	function latestVersion(name:String):String {
		var version:Null<String> = call("infos", [name]).curversion;
		return version == null ? "" : version;
	}

	/** Project names on a lib.haxe.org profile page, or null when the page does not look like one. **/
	public static function projectsOnPage(html:String):Null<Array<String>> {
		var start = html.indexOf('<div class="projects">');
		if (start < 0)
			return null;
		var links = ~/href="\/p\/([^"\/]+)\/?"/;
		var rest = html.substr(start);
		var names:Array<String> = [];
		while (links.match(rest)) {
			names.push(StringTools.urlDecode(links.matched(1)));
			rest = links.matchedRight();
		}
		return names;
	}

	function get(address:String):String {
		var request = new haxe.Http(address);
		request.addHeader("User-Agent", hxpush.AppInfo.SLUG + "/" + hxpush.AppInfo.VERSION);
		var body = "";
		var error:Null<String> = null;
		request.onData = data -> body = data;
		request.onError = message -> error = message;
		request.request(false);
		if (error != null)
			throw 'Could not reach haxelib: $error';
		return body;
	}

	/**
		Packages `dir` (honouring excludes) and submits it. Runs AFTER git hosts in the pipeline.
		Refuses unless the release tag is on the last commit, so every version on haxelib can be found in git.
	**/
	public function submit(dir:String, tag:String):Void {
		if (!new hxpush.git.Git(dir).isHeadTagged(tag))
			throw 'Not submitted: the last commit does not carry the release tag $tag';
		throw "TODO";
	}

	function call(method:String, args:Array<Dynamic>):Dynamic {
		var request = new haxe.Http(url);
		request.addHeader("X-Haxe-Remoting", "1");
		request.addHeader("User-Agent", hxpush.AppInfo.SLUG + "/" + hxpush.AppInfo.VERSION);
		var path = new haxe.Serializer();
		path.serialize(["api", method]);
		var parameters = new haxe.Serializer();
		parameters.serialize(args);
		request.setParameter("__x", path.toString() + parameters.toString());
		var body:Null<String> = null;
		var error:Null<String> = null;
		request.onData = data -> body = data;
		request.onError = message -> error = message;
		request.request(true);
		if (error != null)
			throw 'Could not reach haxelib: $error';
		return decode(body);
	}

	/** A reply is "hxr" plus one serialized value. Server errors arrive as serialized exceptions. **/
	public static function decode(body:Null<String>):Dynamic {
		if (body == null || !StringTools.startsWith(body, "hxr"))
			throw "Unexpected reply from haxelib";
		return try new haxe.Unserializer(body.substr(3)).unserialize() catch (e:Dynamic) throw 'haxelib: $e';
	}
}
