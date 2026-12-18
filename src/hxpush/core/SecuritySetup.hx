package hxpush.core;

import hxpush.secrets.Signer;
import hxpush.secrets.UserCheck;
import hxpush.secrets.Vault;

typedef SecurityQuestion = {
	var id:String;
	var where:String;
	var title:String;
	var text:String;
	var yes:String;
	var no:Null<String>;
	var note:String;
}

/**
	The security choices a person makes before using hxPush: once at the first start, and again when a part of the app
	that needs a new choice is opened, or when the computer gains a way to confirm that was missing before.
**/
class SecuritySetup {
	static var cachedStatus:Null<CheckStatus>;

	public static function reset():Void
		cachedStatus = null;

	static function status():CheckStatus {
		if (cachedStatus == null)
			cachedStatus = UserCheck.status();
		return cachedStatus;
	}

	public static function canConfirm():Bool
		return status().available;

	/** Every question that applies to this computer, answered or not. **/
	public static function questions():Array<SecurityQuestion> {
		var check = status();
		var list:Array<SecurityQuestion> = [];
		if (check.available)
			list.push({
				id: "confirm",
				where: "start",
				title: 'Use ${check.method} to confirm it is you?',
				text: 'hxPush then asks ${check.method} before it releases, shows, saves or deletes a login, allows commands from a repository, or changes these choices.',
				yes: 'Use ${check.method}',
				no: "Don't ask me",
				note: 'Either way ${check.method} asks you once now: to check that it works, or so other programs cannot make this choice for you.'
			});
		else
			list.push({
				id: "confirm:none",
				where: "start",
				title: "No way to confirm it is you",
				text: UserCheck.missing() + " Sensitive actions run without asking until that changes; hxPush asks you again then.",
				yes: "OK",
				no: null,
				note: ""
			});
		if (Vault.available())
			list.push({
				id: "encrypt",
				where: "accounts",
				title: "Encrypt saved logins with Windows Hello?",
				text: "Logins are kept in Windows Credential Manager. hxPush can also encrypt them with your Windows Hello key, so other programs cannot read them. Using or showing a login then asks Windows Hello.",
				yes: "Encrypt logins",
				no: "Credential Manager only",
				note: "Encrypting asks Windows Hello once now. Once on, it stays on: turning it off means starting over, which deletes the saved logins."
			});
		return list;
	}

	public static function pending():Array<SecurityQuestion> {
		var answered = Config.load().securityAnswered;
		return [for (q in questions()) if (answered.indexOf(q.id) < 0) q];
	}

	public static function answer(id:String, yes:Bool):Void {
		var question = [for (q in questions()) if (q.id == id) q][0];
		if (question == null)
			throw "That choice does not apply to this computer";
		var cfg = Config.load();
		switch id {
			case "confirm":
				if (yes)
					UserCheck.require('${AppInfo.NAME}: use ${UserCheck.method()} to confirm it is you');
				else if (cfg.requireVerification)
					confirmChange("stop asking you to confirm sensitive actions");
				cfg.requireVerification = yes;
			case "encrypt":
				if (!yes && encryptionLocked())
					throw LOCKED;
				if (yes && Vault.seal(AppInfo.SLUG) == null)
					throw "Windows Hello could not encrypt on this computer. Nothing was changed.";
				if (!yes && cfg.encryptLogins)
					confirmChange("keep saved logins without extra encryption");
				cfg.encryptLogins = yes;
		}
		if (cfg.securityAnswered.indexOf(id) < 0)
			cfg.securityAnswered.push(id);
		Config.save(cfg);
	}

	public static inline var LOCKED = "Encryption cannot be turned off once it is on. Start over in Settings to delete the saved logins and choose again.";

	/** Encryption, once chosen, stays on until the person starts over. **/
	public static function encryptionLocked():Bool {
		var cfg = Config.load();
		return cfg.encryptLogins && cfg.securityAnswered.indexOf("encrypt") >= 0;
	}

	/** Deletes the saved logins and the security choices, so the setup runs again from the start. **/
	public static function startOver():Void {
		if (Config.load().requireVerification)
			UserCheck.require('${AppInfo.NAME}: delete saved logins and start the security setup again');
		var store = new hxpush.secrets.SecretStore.KeychainStore();
		var accounts:Dynamic = Config.accounts();
		for (service in Reflect.fields(accounts)) {
			store.remove(Reflect.field(accounts, service).key);
			Config.saveAccount(service, null);
		}
		var cfg = Config.load();
		var defaults = Config.defaults();
		cfg.requireVerification = defaults.requireVerification;
		cfg.encryptLogins = defaults.encryptLogins;
		cfg.securityAnswered = [];
		Config.save(cfg);
	}

	/** Where settings are signed, signing is the confirmation. **/
	public static function confirmChange(action:String):Void
		if (Signer.status() != Supported && Config.load().requireVerification)
			UserCheck.require('${AppInfo.NAME}: $action');
}
