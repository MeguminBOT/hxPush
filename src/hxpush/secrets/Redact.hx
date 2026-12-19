package hxpush.secrets;

/**
	hxPush never logs a token, only whether it is valid. This is a safeguard for text from elsewhere, such as the
	output of git or of a user's command: a login found in it is replaced. There is no setting to turn that off.
**/
class Redact {
	/** Registered secrets are replaced everywhere they appear. Register on read from the SecretStore. **/
	static var known:Array<String> = [];

	public static function register(secret:String):Void {
		if (secret != null && secret.length >= 6 && known.indexOf(secret) < 0)
			known.push(secret);
	}

	public static function scrub(text:String):String {
		for (s in known)
			text = StringTools.replace(text, s, "***");
		text = ~/(https?:\/\/)[^\/@\s]+@/g.replace(text, "$1***@");
		text = ~/gh[pousr]_[A-Za-z0-9]{20,}/g.replace(text, "***");
		text = ~/github_pat_[A-Za-z0-9_]{20,}/g.replace(text, "***");
		text = ~/glpat-[A-Za-z0-9_\-]{10,}/g.replace(text, "***");
		return text;
	}

	/** The only way a credential check appears in a log: "github  valid token: yes". **/
	public static function tokenStatus(service:String, valid:Bool):String
		return '$service  valid token: ' + (valid ? "yes" : "no");
}

/**
	Optional local error log. Off by default (GlobalConfig.saveErrorLogs). Never uploaded by this tool:
	the UI shows the file so the user can review it, then opens AppInfo.ISSUES_URL for them to paste it.
**/
class ErrorLog {}
