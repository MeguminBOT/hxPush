package hxpush;

/**
	Single place for the product name and identifiers.

	A rename also touches `haxelib.json` and the title in `ui/index.html`. Do not hard-code the name elsewhere.
**/
class AppInfo {
	/** Display name shown in the UI header, CLI help and window title. **/
	public static inline var NAME = "hxPush";

	/** Lowercase identifier: config folder name, env var prefix (uppercased), log file names. **/
	public static inline var SLUG = "hxpush";

	/** Library name on haxelib; what users type after `haxelib run`. **/
	public static inline var HAXELIB_NAME = "hxPush";

	public static inline var VERSION = "0.0.1";

	/** How long the local server waits for its window to be used again before it stops. **/
	public static inline var IDLE_MINUTES = 10;

	/** Where users send optional error logs. **/
	public static inline var ISSUES_URL = "https://github.com/MeguminBOT/hxPush/issues/new";
}
