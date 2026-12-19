package hxpush.cli;

import hxpush.cli.Menu.Choice;
import hxpush.cli.Preferences.attempt;
import hxpush.core.Manifest.ManifestTools;
import hxpush.core.Options;
import hxpush.core.ReleaseNotes.Rule;
import hxpush.core.Semver;

class Interactive {
	static final BUMPS:Array<String> = ["patch", "minor", "major"];

	final startDir:String;
	final home:Commands;
	final preferences:Preferences;

	public function new(startDir:String) {
		this.startDir = startDir;
		home = new Commands(startDir);
		preferences = new Preferences(home);
	}

	public function run(openUi:Void->Void):Void {
		Preferences.questions("start", false);
		var at = 0;
		while (true) {
			var libraries:Array<Dynamic> = home.call("state", {}).libraries;
			var choices:Array<Choice> = [];
			var actions:Array<Void->Void> = [];
			function offer(choice:Choice, action:Void->Void):Void {
				choices.push(choice);
				actions.push(action);
			}
			for (lib in libraries) {
				var path:String = lib.path;
				var name:String = lib.name == null ? "(new library)" : lib.name;
				var version:String = lib.version == null ? "no haxelib.json" : lib.version;
				offer({label: '${Commands.pad(name, 24)} $version', value: version, hint: path}, () -> library(new Commands(path)));
			}
			offer({label: "Add a library folder"}, () -> add(startDir));
			offer({label: "Libraries on haxelib", hint: "The libraries on your account that have no folder here yet"}, remote);
			offer({label: "Templates", hint: "How commits become release notes"}, preferences.templates);
			offer({label: "Accounts", hint: "haxelib, GitHub and other logins"}, preferences.accounts);
			offer({label: "Settings"}, preferences.settings);
			offer({label: "Open the web UI"}, openUi);
			var picked = Menu.pick('${AppInfo.NAME} ${AppInfo.VERSION}', choices, at, "Quit");
			if (picked < 0)
				return;
			at = picked;
			attempt(actions[picked]);
		}
	}

	function add(suggested:String):Void {
		var folder = Term.text("Full path to the folder", suggested);
		if (folder != "")
			home.add(haxe.io.Path.isAbsolute(folder) ? folder : haxe.io.Path.join([startDir, folder]));
	}

	function remote():Void {
		while (true) {
			var state:Dynamic = home.call("state", {});
			if (state.accounts.haxelib == null) {
				Sys.println("Connect your haxelib account first.");
				if (Term.yesNo("Connect it now?", true))
					preferences.connect(Options.service("haxelib"));
				return;
			}
			if (state.haxelib == null) {
				preferences.lookUp();
				continue;
			}
			var local:Array<String> = [for (lib in (state.libraries : Array<Dynamic>)) if (lib.name != null) (lib.name : String).toLowerCase()];
			var missing:Array<Dynamic> = [
				for (lib in (state.haxelib.libraries : Array<Dynamic>))
					if (local.indexOf((lib.name : String).toLowerCase()) < 0) lib
			];
			if (state.haxelib.warning != "")
				Sys.println(Paint.warn(state.haxelib.warning));
			var choices:Array<Choice> = [
				for (lib in missing)
					{label: '${Commands.pad(lib.name, 24)} ${lib.latestVersion}', value: lib.latestVersion, hint: "To release it from here, add the folder with its source code"}
			];
			choices.push({label: "Ask haxelib again", hint: "Also looks for the folders of your libraries on this computer"});
			var picked = Menu.pick("On haxelib, no folder here yet", choices);
			if (picked < 0)
				return;
			attempt(picked == missing.length ? preferences.lookUp : () -> add(""));
		}
	}

	function library(commands:Commands):Void {
		var at = 0;
		while (true) {
			var detail:Dynamic = commands.library();
			var manifest:Dynamic = Commands.manifestOf(detail);
			if (detail.unapproved)
				Sys.println(Paint.warn("\nThis folder runs programs you have not approved. Review them under Config."));
			var picked = Menu.pick(manifest == null ? 'New library  ${commands.path}' : '${manifest.name} ${manifest.version}  ${commands.path}', [
				{label: "Release", hint: "Check, review the notes and release"},
				{label: "haxelib.json", hint: manifest == null ? "Not there yet. Create it here" : "Edit its fields"},
				{label: "Changelog"},
				{label: "Config", hint: "Release settings of this library"}
			], at);
			if (picked < 0)
				return;
			at = picked;
			attempt(() -> switch picked {
				case 0: release(commands);
				case 1: manifestFields(commands);
				case 2: changelog(commands);
				default: config(commands);
			});
		}
	}

	static function pickBump(current:String, preset:String):Null<String> {
		var base = Semver.parse(current);
		function next(kind:BumpKind):String
			return base == null ? "" : base.bump(kind).toString();
		var picked = Menu.pick("Version bump", [
			{label: 'patch  ${next(Patch)}', value: next(Patch), hint: "Fixes only"},
			{label: 'minor  ${next(Minor)}', value: next(Minor), hint: "New features"},
			{label: 'major  ${next(Major)}', value: next(Major), hint: "Breaking changes"}
		], BUMPS.indexOf(preset));
		return picked < 0 ? null : BUMPS[picked];
	}

	function release(commands:Commands):Void {
		var bump:Null<String> = null;
		var notes:Null<String> = null;
		while (true) {
			var manifest:Dynamic = Commands.manifestOf(commands.library());
			if (manifest == null)
				Term.fail("This folder has no haxelib.json. Create it under haxelib.json.");
			var plan:Dynamic = commands.call("release/plan", {path: commands.path, bump: bump == null ? "patch" : bump});
			var resume:Bool = plan.resume == true;
			if (bump == null && !resume) {
				bump = pickBump(manifest.version, "patch");
				if (bump == null)
					return;
				if (bump != "patch")
					plan = commands.call("release/plan", {path: commands.path, bump: bump});
			}
			var planned:String = plan.notes;
			commands.printPlan(plan, manifest.version, notes == null || resume ? planned : notes);
			var blocked = (plan.problems : Array<String>).length > 0;
			Sys.println(blocked ? Paint.bad("\nCannot release yet. Nothing was changed.") : Paint.good("\nChecks passed. Nothing was changed."));
			var choices:Array<Choice> = [];
			var actions:Array<String> = [];
			function offer(id:String, choice:Choice):Void {
				choices.push(choice);
				actions.push(id);
			}
			if (!blocked)
				offer("release", resume ? {label: 'Finish ${plan.version}', hint: "Run the steps that did not finish last time"}
					: {label: 'Release ${plan.version}', hint: "Commit, tag and push, then publish"});
			offer("check", {label: "Check again", hint: "A dry run. Changes nothing"});
			if (!resume) {
				offer("notes", {label: "Edit the notes", hint: "Opens your editor"});
				offer("bump", {label: "Change the version bump"});
			}
			var picked = Menu.pick("Release", choices);
			switch picked < 0 ? "" : actions[picked] {
				case "release":
					if ((plan.steps : Array<String>).indexOf("Submit to haxelib") >= 0)
						Sys.println(Paint.warn("A version on haxelib cannot be changed or removed afterwards."));
					if (Term.yesNo(resume ? 'Finish the release of ${plan.version}?' : 'Release ${plan.version}?', false)) {
						commands.publish(bump == null ? "patch" : bump, resume ? null : notes);
						return;
					}
				case "notes":
					attempt(() -> notes = Term.edit(commands.path, notes == null ? planned : notes));
				case "bump":
					var chosen = pickBump(manifest.version, bump);
					if (chosen != null)
						bump = chosen;
				case "check":
				default:
					return;
			}
		}
	}

	function manifestFields(commands:Commands):Void {
		var saved:Dynamic = Commands.manifestOf(commands.library());
		var draft:Dynamic = saved == null ? {version: Options.FIRST_VERSION, license: Options.FIRST_LICENSE} : saved;
		var changed = saved == null;
		var fields = ManifestTools.FIELDS.length;
		var at = 0;
		while (true) {
			var choices:Array<Choice> = [
				for (f in ManifestTools.FIELDS) {
					var shown = StringTools.replace(Commands.showField(f.kind, Reflect.field(draft, f.key)), "\n", " / ");
					if (shown == "")
						shown = f.required ? "(missing)" : "-";
					{label: '${Commands.pad(f.key, 15)} $shown', value: shown, hint: '${f.required ? "Required" : "Optional"}. ${f.hint}'};
				}
			];
			choices.push({label: "Review"});
			choices.push({label: changed ? "Save and commit (unsaved changes)" : "Save and commit", value: changed ? "(unsaved changes)" : null});
			var picked = Menu.pick("haxelib.json", choices, at);
			if (picked < 0) {
				if (!changed || Term.yesNo("Leave without saving?", false))
					return;
				continue;
			}
			at = picked;
			attempt(() -> {
				if (picked < fields)
					changed = editField(commands, draft, picked) || changed;
				else if (picked == fields) {
					Sys.println("\n" + Paint.json(preview(draft)));
					var problems = ManifestTools.validate(draft);
					Sys.println("\n" + (problems.length == 0 ? Paint.good("All required fields present") : Paint.problems(problems)));
				} else {
					var result:Dynamic = commands.call("manifest/save", {path: commands.path, manifest: draft});
					Sys.println(result.committed ? Paint.good("Saved and committed.") : "Saved, nothing changed.");
					changed = false;
				}
			});
		}
	}

	static function preview(draft:Dynamic):String {
		var keys:Array<String> = [for (f in ManifestTools.FIELDS) if (Reflect.hasField(draft, f.key)) f.key];
		for (key in Reflect.fields(draft))
			if (keys.indexOf(key) < 0)
				keys.push(key);
		var lines = [for (key in keys) '${haxe.Json.stringify(key)}: ${haxe.Json.stringify(Reflect.field(draft, key), null, "  ")}'];
		return "{\n" + Commands.indent(lines.join(",\n")) + "\n}";
	}

	static function editField(commands:Commands, draft:Dynamic, index:Int):Bool {
		var field = ManifestTools.FIELDS[index];
		var value:Dynamic = Reflect.field(draft, field.key);
		if (!field.required && value != null) {
			var picked = Menu.pick(field.key, [{label: "Change"}, {label: "Remove"}]);
			if (picked < 0)
				return false;
			if (picked == 1) {
				Reflect.deleteField(draft, field.key);
				return true;
			}
		}
		var before = Commands.showField(field.kind, value);
		var typed = switch field.kind {
			case Note: Term.edit(commands.path, before);
			case Deps: Term.text('${field.key} (name:version, comma separated)', before);
			case Docs: Term.text('${field.key} (defines=path, metadata=path)', before);
			default: Term.text(field.key, before);
		}
		if (typed == before)
			return false;
		Reflect.setField(draft, field.key, Commands.parseField(field.kind, typed));
		return true;
	}

	function changelog(commands:Commands):Void {
		var detail:Dynamic = commands.library();
		var manifest:Dynamic = Commands.manifestOf(detail);
		var file:String = detail.effective.changelogPath;
		var text:String = detail.changelog == null ? "" : StringTools.replace(detail.changelog, "\r\n", "\n");
		var changed = false;
		var at = 0;
		while (true) {
			var picked = Menu.pick(file, [
				{label: "Show"},
				{label: "Add a section for the next version", hint: "With the generated release notes. Not saved yet"},
				{label: "Edit", hint: "Opens your editor. Not saved yet"},
				{label: changed ? "Save and commit (unsaved changes)" : "Save and commit", value: changed ? "(unsaved changes)" : null}
			], at);
			if (picked < 0) {
				if (!changed || Term.yesNo("Leave without saving?", false))
					return;
				continue;
			}
			at = picked;
			attempt(() -> switch picked {
				case 0: Sys.println("\n" + (text == "" ? 'No $file yet.' : Paint.notes(StringTools.rtrim(text))));
				case 1:
					if (manifest == null)
						Term.fail("This folder has no haxelib.json. Create it first.");
					var bump = pickBump(manifest.version, "patch");
					if (bump != null) {
						var plan:Dynamic = commands.call("release/plan", {path: commands.path, bump: bump});
						text = commands.call("changelog/section", {path: commands.path, text: text, bump: bump, notes: plan.notes}).text;
						changed = true;
						Sys.println(Paint.good('Added a section for ${plan.version}.') + ' Save to keep it.');
					}
				case 2:
					var before = StringTools.trim(text);
					var edited = Term.edit(commands.path, before, "changelog.md");
					if (edited != before) {
						text = edited + "\n";
						changed = true;
					}
				default:
					if (!changed) {
						Sys.println("Nothing to save.");
						return;
					}
					var result:Dynamic = commands.call("changelog/save", {path: commands.path, text: text});
					Sys.println(result.committed ? Paint.good("Saved and committed.") : "Saved, nothing changed.");
					changed = false;
			});
		}
	}

	function config(commands:Commands):Void {
		var at = 0;
		while (true) {
			var detail:Dynamic = commands.library();
			var mine:Dynamic = detail.config;
			var choices:Array<Choice> = [];
			var actions:Array<Void->Void> = [];
			function offer(choice:Choice, action:Void->Void):Void {
				choices.push(choice);
				actions.push(action);
			}
			function save(key:String, value:Dynamic):Void {
				var change:Dynamic = {};
				Reflect.setField(change, key, value);
				commands.call("config/save", {path: commands.path, config: change});
			}
			function row(label:String, key:String, hint:String):Choice {
				var own:Dynamic = Reflect.field(mine, key);
				var real:Dynamic = Reflect.field(detail.effective, key);
				var value = shown(own) + (own == real ? "" : '  (the repository sets ${shown(real)})');
				return {label: '${Commands.pad(label, 26)} $value', value: value, hint: hint};
			}
			for (option in Options.LIBRARY_TEXTS)
				offer(row(option.label, option.key, option.hint), () -> {
					var before:String = Reflect.field(mine, option.key);
					var typed = Term.text(option.label, before, StringTools.endsWith(option.key, "Command"));
					if (typed != before)
						save(option.key, typed);
				});
			for (option in Options.LIBRARY_SWITCHES)
				offer(row(option.label, option.key, option.hint), () -> save(option.key, !Reflect.field(mine, option.key)));
			offer(row("Own release note rules", "overrideRules", "Off follows the template chosen under Templates"), () -> save("overrideRules", !mine.overrideRules));
			if (mine.overrideRules)
				offer({label: "Edit this library's rules"}, () -> preferences.libraryRules((mine.rules : Array<Rule>), rules -> save("rules", rules)));
			if (detail.unapproved)
				offer({label: "Review git hooks and commands", hint: "They run when hxPush commits or releases, and need your approval first"}, commands.approve);
			var picked = Menu.pick(detail.repoFile == null ? "Config" : 'Config. ${detail.repoFile} in this repository overrides some of these', choices, at);
			if (picked < 0)
				return;
			at = picked;
			attempt(actions[picked]);
		}
	}

	static function shown(value:Dynamic):String
		return value == true ? "on" : value == false ? "off" : value == "" ? "-" : value;
}
