package hxpush.secrets;

enum abstract SignerStatus(String) {
	var Supported;
	var Unsupported;
	var Broken;
}

/** Signs hxPush's security settings with a key the system only uses after the user confirms. **/
class Signer {
	public static var backend:(operation:String, payload:String) -> Null<String> = system;

	static var known:Null<SignerStatus>;
	static var checked = new Map<String, Bool>();

	public static function status():SignerStatus {
		if (known == null)
			known = try (backend("check", "") == null ? Unsupported : Supported) catch (e:Dynamic) Broken;
		return known;
	}

	public static function reset():Void {
		known = null;
		checked = new Map();
	}

	public static function sign(data:String):String {
		var signature = backend("sign", encode(data));
		if (signature == null)
			throw "Not confirmed. Nothing was changed.";
		checked.set(data + "." + signature, true);
		return signature;
	}

	public static function verify(data:String, signature:String):Bool {
		var key = data + "." + signature;
		if (!checked.exists(key))
			checked.set(key, try backend("verify", encode(data) + "." + signature) == "valid" catch (e:Dynamic) false);
		return checked.get(key);
	}

	static function encode(text:String):String
		return haxe.crypto.Base64.encode(haxe.io.Bytes.ofString(text));

	static function system(operation:String, payload:String):Null<String> {
		if (Sys.systemName() != "Windows")
			return keyed(operation, payload);
		var result = Helper.run(operation, payload);
		return result == null ? null : Helper.answer(result, operation == "sign" ? "Not confirmed. Nothing was changed." : "The Windows Hello helper failed.");
	}

	static inline var KEY = "settings-key";

	/** Elsewhere a key kept in the keychain signs, and only after the system confirmed it is the user. **/
	static function keyed(operation:String, payload:String):Null<String> {
		switch operation {
			case "check":
				return UserCheck.status().available ? "supported" : null;
			case "sign":
				UserCheck.require('${AppInfo.NAME}: change security settings');
				var key = stored();
				if (key == null) {
					key = SecureRandom.bytes(32).toHex();
					Keychain.write(AppInfo.SLUG, KEY, key);
				}
				return digest(key, payload);
			default:
				var at = payload.lastIndexOf(".");
				var key = stored();
				return key != null && at > 0 && same(digest(key, payload.substr(0, at)), payload.substr(at + 1)) ? "valid" : "invalid";
		}
	}

	static function stored():Null<String>
		return try Keychain.read(AppInfo.SLUG, KEY) catch (e:Dynamic) null;

	static function digest(key:String, data:String):String
		return haxe.crypto.Base64.encode(new haxe.crypto.Hmac(SHA256).make(haxe.io.Bytes.ofString(key), haxe.io.Bytes.ofString(data)));

	static function same(a:String, b:String):Bool {
		if (a.length != b.length)
			return false;
		var difference = 0;
		for (i in 0...a.length)
			difference |= StringTools.fastCodeAt(a, i) ^ StringTools.fastCodeAt(b, i);
		return difference == 0;
	}
}
