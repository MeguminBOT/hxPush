package hxpush.secrets;

enum abstract SignerStatus(String) {
	var Supported;
	var Unsupported;
	var Broken;
}

enum abstract SignatureCheck(String) {
	var Valid;
	var Invalid;
	/** The key could not be reached, for example while the keyring is locked. **/
	var Unchecked;
	/** Signed with the stored key on Windows, where Windows Hello has been set up since and signs instead. **/
	var Replaced;
}

/** Signs hxPush's security settings with a key the system only uses after the user confirms. **/
class Signer {
	public static var backend:(operation:String, payload:String) -> Null<String> = system;

	/** The Windows Hello helper. Replaced by tests only. **/
	public static var helper:(operation:String, payload:String) -> Null<String> = (operation, payload) -> {
		var result = Helper.run(operation, payload);
		result == null ? null : Helper.answer(result, operation == "sign" ? "Not confirmed. Nothing was changed." : "The Windows Hello helper failed.");
	}

	/** Where the key is kept without Windows Hello. Replaced by tests only. **/
	public static var readKey:() -> String = () -> Keychain.read(AppInfo.SLUG, KEY);

	public static var writeKey:String->Void = key -> Keychain.write(AppInfo.SLUG, KEY, key);

	static var known:Null<SignerStatus>;
	static var hello:Null<Bool>;
	static var checked = new Map<String, {result:SignatureCheck, until:Float}>();

	/** How long a check that could not reach the key is remembered before it is tried again. **/
	static inline var RETRY_SECONDS = 30;

	public static function status():SignerStatus {
		if (known == null)
			known = try (backend("check", "") == null ? Unsupported : Supported) catch (e:Dynamic) Broken;
		return known;
	}

	public static function reset():Void {
		known = null;
		hello = null;
		checked = new Map();
	}

	public static function sign(data:String):String {
		var signature = backend("sign", encode(data));
		if (signature == null)
			throw "Not confirmed. Nothing was changed.";
		checked.set(data + "." + signature, {result: Valid, until: Math.POSITIVE_INFINITY});
		return signature;
	}

	public static function verify(data:String, signature:String):Bool
		return check(data, signature) == Valid;

	public static function check(data:String, signature:String):SignatureCheck {
		var key = data + "." + signature;
		var known = checked.get(key);
		if (known != null && Sys.time() < known.until)
			return known.result;
		var result = try switch backend("verify", encode(data) + "." + signature) {
			case "valid": Valid;
			case "invalid": Invalid;
			case "replaced": Replaced;
			default: Unchecked;
		} catch (e:Dynamic) Unchecked;
		checked.set(key, {result: result, until: result == Unchecked ? Sys.time() + RETRY_SECONDS : Math.POSITIVE_INFINITY});
		return result;
	}

	static function encode(text:String):String
		return haxe.crypto.Base64.encode(haxe.io.Bytes.ofString(text));

	/** True on Windows when Windows Hello signs. Without it, the stored key signs there too. **/
	public static function usesWindowsHello():Bool
		return status() == Supported && hello != false;

	/**
		Windows Hello where it is set up, otherwise a key in the system's keychain. A signature made with the key is never
		accepted where Windows Hello signs: a program that can read the keychain could otherwise sign in its place.
	**/
	public static function system(operation:String, payload:String):Null<String> {
		if (Sys.systemName() != "Windows")
			return keyed(operation, payload);
		if (hello == null)
			hello = helper("check", "") != null;
		if (!hello)
			return keyed(operation, payload);
		if (operation == "verify" && payload.indexOf("." + PREFIX) > 0)
			return keyed("verify", payload) == "valid" ? "replaced" : "invalid";
		return helper(operation, payload);
	}

	static inline var KEY = "settings-key";

	/** Marks a signature made with the stored key. **/
	static inline var PREFIX = "key:";

	/**
		Elsewhere a key kept in the keychain signs, after the system confirmed it is the user where it can. Signing does
		not wait for a way to confirm: without one, the key still stops plain edits of the settings file.
	**/
	public static function keyed(operation:String, payload:String):Null<String> {
		switch operation {
			case "check":
				return "supported";
			case "sign":
				UserCheck.require('${AppInfo.NAME}: change security settings');
				var key = stored();
				if (key == null) {
					key = SecureRandom.bytes(32).toHex();
					try
						writeKey(key)
					catch (e:Dynamic)
						throw 'Could not keep the key that signs the security settings. $e';
				}
				return PREFIX + digest(key, payload);
			default:
				var at = payload.lastIndexOf(".");
				var key = stored();
				if (key == null)
					return "unchecked";
				return at > 0 && same(PREFIX + digest(key, payload.substr(0, at)), payload.substr(at + 1)) ? "valid" : "invalid";
		}
	}

	/** Off Windows: true once the key exists and can be read. **/
	public static function hasKey():Bool
		return stored() != null;

	static function stored():Null<String>
		return try {
			var key = readKey();
			key == null || key == "" ? null : key;
		} catch (e:Dynamic) null;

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
