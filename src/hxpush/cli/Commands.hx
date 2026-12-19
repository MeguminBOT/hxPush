package hxpush.cli;

import hxpush.cli.Term.ask;
import hxpush.cli.Term.fail;
import hxpush.core.Config;
import hxpush.core.Manifest.FieldKind;
import hxpush.core.Manifest.ManifestTools;
import hxpush.core.Options;
import hxpush.core.ReleaseNotes;
import hxpush.core.Semver;
import hxpush.server.Api;

/**
	The UI's screens as commands. Each one goes through the same API routes as the UI, for the library in the
	current folder.
**/
class Commands {
	final api:Api;

	public final path:String;

	public function new(dir:String) {
		path = Config.normalizePath(dir);
		api = new Api(path);
	}

	public function call(route:String, input:Dynamic):Dynamic {
		var result:Dynamic = try api.call(route, input) catch (e:String) {
			notice();
			fail(terms(e));
			null;
		}
		if (route == "settings/save")
			Paint.reset();
		notice();
		return result;
	}

	var told:Null<String>;

	/** The security notice, printed once, as soon as reading the settings raised it. **/
	function notice():Void {
		var text = Config.securityNotice();
		if (text != null && text != told) {
			told = text;
			Sys.println(Paint.warn(text) + "\n");
		}
	}

	/** The UI's messages name its tabs; here they name the commands that do the same. **/
	public static function terms(message:String):String {
		for (pair in [
			["Review them on the Config tab.", "Run hxpush approve to review them."],
			["connect your haxelib account in Accounts, or turn off Submit to haxelib in the Config tab", "run hxpush accounts connect haxelib, or hxpush config set publishHaxelib off"],
			["connect your GitHub account in Accounts, or turn off GitHub release in the Config tab", "run hxpush accounts connect github, or hxpush config set publishGitHub off"],
			["Turn off GitHub release in the Config tab.", "Run hxpush config set publishGitHub off."],
			["Turn it off in the Config tab.", "Turn it off with hxpush config set."],
			["Start over in Settings to delete", "Run hxpush security reset to delete"],
			["reload and read them again", "read them again"]
		])
			message = StringTools.replace(message, pair[0], pair[1]);
		return StringTools.endsWith(message, "you have not approved") ? message + ": run hxpush approve to review them" : message;
	}

	public function library():Dynamic
		return call("library", {path: path});

	public static function manifestOf(detail:Dynamic):Dynamic
		return detail.manifestText == null ? null : haxe.Json.parse(ManifestTools.stripBom(detail.manifestText));

	public static function indent(text:String, by = "  "):String
		return [for (line in text.split("\n")) by + line].join("\n");

	public function release(args:Array<String>):Void {
		var bump:Null<String> = null;
		var dryRun = false;
		var yes = false;
		var approve = false;
		var notesFile:Null<String> = null;
		var i = 0;
		while (i < args.length) {
			switch args[i] {
				case "patch", "minor", "major": bump = args[i];
				case "--dry-run": dryRun = true;
				case "--yes", "-y": yes = true;
				case "--approve-commands": approve = true;
				case "--notes":
					i++;
					if (i >= args.length)
						fail("--notes needs a file");
					notesFile = args[i];
				default: fail('Unknown release argument: ${args[i]}');
			}
			i++;
		}

		var detail = library();
		var manifest:Dynamic = manifestOf(detail);
		var current:String = manifest == null ? "" : manifest.version;
		Sys.println(Paint.title('${manifest == null ? "This folder" : manifest.name} ${current}') + Paint.dim('  ($path)'));
		if (detail.repoFile != null)
			Sys.println('Using ${detail.repoFile} from the repository');
		if (detail.unapproved) {
			commandsAndHooks(detail);
			if (approve) {
				call("config/approve", {path: path, hash: detail.commandsHash});
				Sys.println(Paint.good("Approved."));
			}
		}

		var plan:Dynamic = call("release/plan", {path: path, bump: bump == null ? "patch" : bump});
		if (bump == null && plan.resume != true && !dryRun && !yes && plan.version != "") {
			var base = Semver.parse(current);
			if (base != null) {
				var answer = ask('\nBump: [p]atch ${base.bump(Patch)}, [m]inor ${base.bump(Minor)}, ma[j]or ${base.bump(Major)} (Enter for patch): ');
				bump = switch answer == null ? "" : answer.toLowerCase() {
					case "m", "minor": "minor";
					case "j", "major": "major";
					case "", "p", "patch": "patch";
					default:
						fail("Nothing was changed.");
						"";
				}
				if (bump != "patch")
					plan = call("release/plan", {path: path, bump: bump});
			}
		}
		if (bump == null)
			bump = "patch";

		var notes:String = plan.notes;
		var edited = false;
		if (notesFile != null) {
			notes = StringTools.trim(StringTools.replace(sys.io.File.getContent(notesFile), "\r\n", "\n"));
			edited = true;
		}
		printPlan(plan, current, notes);
		var problems:Array<String> = plan.problems;
		if (problems.length > 0)
			fail(dryRun ? "\nDry run failed. Nothing was changed." : "\nNot released. Nothing was changed.");
		if (dryRun) {
			Sys.println(Paint.good("\nDry run passed. Nothing was changed."));
			return;
		}

		var version:String = plan.version;
		while (!yes) {
			var answer = ask(plan.resume == true ? '\nFinish the release of $version? [y]es, [n]o: ' : '\nRelease $version? [y]es, [e]dit the notes, [n]o: ');
			switch answer == null ? null : answer.toLowerCase() {
				case null:
					fail("Nothing was changed. Add --yes to release without being asked.");
				case "y", "yes":
					yes = true;
				case "e", "edit" if (plan.resume != true):
					notes = try Term.edit(path, notes) catch (e:String) {
						Sys.println(Paint.bad(e));
						notes;
					}
					edited = true;
					Sys.println(Paint.title("\nRelease notes\n") + Paint.notes(indent(notes)));
				default:
					fail("Nothing was changed.");
			}
		}

		publish(bump, edited ? notes : null);
	}

	public function publish(bump:String, notes:Null<String>):Void {
		Sys.println("");
		try {
			api.release(path, bump, notes, line -> Sys.println(StringTools.startsWith(line, "Released ") ? Paint.good(indent(line, "      ")) : indent(line, "      ")), (n, total, name) -> {
				Sys.println(Paint.accent('[$n/$total]') + ' $name');
				Sys.stdout().flush();
			});
		} catch (e:String) {
			fail('\nFailed: ${terms(e)}');
		}
	}

	public function printPlan(plan:Dynamic, current:String, notes:String):Void {
		if (plan.version != "") {
			if (plan.resume == true)
				Sys.println(Paint.strong('\nFinishing the release of ${plan.version}'));
			else
				Sys.println('\n${Paint.title("Version")}  $current -> ${Paint.good(plan.version)}' + Paint.dim('  (tag ${plan.tag}, last tag ${plan.previousTag == null ? "none" : plan.previousTag})'));
			if (notes != "")
				Sys.println(Paint.title("\nRelease notes\n") + Paint.notes(indent(notes)));
			var steps:Array<String> = plan.steps;
			Sys.println(Paint.title("\nSteps"));
			for (i => step in steps)
				Sys.println('  ${Paint.accent(Std.string(i + 1) + ".")} $step');
		}
		var warnings:Array<String> = plan.warnings;
		var problems:Array<String> = plan.problems;
		if (warnings.length + problems.length > 0)
			Sys.println("");
		for (warning in warnings)
			Sys.println('${Paint.warn("Warning:")} $warning');
		for (problem in problems)
			Sys.println(Paint.problems([terms(problem)]));
	}

	function commandsAndHooks(detail:Dynamic):Void {
		var effective:Dynamic = detail.effective;
		for (command in [effective.beforeCommand, effective.afterCommand])
			if (command != "")
				Sys.println('${Paint.warn("Command from the repository:")} $command');
		var hooks:Array<String> = detail.hooks;
		for (hook in hooks)
			Sys.println('${Paint.warn("Git hook in this folder:")} $hook');
	}

	/** The folder's git hooks and repository commands, and approving them. **/
	public function approve():Void {
		var detail = library();
		if (detail.unapproved != true) {
			Sys.println("Nothing to approve.");
			return;
		}
		commandsAndHooks(detail);
		Sys.println("These run when hxPush commits or releases. Read them before approving.");
		if (ask("Approve them? Type yes: ") != "yes")
			fail("Nothing was changed.");
		call("config/approve", {path: path, hash: detail.commandsHash});
		Sys.println(Paint.good("Approved."));
	}

	public function list(refresh:Bool):Void {
		if (refresh)
			call("haxelib/libraries", {});
		var state:Dynamic = call("state", {});
		var libraries:Array<Dynamic> = state.libraries;
		var names = [for (lib in libraries) if (lib.name != null) (lib.name : String).toLowerCase()];
		Sys.println(Paint.title("Your libraries"));
		if (libraries.length == 0)
			Sys.println("  none yet: run hxpush add <folder>");
		for (lib in libraries)
			Sys.println('  ${pad(lib.name == null ? "(no haxelib.json)" : lib.name, 24)} ${Paint.setting(pad(lib.version == null ? "" : lib.version, 12))} ${Paint.dim(lib.path)}');
		var haxelib:Dynamic = state.haxelib;
		if (haxelib == null) {
			Sys.println(state.accounts.haxelib == null ? "\nRun hxpush accounts connect haxelib to see your libraries there." : "\nRun hxpush list --refresh to ask haxelib for your libraries.");
			return;
		}
		var remote:Array<Dynamic> = [for (lib in (haxelib.libraries : Array<Dynamic>)) if (names.indexOf((lib.name : String).toLowerCase()) < 0) lib];
		if (remote.length > 0) {
			Sys.println(Paint.title("\nOn haxelib, no folder here yet"));
			for (lib in remote)
				Sys.println('  ${pad(lib.name, 24)} ${Paint.setting(lib.latestVersion)}');
		}
		if (haxelib.warning != "")
			Sys.println(Paint.warn('\n${haxelib.warning}'));
	}

	public static function pad(text:String, width:Int):String
		return StringTools.rpad(text, " ", width);

	public function add(folder:Null<String>):Void {
		var result:Dynamic = call("library/add", {path: folder == null ? path : folder});
		Sys.println('${Paint.good("Added")} ${result.path}');
	}

	public static function parseField(kind:FieldKind, value:String):Dynamic
		return switch kind {
			case Text | Note: value;
			case List: [for (part in value.split(",")) if (StringTools.trim(part) != "") StringTools.trim(part)];
			case Deps:
				var deps:haxe.DynamicAccess<String> = {};
				for (part in value.split(","))
					if (StringTools.trim(part) != "") {
						var pair = part.split(":");
						deps.set(StringTools.trim(pair[0]), pair.length > 1 ? StringTools.trim(pair[1]) : "");
					}
				deps;
			case Docs:
				var docs:haxe.DynamicAccess<String> = {};
				for (part in value.split(",")) {
					var pair = part.split("=");
					if (pair.length == 2 && ["defines", "metadata"].indexOf(StringTools.trim(pair[0])) >= 0)
						docs.set(StringTools.trim(pair[0]), StringTools.trim(pair[1]));
				}
				docs;
		}

	public static function showField(kind:FieldKind, value:Dynamic):String {
		if (value == null)
			return "";
		return switch kind {
			case Text | Note: Std.string(value);
			case List: Std.isOfType(value, Array) ? (value : Array<String>).join(", ") : Std.string(value);
			case Deps: [for (name in Reflect.fields(value)) Reflect.field(value, name) == "" ? name : '$name:${Reflect.field(value, name)}'].join(", ");
			case Docs: [for (name in Reflect.fields(value)) '$name=${Reflect.field(value, name)}'].join(", ");
		}
	}

	public function manifest(args:Array<String>):Void {
		var detail = library();
		var manifest:Dynamic = manifestOf(detail);
		var file:String = detail.effective.manifestPath;
		if (args.length == 0) {
			if (manifest == null)
				fail('No $file here. Set its fields with hxpush manifest set <field> <value>.');
			Sys.println(Paint.json(StringTools.rtrim(detail.manifestText)));
			var problems = ManifestTools.validate(manifest);
			Sys.println("\n" + (problems.length == 0 ? Paint.good("All required fields present") : Paint.problems(problems)));
			return;
		}
		if (manifest == null)
			manifest = {};
		var key = args.length > 1 ? args[1] : "";
		var field = Lambda.find(ManifestTools.FIELDS, f -> f.key == key);
		if (field == null)
			fail('Fields: ${[for (f in ManifestTools.FIELDS) f.key].join(", ")}');
		switch args[0] {
			case "set":
				var value = args.slice(2).join(" ");
				Reflect.setField(manifest, key, parseField(field.kind, value));
			case "unset":
				if (field.required)
					fail('$key is required');
				Reflect.deleteField(manifest, key);
			default:
				fail("Use hxpush manifest, manifest set <field> <value> or manifest unset <field>");
		}
		var result:Dynamic = call("manifest/save", {path: path, manifest: manifest});
		Sys.println(result.committed ? Paint.good('Saved and committed $file') : 'Saved $file, nothing changed');
	}

	public function changelog(args:Array<String>):Void {
		var detail = library();
		var file:String = detail.effective.changelogPath;
		if (args.length == 0) {
			Sys.println(detail.changelog == null ? 'No $file yet. hxpush changelog add writes one.' : Paint.notes(StringTools.rtrim(detail.changelog)));
			return;
		}
		if (args[0] != "add")
			fail("Use hxpush changelog, or changelog add [patch|minor|major]");
		var bump = args.length > 1 ? args[1] : "patch";
		var plan:Dynamic = call("release/plan", {path: path, bump: bump});
		var text:Dynamic = call("changelog/section", {path: path, text: detail.changelog, bump: bump, notes: plan.notes});
		var result:Dynamic = call("changelog/save", {path: path, text: text.text});
		Sys.println(result.committed ? Paint.good('Added a section for ${plan.version} to $file and committed it') : '$file did not change');
	}

	static final SWITCHES:Array<String> = Options.keys(Options.LIBRARY_SWITCHES);
	static final TEXTS:Array<String> = Options.keys(Options.LIBRARY_TEXTS);

	public static function onOff(key:String, value:String):Bool
		return switch value.toLowerCase() {
			case "on", "true", "yes": true;
			case "off", "false", "no": false;
			default:
				fail('$key takes on or off');
				false;
		}

	public function config(args:Array<String>):Void {
		var detail = library();
		if (args.length == 0) {
			var effective:Dynamic = detail.effective;
			for (key in TEXTS)
				Sys.println('  ${pad(key, 18)} ${Paint.value(Reflect.field(effective, key))}');
			for (key in SWITCHES)
				Sys.println('  ${pad(key, 18)} ${Paint.value(Reflect.field(effective, key) ? "on" : "off")}');
			Sys.println('  ${pad("ownRules", 18)} ${Paint.value(effective.overrideRules ? "on" : "off")}');
			if (detail.repoFile != null)
				Sys.println(Paint.warn('\n${detail.repoFile} in this repository overrides some of these.'));
			return;
		}
		if (args[0] != "set" || args.length < 3)
			fail("Use hxpush config, or config set <key> <value>");
		var key = args[1] == "ownRules" ? "overrideRules" : args[1];
		var value:Dynamic = args.slice(2).join(" ");
		if (SWITCHES.indexOf(key) >= 0 || key == "overrideRules")
			value = onOff(key, value);
		else if (TEXTS.indexOf(key) < 0)
			fail('Keys: ${TEXTS.concat(SWITCHES).concat(["ownRules"]).join(", ")}');
		var change:Dynamic = {};
		Reflect.setField(change, key, value);
		call("config/save", {path: path, config: change});
		Sys.println('$key: ${Paint.value(value == true ? "on" : value == false ? "off" : value)}');
	}

	public function templates(args:Array<String>):Void {
		var settings:Dynamic = (call("state", {}) : Dynamic).settings;
		var ids = [for (p in ReleaseNotes.PRESETS) p.id].concat([ReleaseNotes.CUSTOM]);
		if (args.length == 0) {
			Sys.println(settings.useTemplates ? 'Templates are on, using ${Paint.setting(settings.template)}.' : "Templates are off: release notes are the commit subjects as written.");
			Sys.println(Paint.title("\nTemplates"));
			for (p in ReleaseNotes.PRESETS)
				Sys.println('  ${Paint.accent(pad(p.id, 14))} ${p.label}');
			Sys.println('  ${Paint.accent(pad(ReleaseNotes.CUSTOM, 14))} your own rules, edited in ${AppInfo.SLUG} cli or the web UI');
			return;
		}
		var change:Dynamic = switch args[0] {
			case "on": {useTemplates: true};
			case "off": {useTemplates: false};
			case "use" if (args.length > 1 && ids.indexOf(args[1]) >= 0): {useTemplates: true, template: args[1]};
			default:
				fail('Use hxpush templates on, off, or use <${ids.join("|")}>');
				null;
		}
		call("settings/save", {settings: change});
		templates([]);
	}

	public function accounts(args:Array<String>):Void {
		var preferences = new Preferences(this);
		if (args.length == 0) {
			var saved:Dynamic = (call("state", {}) : Dynamic).accounts;
			for (service in Options.SERVICES)
				if (service.id != "git")
					Sys.println('  ${pad(service.id, 10)} ${Paint.value(pad(Preferences.accountLine(Reflect.field(saved, service.id)), 26))} ${service.name}');
			preferences.printGit();
			return;
		}
		var service:Null<Service> = args.length == 2 ? Options.service(args[1]) : null;
		if (service == null || service.id == "git" && args[0] != "test")
			fail('Use hxpush accounts, or accounts connect|test|disconnect <${[for (s in Options.SERVICES) s.id].join("|")}>');
		switch args[0] {
			case "connect":
				if (!preferences.connect(service))
					fail("Nothing was saved.");
			case "test":
				if (!preferences.test(service))
					fail("The test did not pass.");
			case "disconnect": preferences.disconnect(service);
			default: fail("Use hxpush accounts connect, test or disconnect");
		}
	}

	public function settings(args:Array<String>):Void {
		var switches:Array<Option> = Options.SECURITY.concat(Options.PRIVACY).concat(Options.CLEANUP).concat(Options.TERMINAL);
		var choices:Array<{key:String, values:Array<String>}> = [
			{key: "startIn", values: Options.keys(Options.START)},
			{key: "theme", values: Options.keys(Options.THEMES)}
		];
		if (args.length == 0) {
			var settings:Dynamic = (call("state", {}) : Dynamic).settings;
			for (option in switches)
				Sys.println('  ${pad(option.key, 20)} ${Paint.value(pad(Reflect.field(settings, option.key) ? "on" : "off", 8))} ${option.label}');
			for (choice in choices)
				Sys.println('  ${pad(choice.key, 20)} ${Paint.value(pad(Reflect.field(settings, choice.key), 8))} ${Paint.dim(choice.values.join(", "))}');
			return;
		}
		if (args[0] != "set" || args.length != 3)
			fail("Use hxpush settings, or settings set <key> <value>");
		var key = args[1];
		var value:Dynamic = args[2];
		var choice = Lambda.find(choices, c -> c.key == key);
		if (Options.keys(switches).indexOf(key) >= 0)
			value = onOff(key, args[2]);
		else if (choice == null)
			fail('Keys: ${Options.keys(switches).concat([for (c in choices) c.key]).join(", ")}');
		else if (choice.values.indexOf(args[2]) < 0)
			fail('$key takes ${choice.values.join(", ")}');
		var change:Dynamic = {};
		Reflect.setField(change, key, value);
		call("settings/save", {settings: change});
		Sys.println('$key: ${Paint.value(value == true ? "on" : value == false ? "off" : value)}');
	}
}
