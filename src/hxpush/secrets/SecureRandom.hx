package hxpush.secrets;

import haxe.io.Bytes;

/** Random bytes from the operating system. `Std.random` is not good enough for tokens, salts or nonces. **/
class SecureRandom {
	public static function bytes(length:Int):Bytes {
		if (Sys.systemName() != "Windows") {
			var source = sys.io.File.read("/dev/urandom");
			var data = source.read(length);
			source.close();
			return data;
		}
		var script = "$b = New-Object byte[] " + length
			+ "; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); [Convert]::ToBase64String($b)";
		var result = Exec.run("powershell", ["-NoProfile", "-NonInteractive", "-Command", script]);
		var data = result.code == 0 ? haxe.crypto.Base64.decode(StringTools.trim(result.out)) : null;
		if (data == null || data.length != length)
			throw "Could not get random bytes from Windows: " + result.err;
		return data;
	}
}
