package hxpush.secrets;

import hxpush.core.Config.Paths;
import sys.FileSystem;
import sys.io.File;

/** Where tokens and passwords live: the OS keychain, and nowhere else. **/
interface SecretStore {
	function name():String;
	function get(key:String):Null<String>;
	function set(key:String, value:String):Void;
	function remove(key:String):Void;
	function keys():Array<String>;
}

class KeychainStore implements SecretStore {
	final service:String;

	public function new(?service:String)
		this.service = service == null ? AppInfo.SLUG : service;

	public function name()
		return "OS keychain";

	static function encrypting():Bool
		return hxpush.core.Config.load().encryptLogins;

	public function isProtected(key:String):Bool
		return keys().indexOf(key) < 0 || Vault.isSealed(Keychain.read(service, key));

	public function get(key:String):Null<String>
		return unlock(key).value;

	public function unlock(key:String):{value:Null<String>, asked:Bool} {
		if (keys().indexOf(key) < 0)
			return {value: null, asked: false};
		var stored = Keychain.read(service, key);
		var asked = Vault.isSealed(stored);
		var value = asked ? Vault.open(stored) : stored;
		Redact.register(value);
		if (!asked && encrypting()) {
			var sealed = Vault.seal(value);
			if (sealed != null) {
				Keychain.write(service, key, sealed);
				asked = true;
			}
		}
		return {value: value, asked: asked};
	}

	public function set(key:String, value:String):Void {
		Redact.register(value);
		var sealed = encrypting() ? Vault.seal(value) : null;
		write(key, sealed == null ? value : sealed);
	}

	public function write(key:String, stored:String):Void {
		Keychain.write(service, key, stored);
		var names = keys();
		if (names.indexOf(key) < 0)
			saveKeys(names.concat([key]));
	}

	public function remove(key:String):Void {
		var names = keys();
		if (!names.remove(key))
			return;
		Keychain.delete(service, key);
		saveKeys(names);
	}

	public function keys():Array<String> {
		var file = indexFile();
		return FileSystem.exists(file) ? haxe.Json.parse(File.getContent(file)) : [];
	}

	function saveKeys(names:Array<String>):Void {
		Paths.ensureConfigDir();
		File.saveContent(indexFile(), haxe.Json.stringify(names));
	}

	function indexFile():String
		return Paths.configDir() + '/keychain-$service.json';
}
