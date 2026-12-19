package hxpush.cli;

import hxpush.cli.Menu.Choice;
import hxpush.cli.Stop.Closed;
import hxpush.core.Options;
import hxpush.core.ReleaseNotes;
import hxpush.core.ReleaseNotes.Rule;
import hxpush.core.SecuritySetup;

class Preferences {
	final commands:Commands;

	public function new(commands:Commands)
		this.commands = commands;

	function state():Dynamic
		return commands.call("state", {});

	public static function attempt(run:Void->Void):Bool {
		try {
			run();
			return true;
		} catch (e:Closed) {
			throw e;
		} catch (e:Stop) {
			Sys.println(Paint.failure(e.message));
		} catch (e:haxe.Exception) {
			Sys.println(Paint.failure(Commands.terms(hxpush.secrets.Redact.scrub(e.message))));
		}
		return false;
	}

	public static function questions(where:Null<String>, all:Bool):Void {
		for (q in (all ? SecuritySetup.questions() : SecuritySetup.pending())) {
			if (where != null && q.where != where)
				continue;
			if (q.id == "encrypt" && all && SecuritySetup.encryptionLocked()) {
				Sys.println("\nSaved logins are encrypted with Windows Hello. That stays on until you run hxpush security reset.");
				continue;
			}
			Sys.println(Paint.strong('\n${q.title}'));
			Term.say(q.text);
			if (q.note != "")
				Term.say(q.note);
			do {
				var yes = true;
				if (q.no != null)
					yes = Term.decide('[y] ${q.yes}  [n] ${q.no} (Enter for y): ', true);
				else if (Term.ask("Press Enter. ") == null)
					throw new Closed();
				if (attempt(() -> SecuritySetup.answer(q.id, yes)))
					break;
			} while (Term.yesNo("Try again?", true));
		}
	}

	function save(key:String, value:Dynamic):Void {
		var change:Dynamic = {};
		Reflect.setField(change, key, value);
		commands.call("settings/save", {settings: change});
	}

	static function row(label:String, value:String, hint = ""):Choice
		return {label: Commands.pad(label, 34) + " " + value, value: value, hint: hint};

	public static function onOff(on:Bool):String
		return on ? "on" : "off";

	public static function accountLine(account:Dynamic):String
		return account == null ? "not connected" : account.username == "" ? "saved" : 'saved, ${account.username}';

	public function printGit():Void {
		var git:Dynamic = state().git;
		function shown(v:String):String
			return Paint.value(v == "" ? "(not set)" : v);
		Sys.println(Paint.title("\nLocal git"));
		Sys.println('  user.name         ${shown(git.name)}');
		Sys.println('  user.email        ${shown(git.email)}');
		Sys.println('  credential.helper ${shown(git.helper)}');
	}

	public function accounts():Void {
		questions("accounts", false);
		var at = 0;
		while (true) {
			var saved:Dynamic = state().accounts;
			var open:Array<String> = commands.call("account/protection", {}).unprotected;
			var choices:Array<Choice> = [
				for (s in Options.SERVICES)
					row(s.name, s.id == "git" ? s.sub : accountLine(Reflect.field(saved, s.id)), s.hint)
			];
			if (open.length > 0)
				choices.push({label: 'Encrypt now: ${open.join(", ")}', hint: "These saved logins are not encrypted yet"});
			var picked = Menu.pick("Accounts", choices, at);
			if (picked < 0)
				return;
			at = picked;
			if (picked == Options.SERVICES.length)
				attempt(() -> commands.call("account/protect", {}));
			else if (Options.SERVICES[picked].id == "git") {
				printGit();
				if (Term.yesNo("\nTry to reach the remote of each library?", true))
					attempt(() -> test(Options.SERVICES[picked]));
			} else
				account(Options.SERVICES[picked]);
		}
	}

	function account(service:Service):Void {
		while (true) {
			var saved:Dynamic = Reflect.field(state().accounts, service.id);
			if (saved == null) {
				Sys.println(Paint.title('\n${service.name}'));
				Term.say(service.hint);
				if (Term.yesNo("Connect it now?", true))
					attempt(() -> connect(service));
				return;
			}
			switch Menu.pick('${service.name}: ${accountLine(saved)}', [
				{label: "Test connection", hint: "Sign in with the saved login"},
				{label: "Replace", hint: "Enter a new login. The old one is kept until the new one is accepted"},
				{label: "Show the stored secret", hint: "Shown until you press a key"},
				{label: "Disconnect", hint: "Delete this login from the OS keychain"}
			]) {
				case 0: attempt(() -> test(service));
				case 1: attempt(() -> connect(service));
				case 2: attempt(() -> {
						var secret:Null<String> = commands.call("account/secret", {service: service.id}).secret;
						Term.reveal(service.name, secret == null ? "(missing from the keychain)" : secret);
					});
				case 3:
					if (Term.yesNo('Delete the saved ${service.name} login?', false))
						attempt(() -> disconnect(service));
				default: return;
			}
		}
	}

	public function connect(service:Service):Bool {
		questions("accounts", false);
		var saved:Dynamic = Reflect.field(state().accounts, service.id);
		var username:String = saved == null ? "" : saved.username;
		var url:String = saved == null ? service.url : saved.url;
		if (service.id == "github")
			Sys.println('\nCreate a token here:\n${Paint.accent(Options.GITHUB_TOKEN_PAGE)}\nGive it access to your library repositories and set Contents to Read and write.\n');
		while (true) {
			if (service.id == "haxelib") {
				username = Term.text("haxelib username", username);
				if (username == "")
					return false;
				url = Term.yesNo("Do you use your own haxelib server instead of lib.haxe.org?", url != "") ? Term.text("Server address", url) : "";
			} else if (service.url != "")
				url = Term.text("Server address", url);
			var secret = Term.secret(service.secret);
			if (secret == "")
				return false;
			var checked = service.id == "haxelib" || service.id == "github";
			Sys.println((checked ? "Checking the login." : "Saving.") + " Your system may ask you to confirm.");
			if (attempt(() -> commands.call("account/connect", {service: service.id, username: username, url: url, secret: secret}))) {
				Sys.println(Paint.good(checked ? "The login works and is saved." : "Saved."));
				if (service.id == "haxelib" && Term.yesNo("Look up your libraries and find their folders on this computer?", true))
					attempt(lookUp);
				return true;
			}
			if (!Term.yesNo("Try again?", true))
				return false;
		}
	}

	public function lookUp():Void {
		Sys.println("Asking haxelib.");
		commands.call("haxelib/libraries", {});
		commands.list(false);
	}

	public function test(service:Service):Bool {
		var result:Dynamic = commands.call("account/test", {service: service.id});
		Sys.println(result.ok ? Paint.good(result.message) : Paint.bad(result.message));
		return result.ok;
	}

	public function disconnect(service:Service):Void {
		commands.call("account/disconnect", {service: service.id});
		Sys.println(Paint.good('${service.name} login deleted.'));
	}

	static function templateLabel(id:String):String {
		for (preset in ReleaseNotes.PRESETS)
			if (preset.id == id)
				return preset.label;
		return "Custom";
	}

	static function chosenRules(settings:Dynamic):Array<Rule> {
		for (preset in ReleaseNotes.PRESETS)
			if (preset.id == settings.template)
				return preset.rules;
		return settings.rules;
	}

	static function copyOf(rules:Array<Rule>):Array<Rule>
		return [for (r in rules) {pattern: r.pattern, replace: r.replace, group: r.group, active: r.active}];

	public function chooseTemplate(settings:Dynamic):Void {
		var choices:Array<Choice> = [for (p in ReleaseNotes.PRESETS) {label: p.label}];
		var ids:Array<String> = [for (p in ReleaseNotes.PRESETS) p.id];
		choices.push({label: "Custom", hint: "Your own rules, kept in hxPush's settings"});
		ids.push(ReleaseNotes.CUSTOM);
		var picked = Menu.pick("Which template?", choices, ids.indexOf(settings.template), 'Keep ${templateLabel(settings.template)}');
		if (picked >= 0)
			save("template", ids[picked]);
	}

	public function templates():Void {
		var at = 0;
		while (true) {
			var settings:Dynamic = state().settings;
			var on:Bool = settings.useTemplates;
			var custom:Bool = settings.template == ReleaseNotes.CUSTOM;
			var choices:Array<Choice> = [];
			var actions:Array<Void->Void> = [];
			function offer(choice:Choice, action:Void->Void):Void {
				choices.push(choice);
				actions.push(action);
			}
			offer(row("Use a template", onOff(on), "Sorts commit subjects into sections such as Added and Fixed. Off lists them as written"),
				() -> save("useTemplates", !on));
			if (on) {
				offer(row("Template", templateLabel(settings.template)), () -> chooseTemplate(settings));
				if (custom)
					offer({label: "Edit the rules"}, () -> editRules(copyOf(settings.rules), rules -> save("rules", rules)));
				else {
					offer({label: "Show the rules"}, () -> printRules(chosenRules(settings)));
					offer({label: "Edit as custom template", hint: "Built-in templates cannot be changed. This starts your custom template from a copy"}, () -> {
						var rules = copyOf(chosenRules(settings));
						var same = haxe.Json.stringify(settings.rules) == haxe.Json.stringify(rules);
						if (same || Term.yesNo("This replaces your custom template. Go on?", false))
							commands.call("settings/save", {settings: {rules: rules, template: ReleaseNotes.CUSTOM}});
					});
				}
				for (option in Options.CLEANUP) {
					var value:Bool = Reflect.field(settings, option.key);
					offer(row(option.label, onOff(value), option.hint), () -> save(option.key, !value));
				}
			}
			offer({label: "Preview as plain text", hint: "Sample commits, as on haxelib"}, () -> preview(settings, false));
			offer({label: "Preview as Markdown", hint: "Sample commits, as on GitHub and in the changelog"}, () -> preview(settings, true));
			var picked = Menu.pick("Release note templates", choices, at);
			if (picked < 0)
				return;
			at = picked;
			attempt(actions[picked]);
		}
	}

	function preview(settings:Dynamic, markdown:Bool):Void {
		var result:Dynamic = commands.call("notes/preview", {
			commits: Options.SAMPLES,
			rules: settings.useTemplates == true ? chosenRules(settings) : null,
			stripPrNumbers: settings.stripPrNumbers,
			capitalizeFirst: settings.capitalizeFirst,
			markdown: markdown
		});
		Sys.println(Paint.title("\nSample commits\n") + Commands.indent(Options.SAMPLES.join("\n")));
		Sys.println(Paint.title("\nResult\n") + Paint.notes(Commands.indent(result.text == "" ? "(nothing to show)" : result.text)));
	}

	static function printRules(rules:Array<Rule>):Void {
		Sys.println("");
		for (i => rule in rules)
			Sys.println('  ${Paint.accent(Std.string(i + 1) + ".")} ${Paint.strong(groupOf(rule))}${Paint.dim(rule.active ? "" : " (off)")}\n     ${Paint.setting(rule.pattern)}\n     -> ${Paint.setting(rule.replace)}');
	}

	static function groupOf(rule:Rule):String
		return rule.group == "" ? "Other" : rule.group;

	public function editRules(rules:Array<Rule>, store:Array<Rule>->Void):Void {
		var at = 0;
		while (true) {
			var errors:Array<Null<String>> = commands.call("notes/preview", {commits: [], rules: rules}).errors;
			var choices:Array<Choice> = [
				for (i => rule in rules)
					{
						label: '${errors[i] == null ? "" : "INVALID "}${rule.active ? "" : "(off) "}${Commands.pad(groupOf(rule), 18)} ${rule.pattern}',
						value: rule.pattern,
						hint: errors[i] == null ? 'The first active rule that matches decides. Group "drop" leaves the commit out' : "Invalid regular expression"
					}
			];
			choices.push({label: "Add a rule"});
			var picked = Menu.pick("Release note rules", choices, at);
			if (picked < 0)
				return;
			at = picked;
			attempt(() -> if (picked < rules.length ? editRule(rules, picked) : addRule(rules)) store(rules));
		}
	}

	static function addRule(rules:Array<Rule>):Bool {
		var pattern = Term.text("Match (regular expression)", "");
		if (pattern == "")
			return false;
		var replace = Term.text("Replace, $1 and $2 are the captured groups", "$1", true);
		rules.push({pattern: pattern, replace: replace, group: Term.text("Group", "Other"), active: true});
		return true;
	}

	static function editRule(rules:Array<Rule>, index:Int):Bool {
		var rule = rules[index];
		switch Menu.pick('Rule ${index + 1}', [
			{label: 'Match    ${rule.pattern}', value: rule.pattern, hint: "Commit subjects this rule applies to"},
			{label: 'Replace  ${rule.replace}', value: rule.replace, hint: "Text for the release note. $1, $2 are the captured groups"},
			{label: 'Group    ${rule.group}', value: rule.group, hint: 'Heading the note goes under. "drop" leaves the commit out'},
			{label: 'Active   ${onOff(rule.active)}', value: onOff(rule.active), hint: "Rules that are off are skipped"},
			{label: "Delete this rule"}
		]) {
			case 0: rule.pattern = Term.text("Match (regular expression)", rule.pattern);
			case 1: rule.replace = Term.text("Replace", rule.replace, true);
			case 2: rule.group = Term.text("Group", rule.group, true);
			case 3: rule.active = !rule.active;
			case 4: rules.splice(index, 1);
			default: return false;
		}
		return true;
	}

	public function libraryRules(rules:Array<Rule>, store:Array<Rule>->Void):Void {
		var picked = Menu.pick("Rules for this library", [
			{label: "Edit the rules"},
			{label: "Copy the chosen template", hint: "Replace this library's rules with the template chosen under Templates"}
		]);
		if (picked == 0)
			editRules(copyOf(rules), store);
		else if (picked == 1 && (rules.length == 0 || Term.yesNo("This replaces the library's rules. Go on?", false)))
			store(copyOf(chosenRules(state().settings)));
	}

	public function chooseStart(settings:Dynamic):Void {
		var keys = Options.keys(Options.START);
		var picked = Menu.pick('What should plain ${AppInfo.SLUG} open?', [for (o in Options.START) {label: o.label, hint: o.hint}],
			keys.indexOf(settings.startIn), 'Keep ${Options.label(Options.START, settings.startIn)}');
		if (picked >= 0)
			save("startIn", keys[picked]);
	}

	function chooseTheme(settings:Dynamic):Void {
		var keys = Options.keys(Options.THEMES);
		var picked = Menu.pick("Web UI theme", [for (o in Options.THEMES) {label: o.label, hint: o.hint}], keys.indexOf(settings.theme));
		if (picked >= 0)
			save("theme", keys[picked]);
	}

	function tryConfirmation():Void {
		var status:Dynamic = commands.call("security/status", {});
		Sys.println('Running on ${status.os}. ${status.detail}');
		if (status.available) {
			commands.call("security/test", {});
			Sys.println(Paint.good("Done."));
		}
	}

	function startOver():Void {
		if (!Term.yesNo("This deletes your saved logins from the keychain and asks the security questions again. Go on?", false))
			return;
		commands.call("security/reset", {});
		questions("start", false);
	}

	public function settings():Void {
		var at = 0;
		while (true) {
			var current:Dynamic = state();
			var settings:Dynamic = current.settings;
			var choices:Array<Choice> = [];
			var actions:Array<Void->Void> = [];
			function offer(choice:Choice, action:Void->Void):Void {
				choices.push(choice);
				actions.push(action);
			}
			for (option in Options.SECURITY.concat(Options.PRIVACY)) {
				if (option.key == "encryptLogins" && current.encryption != true)
					continue;
				var value:Bool = Reflect.field(settings, option.key);
				offer(row(option.label, onOff(value), option.hint), () -> save(option.key, !value));
			}
			offer({label: "Try the confirmation", hint: "Shows how this computer confirms that it is you, and asks once"}, tryConfirmation);
			offer(row('Plain ${AppInfo.SLUG} opens', Options.label(Options.START, settings.startIn)), () -> chooseStart(settings));
			for (option in Options.TERMINAL) {
				var value:Bool = Reflect.field(settings, option.key);
				offer(row(option.label, onOff(value), option.hint), () -> save(option.key, !value));
			}
			offer(row("Web UI theme", Options.label(Options.THEMES, settings.theme)), () -> chooseTheme(settings));
			offer({label: "Start over", hint: "Delete saved logins and choose the security settings again"}, startOver);
			var picked = Menu.pick('Settings, kept in ${current.configDir}', choices, at);
			if (picked < 0)
				return;
			at = picked;
			attempt(actions[picked]);
		}
	}
}
