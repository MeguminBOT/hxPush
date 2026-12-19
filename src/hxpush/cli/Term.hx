package hxpush.cli;

import hxpush.cli.Menu.Key;
import hxpush.cli.Stop.Closed;
import hxpush.cli.Menu.Key;
import hxpush.cli.Stop.Closed;
import sys.FileSystem;
import sys.io.File;

/** Terminal input: questions, single keys, hidden input, and editing text in the user's editor. **/
class Term {
	public static var readLine:Void->String = () -> Sys.stdin().readLine();
	public static var readKey:Void->Int = () -> Sys.getChar(false);
	public static var terminal:Null<Bool>;

	static final WINDOWS:Bool = Sys.systemName() == "Windows";

	public static function attached():Bool {
		if (terminal == null)
			terminal = try {
				if (WINDOWS)
					Sys.command(Sys.getEnv("SystemRoot") + "\\System32\\timeout.exe /t 0 >nul 2>nul") == 0;
				else
					Sys.command("test -t 0 && test -t 1 && stty -g >/dev/null 2>&1") == 0;
			} catch (e:Dynamic) false;
		return terminal;
	}

	static var ansi:Null<Bool>;

	public static function arrows():Bool {
		if (ansi == null)
			ansi = attached() && Sys.getEnv("TERM") != "dumb" && (!WINDOWS || toConsole() && understands());
		return ansi;
	}

	public static function colors():Bool {
		if (!arrows())
			return false;
		if (WINDOWS) {
			Sys.command("cd .");
			return true;
		}
		return Sys.command("c=$(tput colors 2>/dev/null); test -z \"$c\" || test \"$c\" -ge 8") == 0;
	}

	static function toConsole():Bool
		return try Sys.command(hxpush.secrets.Exec.locate("git"), ["-c", "color.hxpush=auto", "config", "--get-colorbool", "color.hxpush"]) == 0 catch (e:Dynamic) false;

	static function understands():Bool {
		for (name in ["WT_SESSION", "ANSICON", "TERM_PROGRAM", "TERM"]) {
			var value = Sys.getEnv(name);
			if (value != null && value != "")
				return true;
		}
		if (Sys.getEnv("ConEmuANSI") == "ON")
			return true;
		return modern(registry("HKLM\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion", "CurrentBuildNumber"), registry("HKCU\\Console", "ForceV2"));
	}

	static function registry(key:String, name:String):String
		return try hxpush.secrets.Exec.run(Sys.getEnv("SystemRoot") + "\\System32\\reg.exe", ["query", key, "/v", name]).out catch (e:Dynamic) "";

	public static function modern(build:String, console:String):Bool {
		var number = ~/REG_SZ\s+(\d+)/;
		return number.match(build) && Std.parseInt(number.matched(1)) >= 10586 && !~/REG_DWORD\s+0x0\b/.match(console);
	}

	static function size(part:Int, preset:Int, least:Int):Int {
		if (WINDOWS)
			return preset;
		var parts = StringTools.trim(try hxpush.secrets.Exec.run("/bin/sh", ["-c", "stty size </dev/tty"]).out catch (e:Dynamic) "").split(" ");
		var found:Null<Int> = parts.length == 2 ? Std.parseInt(parts[part]) : null;
		return found != null && found >= least ? found : preset;
	}

	public static function width():Int
		return size(1, 79, 20);

	public static function height():Int
		return size(0, 24, 4);

	public static function raw(run:Void->Void):Void {
		if (WINDOWS) {
			Sys.command("cd .");
			run();
			return;
		}
		var saved = try StringTools.trim(hxpush.secrets.Exec.run("/bin/sh", ["-c", "stty -g </dev/tty"]).out) catch (e:Dynamic) "";
		if (!~/^[0-9A-Za-z:=]+$/.match(saved)) {
			run();
			return;
		}
		Sys.command("stty -echo -icanon -isig min 1 time 0");
		try
			run()
		catch (e:haxe.Exception) {
			Sys.command('stty $saved');
			throw e;
		}
		Sys.command('stty $saved');
	}

	public static function key():Key
		return decode(readKey, WINDOWS);

	public static function decode(next:Void->Int, windows:Bool):Key {
		var code = next();
		if (windows && (code == 0 || code == 224))
			return switch next() {
				case 72: Up;
				case 80: Down;
				case 71: First;
				case 79: Last;
				case 75: Back;
				case 77: Enter;
				default: Other;
			}
		return switch code {
			case 27 if (!windows): escape(next);
			case 27, 8, 127, "q".code, "Q".code: Back;
			case 13, 10: Enter;
			case 3: Interrupt;
			case "k".code: Up;
			case "j".code: Down;
			case c if (c < 0 || c == 4 || c == 26): End;
			case c if (c >= "0".code && c <= "9".code): Digit(c - "0".code);
			default: Other;
		}
	}

	static function escape(next:Void->Int):Key {
		var kind = next();
		if (kind != "[".code && kind != "O".code)
			return Back;
		var number = "";
		var last = next();
		while (last >= "0".code && last <= "9".code || last == ";".code) {
			number += String.fromCharCode(last);
			last = next();
		}
		return switch last {
			case "A".code: Up;
			case "B".code: Down;
			case "C".code: Enter;
			case "D".code: Back;
			case "H".code: First;
			case "F".code: Last;
			case "~".code if (number == "1" || number == "7"): First;
			case "~".code if (number == "4" || number == "8"): Last;
			default: last < 0 ? End : Other;
		}
	}

	/** The answer, trimmed, or null when there is no one to answer (input is closed). **/
	public static function ask(prompt:String):Null<String> {
		Sys.print(Paint.keys(prompt));
		Sys.stdout().flush();
		return try StringTools.trim(readLine()) catch (e:Dynamic) {
			Sys.println("");
			null;
		}
	}

	public static function yesNo(question:String, preset:Bool):Bool
		return decide('$question ${Paint.dim(preset ? "[Y/n]" : "[y/N]")}: ', preset);

	public static function decide(prompt:String, preset:Bool):Bool {
		while (true) {
			var answer = ask(prompt);
			if (answer == null)
				throw new Closed();
			switch answer.toLowerCase() {
				case "": return preset;
				case "y", "yes": return true;
				case "n", "no": return false;
				default: Sys.println(Paint.warn("Type y or n."));
			}
		}
	}

	public static function text(label:String, current:String, clearable = false):String {
		var shown = current == "" ? "" : ' [${Paint.setting(current)}]';
		while (true) {
			var answer = ask('$label$shown${clearable && current != "" ? " (Enter keeps it, - clears it)" : ""}: ');
			if (answer == null)
				throw new Closed();
			if (answer == "")
				return current;
			if (clearable && answer == "-")
				return "";
			if (readable(answer))
				return answer;
			Sys.println(Paint.warn("This terminal cannot pass on some of those characters."));
			if (!yesNo("Type it in your editor instead?", true))
				return current;
			try
				return StringTools.trim(StringTools.replace(edit(Sys.getCwd(), current), "\n", " "))
			catch (e:String)
				Sys.println(Paint.bad(e));
		}
	}

	public static function readable(value:String):Bool {
		var bytes = haxe.io.Bytes.ofString(value);
		for (i in 0...bytes.length)
			if (bytes.get(i) < 32)
				return false;
		return UnicodeString.validate(bytes, UTF8);
	}

	public static function secret(prompt:String):String {
		if (!attached())
			fail('What you type cannot be hidden here. Use a normal terminal, or connect in the web UI with ${AppInfo.SLUG} ui.');
		while (true) {
			Sys.print('$prompt ${Paint.dim("(hidden, Enter alone cancels)")}: ');
			Sys.stdout().flush();
			var typed:Null<String> = null;
			raw(() -> typed = hidden(readKey, WINDOWS));
			Sys.println("");
			if (typed != null)
				return typed;
			Sys.println(Paint.warn(WINDOWS ? "Only plain letters, digits and symbols can be typed here, without arrow keys. Paste with a right click. For anything else use the web UI. Try again."
				: "Arrow and control keys cannot be used here. Try again."));
		}
	}

	public static function hidden(next:Void->Int, windows:Bool):Null<String> {
		var bytes:Array<Int> = [];
		var valid = true;
		while (true) {
			var code = next();
			if (code == 13 || code == 10)
				break;
			if (code == 3 || code < 0 || code == 4 && bytes.length == 0)
				throw new Closed();
			if (code == 8 || code == 127) {
				while (bytes.length > 0 && bytes.pop() & 0xC0 == 0x80) {}
				continue;
			}
			if (code < 32 || windows && code > 126)
				valid = false;
			bytes.push(code);
		}
		if (!valid)
			return null;
		var out = haxe.io.Bytes.alloc(bytes.length);
		for (i => byte in bytes)
			out.set(i, byte);
		return out.toString();
	}

	public static function reveal(title:String, value:String):Void {
		if (!arrows())
			fail("This terminal cannot hide it again afterwards. Use the web UI to show it.");
		var clear = "\x1b[2J\x1b[H\x1b[?1049l";
		try
			raw(() -> {
				Sys.print('\x1b[?1049h\x1b[2J\x1b[H${Paint.title(title)}\n\n$value\n\n${Paint.dim("Press any key to hide it.")}');
				Sys.stdout().flush();
				key();
			})
		catch (e:haxe.Exception) {
			Sys.print(clear);
			throw e;
		}
		Sys.print(clear);
		Sys.stdout().flush();
	}

	public static function cut(line:String, width:Int):String {
		var chars:UnicodeString = line;
		return chars.length <= width ? line : (chars.substr(0, width - 3) : String) + "...";
	}

	public static function wrap(value:String, width:Int):Array<String> {
		var lines:Array<String> = [];
		var line = "";
		for (word in value.split(" ")) {
			if (line != "" && line.length + word.length + 1 > width) {
				lines.push(line);
				line = "";
			}
			line += (line == "" ? "" : " ") + word;
		}
		if (line != "")
			lines.push(line);
		return lines;
	}

	public static function say(value:String):Void
		Sys.println(wrap(value, width() - 1).join("\n"));

	public static function fail(message:String):Void
		throw new Stop(message);

	/**
		Opens `text` in the editor git uses for commit messages, from your own settings: GIT_EDITOR, the global
		core.editor, VISUAL or EDITOR. A repository's own core.editor is ignored, since it could run anything.
	**/
	public static function edit(dir:String, text:String, name = "notes.txt"):String {
		var file = haxe.io.Path.join([temp(), 'hxpush-${Std.random(1 << 29)}-$name']);
		File.saveContent(file, text);
		var code = try open(dir, file) catch (e:Dynamic) {
			FileSystem.deleteFile(file);
			throw 'Could not open an editor: $e';
		}
		var edited = StringTools.replace(File.getContent(file), "\r\n", "\n");
		FileSystem.deleteFile(file);
		if (code != 0)
			throw "The editor did not finish, so nothing was changed";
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
