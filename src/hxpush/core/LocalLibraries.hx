package hxpush.core;

import sys.FileSystem;
import sys.io.File;

/**
	Finds the source folders of libraries on this machine. A folder counts only when it is a git repository whose
	haxelib.json carries the library's name.

	Looked at, in order: the folder `haxelib dev` points to, then the folders next to any library already known, and
	the default folder of GitHub Desktop.
**/
class LocalLibraries {
	public static function find(names:Array<String>, known:Array<String>):Array<String> {
		var found:Array<String> = [];
		var missing:Array<String> = [];
		for (name in names) {
			var folder = devFolder(name);
			if (folder != null && matches(folder, name))
				found.push(Config.normalizePath(folder));
			else
				missing.push(name);
		}
		var home = Sys.getEnv(Sys.systemName() == "Windows" ? "USERPROFILE" : "HOME");
		var roots = [for (folder in known.concat(found)) haxe.io.Path.directory(folder)];
		if (home != null)
			roots.push('$home/Documents/GitHub');
		return found.concat(scan(missing, roots));
	}

	/** The first matching folder for each name, among the direct children of `roots`. **/
	public static function scan(names:Array<String>, roots:Array<String>):Array<String> {
		var missing = names.copy();
		var found:Array<String> = [];
		var seen = new Map<String, Bool>();
		for (root in roots) {
			if (missing.length == 0)
				break;
			if (root == "" || seen.exists(root) || !FileSystem.exists(root) || !FileSystem.isDirectory(root))
				continue;
			seen.set(root, true);
			for (child in FileSystem.readDirectory(root)) {
				var folder = '$root/$child';
				for (name in missing)
					if (matches(folder, name)) {
						found.push(Config.normalizePath(folder));
						missing.remove(name);
						break;
					}
			}
		}
		return found;
	}

	static function matches(folder:String, name:String):Bool {
		folder = haxe.io.Path.removeTrailingSlashes(folder);
		return try {
			FileSystem.exists('$folder/.git') && FileSystem.exists('$folder/haxelib.json')
				&& (haxe.Json.parse(stripBom(File.getContent('$folder/haxelib.json'))).name : String).toLowerCase() == name.toLowerCase();
		} catch (e:Dynamic) false;
	}

	static function stripBom(text:String):String
		return text.charCodeAt(0) == 0xFEFF ? text.substr(1) : text;

	static function devFolder(name:String):Null<String> {
		return try {
			var process = new sys.io.Process(hxpush.secrets.Exec.locate("haxelib"), ["--global", "libpath", name]);
			var output = StringTools.trim(process.stdout.readAll().toString());
			var code = process.exitCode();
			process.close();
			code == 0 && output != "" ? output.split("\n")[0] : null;
		} catch (e:Dynamic) null;
	}
}
