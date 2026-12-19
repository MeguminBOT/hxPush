package hxpush.core;

typedef Option = {
	var key:String;
	var label:String;
	var hint:String;
}

typedef Service = {
	var id:String;
	var name:String;
	var sub:String;
	var secret:String;
	var url:String;
	var hint:String;
}

class Options {
	public static final LIBRARY_TEXTS:Array<Option> = [
		{key: "tagFormat", label: "Tag format", hint: "{version} is replaced when tagging"},
		{key: "branch", label: "Release branch", hint: "Releases are made from this branch"},
		{key: "changelogPath", label: "Changelog path", hint: "Relative to the library folder"},
		{key: "manifestPath", label: "Manifest path", hint: "Where haxelib.json lives"},
		{key: "beforeCommand", label: "Before release command", hint: "A failure stops the release"},
		{key: "afterCommand", label: "After release command", hint: "Runs after a successful release"}
	];

	public static final LIBRARY_SWITCHES:Array<Option> = [
		{key: "publishGitHub", label: "GitHub release", hint: "Create a release page on GitHub with the release notes"},
		{key: "publishGitLab", label: "GitLab release", hint: "Create a release on GitLab. Not available yet"},
		{key: "publishGitea", label: "Codeberg / Gitea release", hint: "Create a release on Codeberg, Gitea or Forgejo. Not available yet"},
		{key: "publishHaxelib", label: "haxelib", hint: "Submit the new version to haxelib"},
		{key: "updateChangelog", label: "Update changelog", hint: "Add the release notes to the changelog"},
		{key: "dryRunFirst", label: "Dry run first", hint: "Require a dry run before a release"}
	];

	public static final PRIVACY:Array<Option> = [
		{key: "saveErrorLogs", label: "Save error logs locally", hint: "Optional. Logs stay on your computer. Logging is not implemented yet"},
		{key: "checkForUpdates", label: "Check for tool updates", hint: "Nothing about you is sent. The check is not implemented yet"},
		{key: "offlineMode", label: "Offline mode", hint: "hxPush only goes online when you run an action that needs it. This switch has no effect yet"}
	];

	public static final SECURITY:Array<Option> = [
		{key: "requireVerification", label: "Confirm it is me",
			hint: "Ask before releasing, showing, saving or deleting a login, allowing repository commands, or changing security settings"},
		{key: "encryptLogins", label: "Encrypt logins with Windows Hello", hint: "Once on, encryption stays on. Start over is the only way back."}
	];

	public static final CLEANUP:Array<Option> = [
		{key: "stripPrNumbers", label: "Strip PR numbers", hint: "Leaves out a trailing (#12)"},
		{key: "capitalizeFirst", label: "Capitalize first letter", hint: "Starts every note with a capital"}
	];

	public static final TERMINAL:Array<Option> = [
		{key: "colors", label: "Colors in the terminal", hint: "Used where the terminal supports them. Setting the NO_COLOR environment variable turns them off too"}
	];

	public static final THEMES:Array<Option> = [
		{key: "system", label: "System", hint: "Follows your operating system setting"},
		{key: "light", label: "Light", hint: ""},
		{key: "dark", label: "Dark", hint: ""}
	];

	public static final START:Array<Option> = [
		{key: "web", label: "Web UI", hint: "Opens a window in your browser"},
		{key: "cli", label: "Command line", hint: "Opens the menus in your terminal"}
	];

	public static final SERVICES:Array<Service> = [
		{id: "haxelib", name: "Haxelib", sub: "lib.haxe.org", secret: "Password", url: "",
			hint: "Needed to submit releases. The login is checked with the haxelib server, and only the hash that haxelib expects is stored."},
		{id: "github", name: "GitHub", sub: "release pages", secret: "Personal access token", url: "",
			hint: "For release pages on github.com. Use a fine-grained token with access to your library repositories and the repository permission Contents set to Read and write."},
		{id: "gitlab", name: "GitLab", sub: "gitlab.com or self-hosted", secret: "Access token", url: "https://gitlab.com",
			hint: "For GitLab release pages, which are not available yet. Set the instance URL for self-hosted servers."},
		{id: "git", name: "Local git", sub: "uses your existing config", secret: "", url: "",
			hint: "Commits and pushes use your own git setup, so SSH keys and credential helpers keep working."},
		{id: "gitea", name: "Codeberg / Gitea / Forgejo", sub: "self-hosted friendly", secret: "Access token", url: "https://codeberg.org",
			hint: "For Codeberg, Gitea and Forgejo release pages, which are not available yet. Enter the server address and a token."}
	];

	public static inline final GITHUB_TOKEN_PAGE = "https://github.com/settings/personal-access-tokens/new?name=hxPush&description=Release%20pages&contents=write";

	public static final SAMPLES:Array<String> = [
		"feat(parser): add support for new target (#12)",
		"fix: null access when reading haxelib.json (#14)",
		"fix(cli): crash on empty input",
		"chore: bump dev dependencies",
		"docs: update readme",
		"perf!: new cache format",
		"✨ Add dark mode",
		":bug: Fix crash on resize",
		"[Removed] old --legacy flag",
		"Deprecate the v1 API"
	];

	public static inline final FIRST_VERSION = "0.0.1";
	public static inline final FIRST_LICENSE = "MIT";

	public static function keys(options:Array<Option>):Array<String>
		return [for (o in options) o.key];

	public static function label(options:Array<Option>, key:String):String {
		for (o in options)
			if (o.key == key)
				return o.label;
		return key;
	}

	public static function service(id:String):Null<Service> {
		for (s in SERVICES)
			if (s.id == id)
				return s;
		return null;
	}
}
