package hxpush.cli;

import hxpush.cli.Preferences.attempt;
import hxpush.cli.Preferences.onOff;
import hxpush.core.Config;
import hxpush.core.Options;
import hxpush.core.SecuritySetup;
import hxpush.secrets.Vault;

class Guide {
	static inline var STEPS = 6;

	final commands:Commands;
	final preferences:Preferences;
	final folder:Null<String>;
	final summary:Array<String> = [];

	public function new(startDir:String, folder:Null<String>) {
		commands = new Commands(startDir);
		preferences = new Preferences(commands);
		this.folder = folder;
	}

	function settings():Dynamic
		return commands.call("state", {}).settings;

	function account(id:String):Dynamic
		return Reflect.field(commands.call("state", {}).accounts, id);

	static function heading(step:Int, title:String):Void
		Sys.println(Paint.title('\n[$step/$STEPS] $title'));

	function note(name:String, value:String):Void
		summary.push('  ${Commands.pad(name, 16)} ${Paint.value(value)}');

	public function run():Void {
		Sys.println(Paint.title('Setting up ${AppInfo.NAME} ${AppInfo.VERSION}'));
		Sys.println("Enter takes the answer in capitals. You can run setup again at any time to change an answer.");
		command();
		security();
		connect(3, "haxelib", "Connect your haxelib account?", "Needed to publish your libraries.", true);
		connect(4, "github", "Connect GitHub?", "Only needed for release pages on GitHub. Commits and pushes use your own git.", false);
		templates();
		start();
		Sys.println(Paint.good("\nAll set\n") + summary.join("\n"));
		Sys.println('\nNext, in a library folder: ${AppInfo.SLUG} release --dry-run checks a release without changing anything.');
		Sys.println('${AppInfo.SLUG} cli opens the menus, ${AppInfo.SLUG} ui the web UI.');
	}

	function command():Void {
		heading(1, 'The ${AppInfo.SLUG} command');
		var had = Setup.installed(folder);
		var question = had ? 'The ${AppInfo.SLUG} command is installed. Install it again?'
			: 'Install the ${AppInfo.SLUG} command, so you can type ${AppInfo.SLUG} instead of haxelib run ${AppInfo.HAXELIB_NAME}?';
		if (folder == null && !Term.yesNo(question, !had)) {
			note("Command", had ? "installed" : "skipped");
			return;
		}
		var done = attempt(() -> Sys.println(Setup.command(folder)));
		note("Command", done || had ? "installed" : "could not be installed");
	}

	function security():Void {
		heading(2, "Security");
		if (SecuritySetup.pending().length > 0)
			Preferences.questions(null, false);
		else {
			var encryption = Vault.available() ? ', encryption of saved logins is ${Paint.value(onOff(Config.load().encryptLogins))}' : "";
			Sys.println('Confirmation is ${Paint.value(onOff(Config.load().requireVerification))}$encryption.');
			if (Term.yesNo("Answer the security questions again?", false))
				Preferences.questions(null, true);
		}
		note("Confirmation", SecuritySetup.canConfirm() ? onOff(Config.load().requireVerification) : "not possible on this computer");
		if (Vault.available())
			note("Encryption", onOff(Config.load().encryptLogins));
	}

	function connect(step:Int, id:String, question:String, why:String, preset:Bool):Void {
		var service = Options.service(id);
		heading(step, service.name);
		var saved:Dynamic = account(id);
		Sys.println(saved == null ? why : 'Already connected${saved.username == "" ? "" : " as " + saved.username}.');
		if (Term.yesNo(saved == null ? question : "Replace it?", saved == null && preset))
			attempt(() -> preferences.connect(service));
		note(service.name, Preferences.accountLine(account(id)));
	}

	function templates():Void {
		heading(5, "Release notes");
		Sys.println("Release notes are made from your commits. A template sorts them into sections such as Added and Fixed.");
		var before:Dynamic = settings();
		var on = Term.yesNo("Sort release notes into sections?", before.useTemplates);
		var change:Dynamic = {useTemplates: on};
		if (on) {
			attempt(() -> preferences.chooseTemplate(before));
			change.stripPrNumbers = Term.yesNo("Leave out pull request numbers such as (#12)?", before.stripPrNumbers);
			change.capitalizeFirst = Term.yesNo("Start every note with a capital letter?", before.capitalizeFirst);
		}
		attempt(() -> commands.call("settings/save", {settings: change}));
		var after:Dynamic = settings();
		note("Release notes", after.useTemplates ? 'template ${after.template}' : "commits as written");
	}

	function start():Void {
		heading(6, "Web UI or command line");
		attempt(() -> preferences.chooseStart(settings()));
		note('Plain ${AppInfo.SLUG}', "opens the " + (settings().startIn == "cli" ? "command line" : "web UI"));
	}
}
