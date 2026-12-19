package hxpush.core;

import hxpush.core.ReleaseNotes.Rule;
import hxpush.secrets.Signer.SignatureCheck;

/** App-wide settings. Mirrors the Settings screen. Defaults are privacy first. **/
typedef GlobalConfig = {
	var offlineMode:Bool;
	var saveErrorLogs:Bool;
	var checkForUpdates:Bool;
	var theme:String; // "system" | "light" | "dark"
	var startIn:String; // "web" | "cli"
	var colors:Bool;
	var useTemplates:Bool;
	var template:String; // a ReleaseNotes.PRESETS id, or "custom" for `rules`
	var rules:Array<Rule>; // the custom template
	var stripPrNumbers:Bool;
	var capitalizeFirst:Bool;
	var requireVerification:Bool;
	var encryptLogins:Bool;
	var securityAnswered:Array<String>;
}

/** Per library release settings. Mirrors the Config tab. Kept in the app config, overridable by a file in the repository. **/
typedef LibraryConfig = {
	var path:String;
	var tagFormat:String;
	var branch:String;
	var changelogPath:String;
	var manifestPath:String;
	var beforeCommand:String; // failure stops the release
	var afterCommand:String;
	var publishGitHub:Bool;
	var publishGitLab:Bool;
	var publishGitea:Bool; // Codeberg, Gitea, Forgejo
	var publishHaxelib:Bool;
	var updateChangelog:Bool;
	var dryRunFirst:Bool;
	var overrideRules:Bool; // false = use GlobalConfig.rules
	var rules:Array<Rule>;
}

/** Steps of a release that stopped part way, so running it again continues instead of starting over. **/
typedef UnfinishedRelease = {
	var path:String;
	var version:String;
	var tag:String;
	var commit:String;
	var notes:String;
	var ?markdown:String;
	var done:Array<String>;
}

typedef ResolvedLibrary = {
	var config:LibraryConfig;
	var repoFile:Bool;
	var unapprovedCommands:Bool;
	var commandsHash:String;
	var hooks:Array<String>;
}

class Config {
	public static function defaults():GlobalConfig {
		return {
			offlineMode: true,
			saveErrorLogs: false,
			checkForUpdates: false,
			theme: "system",
			startIn: "web",
			colors: true,
			useTemplates: false,
			template: "conventional",
			rules: ReleaseNotes.CONVENTIONAL.copy(),
			stripPrNumbers: false,
			capitalizeFirst: true,
			requireVerification: true,
			encryptLogins: true,
			securityAnswered: [],
		};
	}

	public static function libraryDefaults(path:String):LibraryConfig {
		return {
			path: path,
			tagFormat: "v{version}",
			branch: "main",
			changelogPath: "CHANGELOG.md",
			manifestPath: "haxelib.json",
			beforeCommand: "",
			afterCommand: "",
			publishGitHub: false,
			publishGitLab: false,
			publishGitea: false,
			publishHaxelib: true,
			updateChangelog: true,
			dryRunFirst: true,
			overrideRules: false,
			rules: [],
		};
	}

	public static function repoFileName():String
		return "." + AppInfo.SLUG + ".json";

	public static function load():GlobalConfig {
		var cfg = defaults();
		var stored:Dynamic = Reflect.field(read(), "global");
		if (stored != null)
			overlay(cfg, stored);
		return cfg;
	}

	public static function save(cfg:GlobalConfig):Void {
		var data = read();
		Reflect.setField(data, "global", cfg);
		write(data);
	}

	public static function saveLibrary(cfg:LibraryConfig):Void {
		var data = read();
		var entry:Dynamic = libraryEntry(data, normalizePath(cfg.path));
		for (field in Reflect.fields(cfg))
			Reflect.setField(entry, field, Reflect.field(cfg, field));
		entry.path = normalizePath(cfg.path);
		write(data);
	}

	public static function libraryPaths():Array<String> {
		var entries:Array<Dynamic> = read().libraries;
		return entries == null ? [] : [for (e in entries) e.path];
	}

	/** The user's own settings for a library, without the repository file. This is what gets edited and saved. **/
	public static function userLibrary(path:String):LibraryConfig {
		path = normalizePath(path);
		var cfg = libraryDefaults(path);
		overlay(cfg, libraryEntry(read(), path));
		cfg.path = path;
		return cfg;
	}

	public static function accounts():Dynamic {
		var accounts:Dynamic = read().accounts;
		return accounts == null ? {} : accounts;
	}

	/** Names and addresses only. Secrets go to the keychain, never here. Null removes the account. **/
	public static function saveAccount(service:String, info:Null<{key:String, username:String, url:String}>):Void {
		var data = read();
		if (data.accounts == null)
			data.accounts = {};
		if (info == null)
			Reflect.deleteField(data.accounts, service);
		else
			Reflect.setField(data.accounts, service, info);
		write(data);
	}

	/** The last list fetched from haxelib for this user, or null. **/
	public static function haxelibLibraries(username:String):Dynamic {
		var cached:Dynamic = read().haxelibLibraries;
		return cached != null && cached.username == username ? cached.list : null;
	}

	public static function saveHaxelibLibraries(username:String, list:Dynamic):Void {
		var data = read();
		data.haxelibLibraries = {username: username, list: list};
		write(data);
	}

	public static function unfinishedRelease(path:String):Null<UnfinishedRelease> {
		path = normalizePath(path);
		var list:Array<Dynamic> = Std.isOfType(read().releases, Array) ? read().releases : [];
		for (release in list)
			if (release.path == path && Std.isOfType(release.done, Array))
				return release;
		return null;
	}

	/** Null removes it. **/
	public static function saveUnfinishedRelease(path:String, release:Null<UnfinishedRelease>):Void {
		path = normalizePath(path);
		var data = read();
		var list:Array<Dynamic> = Std.isOfType(data.releases, Array) ? data.releases : [];
		list = [for (r in list) if (r.path != path) r];
		if (release != null) {
			release.path = path;
			list.push(release);
		}
		if (list.length == 0)
			Reflect.deleteField(data, "releases");
		else
			data.releases = list;
		write(data);
	}

	/** Defaults, then the user's app config, then the optional file in the repository. **/
	public static function resolveLibrary(path:String):ResolvedLibrary {
		path = normalizePath(path);
		var cfg = libraryDefaults(path);
		var entry:Dynamic = libraryEntry(read(), path);
		overlay(cfg, entry);
		cfg.path = path;

		var file = path + "/" + repoFileName();
		var repoFile = sys.FileSystem.exists(file);
		var commandsHash = "";
		var unapproved = false;
		var commands:Array<String> = [];
		if (repoFile) {
			var repo:Dynamic = parse(file);
			var before = cfg.beforeCommand;
			var after = cfg.afterCommand;
			overlay(cfg, repo);
			cfg.path = path;
			if (cfg.beforeCommand != before || cfg.afterCommand != after)
				commands = [cfg.beforeCommand, cfg.afterCommand];
		}
		var hooks = sys.FileSystem.exists(path) ? new hxpush.git.Git(path).hooks() : [];
		if (commands.length > 0 || hooks.length > 0) {
			commandsHash = haxe.crypto.Sha256.encode(haxe.Json.stringify([commands, [for (h in hooks) h.name + ":" + h.digest]]));
			unapproved = Reflect.field(entry, "approvedCommands") != commandsHash;
		}
		requireInside(cfg.changelogPath, "changelogPath");
		requireInside(cfg.manifestPath, "manifestPath");
		return {
			config: cfg,
			repoFile: repoFile,
			unapprovedCommands: unapproved,
			commandsHash: commandsHash,
			hooks: [for (h in hooks) h.name]
		};
	}

	public static function approveCommands(path:String, commandsHash:String):Void {
		var data = read();
		libraryEntry(data, normalizePath(path)).approvedCommands = commandsHash;
		write(data);
	}

	public static function normalizePath(path:String):String
		return haxe.io.Path.removeTrailingSlashes(StringTools.replace(sys.FileSystem.absolutePath(path), "\\", "/"));

	/** The file to write, refused when links would take the write outside the folder. **/
	public static function fileInside(folder:String, relative:String, name = "changelogPath"):String {
		requireInside(relative, name);
		var file = '$folder/$relative';
		var probe = sys.FileSystem.exists(file) ? file : haxe.io.Path.directory(file);
		if (!sys.FileSystem.exists(probe))
			return file;
		function real(p:String) {
			var full = haxe.io.Path.removeTrailingSlashes(StringTools.replace(sys.FileSystem.fullPath(p), "\\", "/"));
			return Sys.systemName() == "Windows" ? full.toLowerCase() : full;
		}
		var root = real(folder);
		var target = real(probe);
		if (target != root && !StringTools.startsWith(target, root + "/"))
			throw '$relative leads outside the library folder';
		return file;
	}

	public static function requireInside(path:String, name:String):Void {
		var p = StringTools.replace(path, "\\", "/");
		if (p == "" || StringTools.startsWith(p, "/") || p.indexOf(":") >= 0 || p.split("/").indexOf("..") >= 0)
			throw '$name must be a relative path inside the library folder: $path';
		for (part in p.toLowerCase().split("/"))
			if (~/^(\.git|git~\d+)[. ]*$/.match(part))
				throw '$name must not point into the .git folder: $path';
		var extension = haxe.io.Path.extension(p).toLowerCase();
		var allowed = name == "manifestPath" ? ["json"] : ["", "md", "markdown", "txt"];
		if (allowed.indexOf(extension) < 0)
			throw '$name has a file type that cannot be edited here: $path';
	}

	static function overlay(target:Dynamic, source:Dynamic):Void {
		for (field in Reflect.fields(target)) {
			var value:Dynamic = Reflect.field(source, field);
			if (value == null)
				continue;
			var current:Dynamic = Reflect.field(target, field);
			if (field == "rules") {
				if (Std.isOfType(value, Array))
					Reflect.setField(target, field, [for (r in (value : Array<Dynamic>)) if (isRule(r)) r]);
			} else if (field == "securityAnswered") {
				if (Std.isOfType(value, Array))
					Reflect.setField(target, field, [for (v in (value : Array<Dynamic>)) if (Std.isOfType(v, String)) v]);
			} else if (sameType(current, value))
				Reflect.setField(target, field, value);
		}
	}

	static function sameType(current:Dynamic, value:Dynamic):Bool {
		if (Std.isOfType(current, String))
			return Std.isOfType(value, String);
		if (Std.isOfType(current, Bool))
			return Std.isOfType(value, Bool);
		return Std.isOfType(value, Int);
	}

	static function isRule(r:Dynamic):Bool
		return r != null && Std.isOfType(r.pattern, String) && Std.isOfType(r.replace, String) && Std.isOfType(r.group, String)
			&& Std.isOfType(r.active, Bool);

	static function libraryEntry(data:Dynamic, path:String):Dynamic {
		if (!Std.isOfType(data.libraries, Array))
			data.libraries = [];
		var libraries:Array<Dynamic> = data.libraries;
		for (entry in libraries)
			if (entry.path == path)
				return entry;
		var entry:Dynamic = {path: path};
		libraries.push(entry);
		return entry;
	}

	static var tampered = false;
	static var unchecked = false;
	static var replaced = false;

	/** True when security settings were found changed outside hxPush and were put back to safe values. **/
	public static function wasTampered():Bool
		return tampered;

	/** What to tell the person about the security settings, or null when there is nothing to say. **/
	public static function securityNotice():Null<String> {
		var safe = hxpush.secrets.Vault.available() ? "confirmation and encryption are on" : "confirmation is on";
		var notices:Array<String> = [];
		if (replaced)
			notices.push('Windows Hello is set up now and signs the security settings, so they were put back to safe values: $safe, and approvals and release commands were cleared. Approve and set them again.');
		if (tampered)
			notices.push('Security settings were changed outside hxPush, so they were put back to safe values: $safe, and approvals and release commands were cleared.');
		if (unchecked)
			notices.push('hxPush could not reach the key that signs its security settings, so it uses safe values for now: $safe, and approvals and release commands are off. If your keyring is locked, unlock it and try again. Saving a setting before then clears the approvals and release commands.');
		return notices.length == 0 ? null : notices.join(" ");
	}

	static function read():Dynamic {
		var file = Paths.configDir() + "/config.json";
		return sys.FileSystem.exists(file) ? guard(parse(file)) : {};
	}

	/** The settings that decide what runs without asking. Empty while they are all at their safe values. **/
	static function securityState(data:Dynamic):String {
		var global:Dynamic = data.global;
		var off = global != null && global.requireVerification == false;
		var plain = global != null && global.encryptLogins == false;
		var libraries:Array<Dynamic> = Std.isOfType(data.libraries, Array) ? data.libraries : [];
		var entries:Array<Array<String>> = [];
		for (e in (off ? [] : libraries)) {
			var fields = [text(e.path), text(e.beforeCommand), text(e.afterCommand), text(e.approvedCommands)];
			if (fields[1] != "" || fields[2] != "" || fields[3] != "")
				entries.push(fields);
		}
		entries.sort((a, b) -> Reflect.compare(a[0], b[0]));
		return !off && !plain && entries.length == 0 ? "" : "hxpush-settings:" + haxe.Json.stringify([off, plain, entries]);
	}

	static function text(value:Dynamic):String
		return Std.isOfType(value, String) ? value : "";

	/**
		Puts the security settings back to safe values unless their signature matches. A signature that does not match
		is a change made outside hxPush, and the safe values are saved. When the key cannot be reached, the safe values
		are used for now and the file is left as it is.
	**/
	static function guard(data:Dynamic):Dynamic {
		var state = securityState(data);
		unchecked = false;
		if (state == "")
			return data;
		var status = hxpush.secrets.Signer.status();
		if (status == Unsupported)
			return data;
		var signature:Dynamic = data.securitySignature;
		var result:SignatureCheck = status == Supported && Std.isOfType(signature, String) ? hxpush.secrets.Signer.check(state, signature) : Invalid;
		if (result == Valid)
			return data;
		if (data.global != null)
			for (field in ["requireVerification", "encryptLogins"])
				Reflect.deleteField(data.global, field);
		if (Std.isOfType(data.libraries, Array))
			for (e in (data.libraries : Array<Dynamic>))
				for (field in ["approvedCommands", "beforeCommand", "afterCommand"])
					Reflect.deleteField(e, field);
		Reflect.deleteField(data, "securitySignature");
		if (result == Unchecked) {
			unchecked = true;
			return data;
		}
		if (result == Replaced)
			replaced = true;
		else
			tampered = true;
		store(data);
		return data;
	}

	static function parse(file:String):Dynamic {
		return try haxe.Json.parse(sys.io.File.getContent(file)) catch (e:Dynamic) throw 'Could not read $file: $e';
	}

	static function write(data:Dynamic):Void {
		var state = securityState(data);
		if (state == "")
			Reflect.deleteField(data, "securitySignature");
		else
			switch hxpush.secrets.Signer.status() {
				case Unsupported:
					Reflect.deleteField(data, "securitySignature");
				case Broken:
					throw "hxPush's Windows Hello helper is missing or changed. Reinstall hxPush.";
				case Supported:
					var current:Dynamic = data.securitySignature;
					if (!Std.isOfType(current, String) || !hxpush.secrets.Signer.verify(state, current))
						data.securitySignature = hxpush.secrets.Signer.sign(state);
			}
		store(data);
	}

	static function store(data:Dynamic):Void {
		var dir = Paths.ensureConfigDir();
		var file = dir + "/config.json";
		sys.io.File.saveContent(file + ".tmp", haxe.Json.stringify(data, null, "  ") + "\n");
		if (sys.FileSystem.exists(file))
			sys.FileSystem.deleteFile(file);
		sys.FileSystem.rename(file + ".tmp", file);
	}
}

class Paths {
	static var secured = false;

	/** Creates the config folder, readable by this user only where the system supports that. **/
	public static function ensureConfigDir():String {
		var dir = configDir();
		sys.FileSystem.createDirectory(dir);
		if (!secured && Sys.systemName() != "Windows") {
			Sys.command(hxpush.secrets.Exec.locate("chmod"), ["700", dir]);
			secured = true;
		}
		return dir;
	}

	/** Where the library's own files are: the folder of run.n, or three up from `src/hxpush/Run.hx` when interpreted. **/
	public static function installDir():String {
		var dir = haxe.io.Path.directory(Sys.programPath());
		#if eval
		dir = haxe.io.Path.directory(haxe.io.Path.directory(dir));
		#end
		return dir;
	}

	/** Per-user config folder: %APPDATA%, $XDG_CONFIG_HOME or ~/.config, ~/Library/Application Support. **/
	public static function configDir():String {
		var override_ = Sys.getEnv(AppInfo.SLUG.toUpperCase() + "_CONFIG_DIR");
		if (override_ != null && override_ != "")
			return override_;
		var home = Sys.getEnv("HOME");
		var base = switch Sys.systemName() {
			case "Windows": Sys.getEnv("APPDATA");
			case "Mac": home + "/Library/Application Support";
			default: Sys.getEnv("XDG_CONFIG_HOME") != null ? Sys.getEnv("XDG_CONFIG_HOME") : home + "/.config";
		}
		return base + "/" + AppInfo.SLUG;
	}
}
