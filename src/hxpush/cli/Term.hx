package hxpush.cli;

import sys.FileSystem;
import sys.io.File;

/** Terminal input: questions, and editing text in the user's editor. **/
class Term {
	/** The answer, trimmed, or null when there is no one to answer (input is closed). **/
	public static function ask(prompt:String):Null<String> {
		Sys.print(prompt);
		Sys.stdout().flush();
		return try StringTools.trim(Sys.stdin().readLine()) catch (e:Dynamic) {
			Sys.println("");
			null;
		}
	}

	public static function fail(message:String):Void {
		Sys.println(message);
		Sys.exit(1);
	}

	/**
		Opens `text` in the editor git uses for commit messages, from your own settings: GIT_EDITOR, the global
		core.editor, VISUAL or EDITOR. A repository's own core.editor is ignored, since it could run anything.
	**/
	public static function edit(dir:String, text:String):String {
		var file = haxe.io.Path.join([temp(), 'hxpush-notes-${Std.random(1 << 29)}.txt']);
		File.saveContent(file, text);
		var code = try open(dir, file) catch (e:Dynamic) {
			FileSystem.deleteFile(file);
			throw 'Could not open an editor: $e';
		}
		var edited = StringTools.replace(File.getContent(file), "\r\n", "\n");
		FileSystem.deleteFile(file);
		if (code != 0)
			throw "The editor did not finish, so the notes were not changed";
		return StringTools.trim(edited);
	}

	static function open(dir:String, file:String):Int {
		var editor = editor(dir);
		var windows = Sys.systemName() == "Windows";
		if (editor == "") {
			if (!windows)
				editor = "vi";
			else {
				var notepad = new sys.io.Process(Sys.getEnv("SystemRoot") + "\\notepad.exe", [file]);
				var code = notepad.exitCode();
				notepad.close();
				return code;
			}
		}
		return Sys.command(shell(), ["-c", editor + ' "$$1"', "editor", file]);
	}

	static function editor(dir:String):String {
		var value = Sys.getEnv("GIT_EDITOR");
		if (value != null && StringTools.trim(value) != "")
			return value;
		var global = new hxpush.git.Git(dir).run(["config", "--global", "--get", "core.editor"]).out;
		if (global != "")
			return global;
		for (name in ["VISUAL", "EDITOR"]) {
			var value = Sys.getEnv(name);
			if (value != null && StringTools.trim(value) != "")
				return value;
		}
		return "";
	}

	/** git runs editors through sh, so they are written for sh. On Windows that is the one Git for Windows brings. **/
	static function shell():String {
		if (Sys.systemName() != "Windows")
			return "/bin/sh";
		var git = haxe.io.Path.directory(hxpush.secrets.Exec.locate("git"));
		for (candidate in ["../bin/sh.exe", "../usr/bin/sh.exe", "sh.exe", "../../bin/sh.exe"]) {
			var path = haxe.io.Path.normalize(haxe.io.Path.join([git, candidate]));
			if (FileSystem.exists(path))
				return path;
		}
		throw "sh from Git for Windows was not found";
	}

	static function temp():String {
		for (name in ["TEMP", "TMPDIR", "TMP"]) {
			var value = Sys.getEnv(name);
			if (value != null && value != "")
				return value;
		}
		return "/tmp";
	}
}
