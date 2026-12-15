package hxpush.server;

import hxpush.core.Changelog;
import hxpush.core.Config;
import hxpush.core.LocalLibraries;
import hxpush.core.Manifest.ManifestTools;
import hxpush.core.Pipeline;
import hxpush.core.Release;
import hxpush.core.ReleaseNotes;
import hxpush.core.ReleaseNotes.Rule;
import hxpush.core.Semver.BumpKind;
import hxpush.git.Git;
import hxpush.haxelib.HaxelibClient;
import hxpush.hosts.Connection;
import hxpush.hosts.GitHost;
import hxpush.hosts.GitHubHost;
import hxpush.secrets.Redact;
import hxpush.secrets.SecretStore.KeychainStore;
import hxpush.secrets.Signer;
import hxpush.secrets.UserCheck;
import hxpush.secrets.Vault;
import hxpush.server.Server.Response;
import sys.FileSystem;
import sys.io.File;

/**
	JSON API used by the UI, on the same core code as the CLI. Every route is a POST with a JSON body.

	Libraries are addressed by folder, and only folders the user has added are accepted. Release note previews are
	computed here, never in the browser.
**/
class Api {
	final startDir:String;
	final lock = new sys.thread.Mutex();

	public function new(startDir:String)
		this.startDir = Config.normalizePath(startDir);

	/** Runs one route for the command line, so it takes the same path as the UI. Throws the error the UI would show. **/
	public function call(route:String, input:Dynamic):Dynamic {
		lock.acquire();
		var result:Dynamic = try dispatch("/api/" + route, input) catch (e:Dynamic) {
			lock.release();
			throw Redact.scrub(Std.string(e));
		}
		lock.release();
		if (result == null)
			throw 'unknown route $route';
		return result;
	}

	public function handle(req:Server.Request):Response {
		lock.acquire();
		var response = try {
			if (req.method != "POST")
				reply(405, {error: "use POST"});
			else {
				var result = dispatch(req.path, haxe.Json.parse(req.body == "" ? "{}" : req.body));
				result == null ? reply(404, {error: "unknown route"}) : reply(200, result);
			}
		} catch (e:Dynamic) {
			reply(400, {error: Redact.scrub(Std.string(e))});
		}
		lock.release();
		return response;
	}

	function reply(status:Int, body:Dynamic):Response
		return {status: status, contentType: "application/json; charset=utf-8", body: haxe.Json.stringify(body)};

	function dispatch(route:String, input:Dynamic):Dynamic {
		return switch route {
			case "/api/state": state();
			case "/api/library": library(known(input.path));
			case "/api/library/add": addLibrary(input.path);
			case "/api/manifest/save": saveManifest(known(input.path), input.manifest);
			case "/api/changelog/section": changelogSection(known(input.path), input.text, input.bump, input.notes);
			case "/api/changelog/save": saveChangelog(known(input.path), input.text);
			case "/api/config/save": saveConfig(known(input.path), input.config);
			case "/api/config/approve": approve(known(input.path), input.hash);
			case "/api/release/plan": plan(known(input.path), input.bump);
			case "/api/release/run": releaseRoute(known(input.path), input.bump, input.notes);
			case "/api/notes/preview": preview(input);
			case "/api/settings/save": saveSettings(input.settings);
			case "/api/account/connect": connect(input);
			case "/api/account/disconnect": disconnect(input.service);
			case "/api/account/secret": secret(input.service);
			case "/api/account/test": test(input);
			case "/api/haxelib/libraries": haxelibLibraries();
			case "/api/account/protection": protection();
			case "/api/account/protect": protect();
			case "/api/security/status": UserCheck.status();
			case "/api/security/test": testVerification();
			case "/api/security/choose": choose(input.id, input.yes == true);
			case "/api/security/reset": startOver();
			default: null;
		}
	}

	function paths():Array<String> {
		var paths = Config.libraryPaths();
		if (paths.indexOf(startDir) < 0 && FileSystem.exists('$startDir/haxelib.json'))
			paths.unshift(startDir);
		return paths;
	}

	function known(path:String):String {
		if (path == null || paths().indexOf(path) < 0)
			throw "That folder has not been added";
		return path;
	}

	function summary(path:String):Dynamic {
		var manifest:Dynamic = {};
		try
			manifest = ManifestTools.load(path + "/" + Config.userLibrary(path).manifestPath)
		catch (e:Dynamic) {}
		return {path: path, name: manifest.name, version: manifest.version};
	}

	function state():Dynamic {
		var git = new Git(startDir);
		var accounts:Dynamic = Config.accounts();
		return {
			libraries: [for (path in paths()) summary(path)],
			settings: Config.load(),
			accounts: accounts,
			securityNotice: Config.securityNotice(),
			securityPending: hxpush.core.SecuritySetup.pending(),
			encryption: Vault.available(),
			haxelib: accounts.haxelib == null ? null : Config.haxelibLibraries(accounts.haxelib.username),
			fields: [
				for (f in ManifestTools.FIELDS)
					{key: f.key, required: f.required, hint: f.hint, kind: Type.enumConstructor(f.kind)}
			],
			git: {name: git.setting("user.name"), email: git.setting("user.email"), helper: git.setting("credential.helper")},
			presets: ReleaseNotes.PRESETS,
			startDir: startDir,
			configDir: Paths.configDir()
		};
	}

	function addLibrary(path:String):Dynamic {
		if (path == null || StringTools.trim(path) == "" || !FileSystem.exists(path) || !FileSystem.isDirectory(path))
			throw "That folder does not exist";
		path = Config.normalizePath(StringTools.trim(path));
		if (Config.libraryPaths().indexOf(path) < 0)
			Config.saveLibrary(Config.libraryDefaults(path));
		return {path: path};
	}

	function library(path:String):Dynamic {
		var resolved = Config.resolveLibrary(path);
		var cfg = resolved.config;
		var manifestFile = '$path/${cfg.manifestPath}';
		var changelogFile = '$path/${cfg.changelogPath}';
		return {
			manifestText: FileSystem.exists(manifestFile) ? File.getContent(manifestFile) : null,
			changelog: FileSystem.exists(changelogFile) ? File.getContent(changelogFile) : null,
			config: Config.userLibrary(path),
			effective: cfg,
			repoFile: resolved.repoFile ? Config.repoFileName() : null,
			unapproved: resolved.unapprovedCommands,
			commandsHash: resolved.commandsHash,
			hooks: resolved.hooks
		};
	}

	/** Committing runs the folder's git hooks, so they have to be approved first. **/
	static function approved(path:String):hxpush.core.Config.LibraryConfig {
		var resolved = Config.resolveLibrary(path);
		if (resolved.unapprovedCommands)
			throw "This folder has git hooks or repository commands you have not approved. Review them on the Config tab.";
		return resolved.config;
	}

	function saveManifest(path:String, manifest:Dynamic):Dynamic {
		var cfg = approved(path);
		var problems = ManifestTools.validate(manifest);
		if (problems.length > 0)
			throw problems.join("; ");
		ManifestTools.save(Config.fileInside(path, cfg.manifestPath, "manifestPath"), manifest);
		var committed = new Git(path).commitFile(cfg.manifestPath, 'Update ${cfg.manifestPath}');
		return {committed: committed};
	}

	function changelogSection(path:String, text:Null<String>, bump:String, notes:String):Dynamic {
		var resolved = Config.resolveLibrary(path);
		var release = Pipeline.prepare(Config.load(), resolved, kind(bump));
		if (release.version == "")
			throw release.problems.join("; ");
		var section = '## [${release.version}] - ${Changelog.today()}\n\n${release.notesMarkdown == "" ? notes : release.notesMarkdown}';
		var source = text == null || text == "" ? "# Changelog\n\n## [Unreleased]\n" : StringTools.replace(text, "\r\n", "\n");
		return {text: Changelog.insertSection(source, section)};
	}

	function saveChangelog(path:String, text:String):Dynamic {
		var cfg = approved(path);
		var file = Config.fileInside(path, cfg.changelogPath);
		var crlf = FileSystem.exists(file) && File.getContent(file).indexOf("\r\n") >= 0;
		text = StringTools.replace(text, "\r\n", "\n");
		File.saveContent(file, crlf ? StringTools.replace(text, "\n", "\r\n") : text);
		return {committed: new Git(path).commitFile(cfg.changelogPath, 'Update ${cfg.changelogPath}')};
	}

	function saveConfig(path:String, config:Dynamic):Dynamic {
		var cfg = Config.userLibrary(path);
		for (field in Reflect.fields(cfg)) {
			var value:Dynamic = Reflect.field(config, field);
			if (value != null && field != "path")
				Reflect.setField(cfg, field, value);
		}
		Config.requireInside(cfg.changelogPath, "changelogPath");
		Config.requireInside(cfg.manifestPath, "manifestPath");
		var saved = Config.userLibrary(path);
		if (cfg.beforeCommand != saved.beforeCommand || cfg.afterCommand != saved.afterCommand)
			confirmChange("change the commands hxPush runs for a library");
		Config.saveLibrary(cfg);
		return {};
	}

	function approve(path:String, hash:String):Dynamic {
		if (Config.resolveLibrary(path).commandsHash != hash)
			throw "The commands changed; reload and read them again";
		confirmChange("approve git hooks or commands from a repository");
		Config.approveCommands(path, hash);
		return {};
	}

	function kind(bump:String):BumpKind
		return switch bump {
			case "major": Major;
			case "minor": Minor;
			default: Patch;
		}

	function plan(path:String, bump:String):Dynamic {
		var library = Config.resolveLibrary(path);
		var release = Pipeline.prepare(Config.load(), library, kind(bump));
		return {
			version: release.version,
			tag: release.tag,
			previousTag: release.previousTag,
			notes: release.notesPlain,
			steps: [for (step in release.steps) Pipeline.label(step, release.tag, library.config.updateChangelog)],
			resume: release.resume,
			problems: release.problems,
			warnings: release.warnings
		};
	}

	/** Problems found before anything runs are thrown; a failure while running comes back with the log so far. **/
	function releaseRoute(path:String, bump:String, notes:Null<String>):Dynamic {
		var lines:Array<String> = [];
		var started = false;
		return try {
			var version = release(path, bump, notes, line -> {
				started = true;
				lines.push(line);
			});
			{log: lines, error: null, version: version};
		} catch (e:Dynamic) {
			if (!started)
				throw e;
			{log: lines, error: Redact.scrub(Std.string(e)), version: ""};
		}
	}

	/** Checks, confirms the user and releases. Returns the version. The command line calls this too. **/
	public function release(path:String, bump:String, notes:Null<String>, log:String->Void, ?onStep:(Int, Int, String) -> Void):String {
		var library = Config.resolveLibrary(known(path));
		var plan = Pipeline.prepare(Config.load(), library, kind(bump));
		if (plan.problems.length > 0)
			throw plan.problems.join("; ");
		var saved = Pipeline.has(plan.steps, HaxelibSubmit) ? haxelibLogin() : null;
		var asked = saved != null && saved.asked;
		var hosts = new Map<String, GitHost>();
		if (Pipeline.has(plan.steps, HostRelease("github"))) {
			var token = gitHubToken();
			asked = asked || token.asked;
			hosts.set("github", new GitHubHost(GitHubHost.repoOf(new Git(library.config.path).remoteUrl()), token.value));
		}
		if (!asked)
			confirm('release ${plan.version}');
		Release.run(plan, library, notes, saved == null ? null : saved.login, hosts, log, onStep);
		return plan.version;
	}

	/** The saved haxelib login, unlocked. `asked` is true when that already confirmed the user. **/
	public static function haxelibLogin():{login:HaxelibLogin, asked:Bool} {
		var saved:Dynamic = Reflect.field(Config.accounts(), "haxelib");
		if (saved == null)
			throw "Connect your haxelib account first";
		var url:String = saved.url == null ? "" : saved.url;
		if (saved.key != keyFor("haxelib", saved.username, url))
			throw "The saved haxelib account was changed outside hxPush. Connect it again.";
		var unlocked = new KeychainStore().unlock(saved.key);
		if (unlocked.value == null)
			throw "The haxelib login is missing from the keychain. Connect it again.";
		return {login: {username: saved.username, hash: unlocked.value, site: url}, asked: unlocked.asked};
	}

	static function gitHubToken():{value:String, asked:Bool} {
		var saved:Dynamic = Reflect.field(Config.accounts(), "github");
		if (saved == null)
			throw "Connect your GitHub account first";
		if (saved.key != keyFor("github", "", ""))
			throw "The saved GitHub account was changed outside hxPush. Connect it again.";
		var unlocked = new KeychainStore().unlock(saved.key);
		if (unlocked.value == null)
			throw "The GitHub token is missing from the keychain. Connect it again.";
		return {value: unlocked.value, asked: unlocked.asked};
	}

	function preview(input:Dynamic):Dynamic {
		var rules:Null<Array<Rule>> = input.rules;
		var options = {stripPrNumbers: input.stripPrNumbers == true, capitalizeFirst: input.capitalizeFirst == true};
		return {
			text: ReleaseNotes.build(input.commits, rules, options, input.markdown == true ? Markdown : PlainText),
			errors: ReleaseNotes.validate(rules)
		};
	}

	function confirm(action:String):Void {
		if (Config.load().requireVerification)
			UserCheck.require('${AppInfo.NAME}: $action');
	}

	function confirmChange(action:String):Void
		hxpush.core.SecuritySetup.confirmChange(action);

	function choose(id:String, yes:Bool):Dynamic {
		hxpush.core.SecuritySetup.answer(id, yes);
		return {};
	}

	function startOver():Dynamic {
		hxpush.core.SecuritySetup.startOver();
		return {};
	}

	function protection():Dynamic {
		if (!Vault.available() || !Config.load().encryptLogins)
			return {supported: false, unprotected: []};
		var store = new KeychainStore();
		var accounts:Dynamic = Config.accounts();
		return {
			supported: true,
			unprotected: [for (service in Reflect.fields(accounts)) if (!store.isProtected(Reflect.field(accounts, service).key)) service]
		};
	}

	function protect():Dynamic {
		var store = new KeychainStore();
		var accounts:Dynamic = Config.accounts();
		for (service in Reflect.fields(accounts)) {
			var key:String = Reflect.field(accounts, service).key;
			if (!store.isProtected(key))
				store.unlock(key);
		}
		return {};
	}

	function testVerification():Dynamic {
		UserCheck.require('${AppInfo.NAME}: test the confirmation');
		return {};
	}

	function saveSettings(settings:Dynamic):Dynamic {
		var cfg = Config.load();
		if (cfg.requireVerification && settings != null && settings.requireVerification == false)
			confirmChange("turn off confirmation for sensitive actions");
		if (cfg.encryptLogins && settings != null && settings.encryptLogins == false) {
			if (hxpush.core.SecuritySetup.encryptionLocked())
				throw hxpush.core.SecuritySetup.LOCKED;
			confirmChange("keep saved logins without extra encryption");
		}
		if (!cfg.encryptLogins && settings != null && settings.encryptLogins == true) {
			hxpush.core.SecuritySetup.answer("encrypt", true);
			cfg = Config.load();
		}
		for (field in Reflect.fields(cfg)) {
			var value:Dynamic = Reflect.field(settings, field);
			if (value != null)
				Reflect.setField(cfg, field, value);
		}
		Config.save(cfg);
		return {};
	}

	function connect(input:Dynamic):Dynamic {
		var service:String = input.service;
		var secret:String = input.secret;
		var username = input.username == null ? "" : StringTools.trim(input.username);
		var url = input.url == null ? "" : StringTools.trim(input.url);
		if (["haxelib", "github", "gitlab", "gitea"].indexOf(service) < 0)
			throw "Unknown service";
		if (secret == null || secret == "")
			throw "Enter the password or token first";
		if (service == "haxelib" && username == "")
			throw "Enter your haxelib username";
		if (url != "")
			requireHttps(url);
		var key = keyFor(service, username, url);
		if (service == "haxelib") {
			secret = HaxelibClient.hashPassword(secret);
			Redact.register(secret);
			var haxelib = new HaxelibClient(url);
			if (!haxelib.loginIsValid(username, secret))
				throw haxelib.userExists(username) ? "Valid login: no. haxelib rejected the password. Nothing was saved."
					: 'Valid login: no. haxelib has no user called $username. Nothing was saved.';
		}
		Redact.register(secret);
		if (service == "github") {
			username = Connection.account(service, "", secret);
			if (username == null)
				throw "Valid login: no. GitHub rejected the token. Nothing was saved.";
		}
		var sealed = Vault.seal(secret);
		if (sealed == null)
			confirm('save a $service login');
		var store = new KeychainStore();
		var old:Dynamic = Reflect.field(Config.accounts(), service);
		store.write(key, sealed == null ? secret : sealed);
		if (old != null && old.key != key)
			store.remove(old.key);
		Config.saveAccount(service, {key: key, username: username, url: url});
		return {};
	}

	function account(service:String):Dynamic {
		var account:Dynamic = Reflect.field(Config.accounts(), service);
		if (account == null)
			throw "Not connected";
		return account;
	}

	function disconnect(service:String):Dynamic {
		var key:String = account(service).key;
		confirm('delete the stored $service login');
		new KeychainStore().remove(key);
		Config.saveAccount(service, null);
		return {};
	}

	/** Tries what was typed in the form, or the saved login when the box is empty. **/
	function test(input:Dynamic):Dynamic {
		var service:String = input.service;
		if (service == "git")
			return testGit();
		var secret:String = input.secret == null ? "" : input.secret;
		var username = input.username == null ? "" : StringTools.trim(input.username);
		var address = input.url == null ? "" : StringTools.trim(input.url);
		var typed = secret != "";
		if (!typed) {
			var saved = account(service);
			username = saved.username;
			address = saved.url;
			if (saved.key != keyFor(service, username, address))
				throw "The saved account was changed outside hxPush. Connect it again.";
			var stored = new KeychainStore().unlock(saved.key).value;
			if (stored == null)
				throw "The login is missing from the keychain";
			secret = stored;
		}
		if (service == "haxelib") {
			if (username == "")
				throw "Enter your haxelib username";
			if (address != "")
				requireHttps(address);
			if (typed)
				secret = HaxelibClient.hashPassword(secret);
			Redact.register(secret);
			var valid = new HaxelibClient(address).loginIsValid(username, secret);
			return {ok: valid, message: valid ? 'Connection works. Logged in as $username.' : "haxelib rejected this login."};
		}
		Redact.register(secret);
		if (service != "github")
			requireHttps(address);
		var name = Connection.account(service, address, secret);
		return {ok: name != null, message: name == null ? "The token was rejected." : 'Connection works. Logged in as $name.'};
	}

	/** Git has no login of its own: try each library's remote with the user's setup. **/
	function testGit():Dynamic {
		var lines:Array<String> = [];
		var ok = true;
		for (path in paths()) {
			var name = haxe.io.Path.withoutDirectory(path);
			try {
				var git = new Git(path);
				var remote = git.remoteUrl();
				if (remote == null) {
					ok = false;
					lines.push('$name: no remote named origin');
				} else if (git.canReach())
					lines.push('$name: connection works');
				else {
					ok = false;
					lines.push('$name: could not sign in to or reach its remote');
				}
			} catch (e:String) {
				ok = false;
				lines.push('$name: $e');
			}
		}
		return {ok: ok, message: lines.length == 0 ? "Add a library folder to test its remote." : Redact.scrub(lines.join("\n"))};
	}

	static function requireHttps(address:String):Void {
		var local = ~/^http:\/\/(127\.0\.0\.1|localhost|\[::1\])(:\d+)?(\/[^\s]*)?$/i;
		if (!~/^https:\/\/[^\/@\s]+(\/[^\s]*)?$/i.match(address) && !local.match(address))
			throw "The server address must start with https://, or http:// for a server on this computer, and contain no user name or password";
	}

	static function keyFor(service:String, username:String, address:String):String
		return switch service {
			case "haxelib": address == "" ? 'haxelib:$username' : 'haxelib:$username@$address';
			case "github": "github";
			default: '$service:$address';
		}

	function haxelibLibraries():Dynamic {
		var saved = account("haxelib");
		var username:String = saved.username;
		var list = new HaxelibClient(saved.url).listLibraries(username);
		Config.saveHaxelibLibraries(username, list);
		addLocalFolders([for (lib in list.libraries) lib.name]);
		return {};
	}

	function addLocalFolders(names:Array<String>):Void {
		var added = paths();
		var have = [for (path in added) {
			var name:Null<String> = summary(path).name;
			if (name != null)
				name.toLowerCase();
		}];
		var wanted = [for (name in names) if (have.indexOf(name.toLowerCase()) < 0) name];
		for (folder in LocalLibraries.find(wanted, added))
			Config.saveLibrary(Config.libraryDefaults(folder));
	}

	/** Only called when the user presses Show. **/
	function secret(service:String):Dynamic {
		var unlocked = new KeychainStore().unlock(account(service).key);
		if (!unlocked.asked)
			confirm('show the stored $service secret');
		return {secret: unlocked.value};
	}
}
