package hxpush.haxelib;

import hxpush.core.Manifest;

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
**/
class HaxelibClient {
	public static inline final DEFAULT_SITE = "https://lib.haxe.org/";

	final site:String;
	final url:String;

	public function new(?site:String) {
		this.site = site == null || site == "" ? DEFAULT_SITE : StringTools.endsWith(site, "/") ? site : site + "/";
		url = this.site + "api/3.0/index.n";
	}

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
		var page = try projectsOnPage(get('${site}u/${StringTools.urlEncode(username)}')) catch (e:Dynamic) null;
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

	/** Versions of `name` on the server, or null when there is no such library yet. **/
	public function versions(name:String):Null<Array<String>> {
		var infos:Dynamic = try call("infos", [name]) catch (e:String) {
			if (e.indexOf("No such Project") >= 0)
				return null;
			throw e;
		}
		var list:Array<Dynamic> = infos.versions;
		return [for (v in list) Std.string(v.name)];
	}

	/**
		What haxelib would refuse, asked before anything is changed: the login, being a contributor, the
		dependencies, and a version that is already there. The server runs its own checks again on submit.
	**/
	public function check(manifest:Manifest, username:String, hash:String):Void {
		if (!loginIsValid(username, hash))
			throw "haxelib rejected the saved login. Connect your haxelib account again.";
		if (manifest.contributors == null || manifest.contributors.indexOf(username) < 0)
			throw 'You are not in the contributors of ${manifest.name}: add $username to contributors in haxelib.json';
		var existing = versions(manifest.name);
		if (existing == null && manifest.contributors[0] != username)
			throw '${manifest.name} is new on haxelib, so its first contributor must be you ($username)';
		call("checkDeveloper", [manifest.name, username]);
		call("checkDependencies", [manifest.dependencies == null ? {} : manifest.dependencies]);
		if (existing != null && existing.indexOf(manifest.version) >= 0)
			throw '${manifest.name} ${manifest.version} is already on haxelib';
	}

	/** The file checks haxelib runs on an upload, done locally on a zip made with `git archive`. **/
	public static function checkZip(zip:haxe.io.Bytes, manifest:Manifest):Void {
		var names = [for (entry in haxe.zip.Reader.readZip(new haxe.io.BytesInput(zip))) entry.fileName];
		if (names.indexOf("haxelib.json") < 0)
			throw "haxelib.json is not in the package. Is it marked export-ignore in .gitattributes?";
		for (name in names)
			for (part in name.split("/").slice(0, -1))
				if ([".git", ".svn", ".hg"].indexOf(part) >= 0)
					throw 'haxelib does not accept a $part folder in the package: $name';
		function present(path:Null<String>, what:String)
			if (path != null && path != "" && !Lambda.exists(names, name -> StringTools.startsWith(name, path)))
				throw '$what $path is not in the package. Is it committed, and not marked export-ignore?';
		present(manifest.classPath, "The class path");
		if (manifest.documentation != null) {
			present(manifest.documentation.defines, "The defines documentation");
			present(manifest.documentation.metadata, "The metadata documentation");
		}
	}

	/**
		Uploads a zip made with `git archive` and asks the server to publish it. Returns the server's message.
		A version that is already on the server is never sent again: haxelib would replace it.
	**/
	public function submit(zip:haxe.io.Bytes, manifest:Manifest, username:String, hash:String):String {
		var existing = versions(manifest.name);
		if (existing != null && existing.indexOf(manifest.version) >= 0)
			throw '${manifest.name} ${manifest.version} is already on haxelib';
		var id:String = Std.string(call("getSubmitId", []));
		var upload = new haxe.Http(site + "index.n");
		upload.addHeader("User-Agent", hxpush.AppInfo.SLUG + "/" + hxpush.AppInfo.VERSION);
		upload.cnxTimeout = 300;
		upload.fileTransfer("file", id, new haxe.io.BytesInput(zip), zip.length);
		var error:Null<String> = null;
		upload.onError = message -> error = message;
		upload.request(true);
		if (error != null)
			throw 'Could not upload to haxelib: $error';
		return Std.string(call("processSubmit", [id, username, hash], 1000));
	}

	function call(method:String, args:Array<Dynamic>, timeout = 10.0):Dynamic {
		var request = new haxe.Http(url);
		request.cnxTimeout = timeout;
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
