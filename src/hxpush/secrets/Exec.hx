package hxpush.secrets;

typedef ExecResult = {
	var code:Int;
	var out:String;
	var err:String;
}

/** Runs a helper program, handing it `input` on stdin so secrets never appear in the process list. **/
class Exec {
	public static function locate(name:String):String {
		if (name.indexOf("/") >= 0 || name.indexOf("\\") >= 0)
			return name;
		var windows = Sys.systemName() == "Windows";
		if (windows) {
			var system = Sys.getEnv("SystemRoot") + "\\System32\\";
			if (name == "powershell")
				return system + "WindowsPowerShell\\v1.0\\powershell.exe";
			if (name == "cmd")
				return system + "cmd.exe";
		}
		var path = Sys.getEnv("PATH");
		var folders = path == null ? [] : path.split(windows ? ";" : ":");
		for (folder in folders) {
			folder = StringTools.replace(folder, '"', "");
			if (!haxe.io.Path.isAbsolute(folder))
				continue;
			var file = haxe.io.Path.join([folder, windows ? '$name.exe' : name]);
			if (sys.FileSystem.exists(file) && !sys.FileSystem.isDirectory(file))
				return file;
		}
		throw '$name was not found on the PATH';
	}

	static var swift:Null<Bool>;

	/** True when swift can run on macOS. Without the Command Line Tools, /usr/bin/swift only offers to install them. **/
	public static function hasSwift():Bool {
		if (swift == null)
			swift = Sys.systemName() == "Mac" && try run("/usr/bin/xcode-select", ["-p"]).code == 0 catch (e:Dynamic) false;
		return swift;
	}

	public static function run(command:String, args:Array<String>, input = ""):ExecResult {
		var p = new sys.io.Process(locate(command), args);
		if (input != "")
			p.stdin.writeString(input);
		p.stdin.close();
		var out = p.stdout.readAll().toString();
		var err = p.stderr.readAll().toString();
		var code = p.exitCode();
		p.close();
		return {code: code, out: out, err: StringTools.trim(err)};
	}
}
