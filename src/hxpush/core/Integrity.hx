package hxpush.core;

/** Checks hxPush's own files against the copies it was built with. **/
class Integrity {
	public static final SHIPPED = ["ui/index.html", "ui/theme.css", "ui/dist/ui.js", "bin/hxpush-hello.exe"];

	#if !macro
	static final expected:Array<String> = digests();

	public static function digest(bytes:haxe.io.Bytes):String {
		#if neko
		return sys.ssl.Digest.make(bytes, SHA256).toHex();
		#else
		return haxe.crypto.Sha256.make(bytes).toHex();
		#end
	}

	public static function matches(relative:String, bytes:haxe.io.Bytes):Bool {
		var at = SHIPPED.indexOf(relative);
		return at >= 0 && expected[at] != "" && digest(bytes) == expected[at];
	}

	public static function read(relative:String):haxe.io.Bytes {
		var file = Config.Paths.installDir() + "/" + relative;
		var bytes = sys.FileSystem.exists(file) ? sys.io.File.getBytes(file) : null;
		if (bytes == null || !matches(relative, bytes))
			throw '$relative is missing or differs from the copy hxPush was built with. Reinstall hxPush.';
		return bytes;
	}
	#end

	macro static function digests() {
		var here = haxe.macro.Context.getPosInfos(haxe.macro.Context.currentPos()).file;
		var root = haxe.io.Path.join([haxe.io.Path.directory(sys.FileSystem.fullPath(here)), "..", "..", ".."]);
		var list = [
			for (relative in SHIPPED) {
				var file = '$root/$relative';
				if (sys.FileSystem.exists(file)) {
					haxe.macro.Context.registerModuleDependency(haxe.macro.Context.getLocalModule(), file);
					haxe.crypto.Sha256.make(sys.io.File.getBytes(file)).toHex();
				} else "";
			}
		];
		return macro $v{list};
	}
}
