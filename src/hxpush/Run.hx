package hxpush;

import hxpush.cli.Cli;

/**
	Entry point for `haxelib run <name>`. Build with `haxe build.hxml` to produce run.n (Neko), which haxelib runs
	as long as haxelib.json sets no "main".

	When started through haxelib, the process working directory is the library folder and the caller's original
	directory arrives as the LAST argument, with the HAXELIB_RUN environment variable set.
**/
class Run {
	static function main() {
		Sys.putEnv("NoDefaultCurrentDirectoryInExePath", "1");
		var args = Sys.args();
		var startDir = Sys.getCwd();
		if (Sys.getEnv("HAXELIB_RUN") != null && args.length > 0)
			startDir = args.pop();
		Cli.dispatch(args, startDir);
	}
}
