package hxpush.cli;

import hxpush.AppInfo;
import sys.FileSystem;
import sys.io.File;

typedef Launcher = {
	var name:String;
	var content:String;
}

/**
	Puts a plain `hxpush` command on the PATH. The command is a two line script that calls `haxelib run`, so updating
	the library needs no new setup.

	Nothing is overwritten or removed unless this setup created it.
**/
class Setup {
	static inline var MARKER = "Created by hxPush setup";

	public static function run(args:Array<String>, startDir:String):Void {
		var remove = false;
		var chosen:Null<String> = null;
		for (arg in args)
			if (arg == "--remove")
				remove = true;
			else if (chosen == null && !StringTools.startsWith(arg, "-"))
				chosen = haxe.io.Path.isAbsolute(arg) ? arg : haxe.io.Path.join([startDir, arg]);
			else
				throw 'Unknown setup argument: $arg';

		var folders = chosen != null ? [chosen] : defaultFolders();
		if (remove) {
			var removed = [for (folder in folders) for (file in uninstall(folder)) file];
			Sys.println(removed.length == 0 ? "No command to remove." : "Removed " + removed.join(", "));
			return;
		}
		var errors:Array<String> = [];
		for (folder in folders) {
			try {
				Sys.println("Installed " + install(folder).join(", "));
			} catch (e:Dynamic) {
				errors.push('$folder: $e');
				continue;
			}
			if (onPath(folder))
				Sys.println('Open a new terminal and type: ${AppInfo.SLUG}');
			else
				Sys.println('$folder is not on your PATH. Add it, then type: ${AppInfo.SLUG}');
			return;
		}
		throw "Could not install the command.\n" + errors.join("\n") + '\nChoose a folder yourself: ${AppInfo.SLUG} setup <folder>';
	}

	public static function launchers(windows:Bool):Array<Launcher> {
		var command = 'haxelib --global run ${AppInfo.HAXELIB_NAME}';
		var shell = {name: AppInfo.SLUG, content: '#!/bin/sh\n# $MARKER\nexec $command "$$@"\n'};
		var batch = '@rem $MARKER\r\n@setlocal\r\n@set NoDefaultCurrentDirectoryInExePath=1\r\n@$command %*\r\n';
		return windows ? [{name: AppInfo.SLUG + ".cmd", content: batch}, shell] : [shell];
	}

	public static function install(folder:String):Array<String> {
		var windows = Sys.systemName() == "Windows";
		var files = launchers(windows);
		for (launcher in files) {
			var file = haxe.io.Path.join([folder, launcher.name]);
			if (FileSystem.exists(file) && !ours(file))
				throw '$file exists and was not created by ${AppInfo.NAME}';
		}
		FileSystem.createDirectory(folder);
		return [
			for (launcher in files) {
				var file = haxe.io.Path.join([folder, launcher.name]);
				File.saveContent(file, launcher.content);
				if (!windows)
					Sys.command("chmod", ["+x", file]);
				file;
			}
		];
	}

	public static function uninstall(folder:String):Array<String> {
		var removed:Array<String> = [];
		for (launcher in launchers(Sys.systemName() == "Windows")) {
			var file = haxe.io.Path.join([folder, launcher.name]);
			if (FileSystem.exists(file) && ours(file)) {
				FileSystem.deleteFile(file);
				removed.push(file);
			}
		}
		return removed;
	}

	static function ours(file:String):Bool
		return !FileSystem.isDirectory(file) && File.getContent(file).indexOf(MARKER) >= 0;

	/** Windows: next to haxelib itself, which is already on the PATH. Elsewhere: the usual command folders. **/
	static function defaultFolders():Array<String> {
		if (Sys.systemName() == "Windows") {
			var toolkit = Sys.getEnv("HAXEPATH");
			if (toolkit != null && toolkit != "" && FileSystem.exists(toolkit))
				return [haxe.io.Path.removeTrailingSlashes(toolkit)];
			return [for (folder in pathFolders()) if (FileSystem.exists('$folder/haxelib.exe')) folder];
		}
		var home = Sys.getEnv("HOME");
		return home == null ? ["/usr/local/bin"] : ["/usr/local/bin", '$home/.local/bin'];
	}

	static function pathFolders():Array<String> {
		var path = Sys.getEnv("PATH");
		if (path == null)
			return [];
		return [
			for (folder in path.split(Sys.systemName() == "Windows" ? ";" : ":"))
				if (folder != "") haxe.io.Path.removeTrailingSlashes(folder)
		];
	}

	static function onPath(folder:String):Bool {
		function key(value:String) {
			value = haxe.io.Path.removeTrailingSlashes(StringTools.replace(value, "\\", "/"));
			return Sys.systemName() == "Windows" ? value.toLowerCase() : value;
		}
		var wanted = key(folder);
		return Lambda.exists(pathFolders(), other -> key(other) == wanted);
	}
}
