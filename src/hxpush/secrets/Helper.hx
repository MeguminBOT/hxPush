package hxpush.secrets;

/** hxPush's own Windows helper, run only when it matches the shipped copy. **/
class Helper {
	static inline var FILE = "bin/hxpush-hello.exe";

	/** Null on systems that have no helper. **/
	public static function run(operation:String, payload:String):Null<Exec.ExecResult> {
		if (Sys.systemName() != "Windows")
			return null;
		hxpush.core.Integrity.read(FILE);
		return Exec.run(hxpush.core.Config.Paths.installDir() + "/" + FILE, [], '$operation\n$payload\n');
	}

	/** The result line, or null when the system does not support the operation. **/
	public static function answer(result:Exec.ExecResult, failure:String):Null<String> {
		var lines = StringTools.trim(result.out).split("\n");
		var status = StringTools.trim(lines[0]);
		if (status == "UNSUPPORTED")
			return null;
		if (result.code != 0 || status != "OK" || lines.length < 2)
			throw failure;
		return StringTools.trim(lines[1]);
	}
}
