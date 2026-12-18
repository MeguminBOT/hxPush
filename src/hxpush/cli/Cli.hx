package hxpush.cli;

import hxpush.cli.Stop.Closed;
import hxpush.cli.Term.fail;
import hxpush.core.Config;
import hxpush.secrets.UserCheck;
import hxpush.server.Api;
import hxpush.server.Server;

/**
	Command line front end. Same core as the UI. Keep commands thin: parse arguments, call core, print.

	Usage: hxpush [command] once `setup` has been run, or haxelib run hxPush [command].
	With no command the UI starts, or the menus when `startIn` is "cli".
**/
class Cli {
	public static function dispatch(args:Array<String>, startDir:String):Void {
		try
			route(args, startDir)
		catch (e:Closed) {
			Sys.println("\nStopped. Anything already saved is kept.");
			Sys.exit(1);
		} catch (e:Stop) {
			Sys.println(e.message);
			Sys.exit(1);
		}
	}

	static function route(args:Array<String>, startDir:String):Void {
		var cmd = args.length > 0 ? args[0] : Config.load().startIn == "cli" ? "cli" : "ui";
		var rest = args.slice(1);
		switch cmd {
			case "ui": ui(startDir, rest.indexOf("--no-browser") < 0);
			case "cli": new Interactive(startDir).run(() -> ui(startDir, true));
			case "accounts": new Commands(startDir).accounts(rest);
			case "settings": new Commands(startDir).settings(rest);
			case "release":
				askInTerminal(false);
				new Commands(startDir).release(rest);
			case "list": new Commands(startDir).list(rest.indexOf("--refresh") >= 0);
			case "add": new Commands(startDir).add(rest[0]);
			case "manifest": new Commands(startDir).manifest(rest);
			case "changelog": new Commands(startDir).changelog(rest);
			case "config": new Commands(startDir).config(rest);
			case "templates": new Commands(startDir).templates(rest);
			case "approve": new Commands(startDir).approve();
			case "setup":
				try
					Setup.run(rest, startDir)
				catch (message:String)
					fail(message);
			case "security":
				if (rest[0] == "setup")
					askInTerminal(true);
				if (rest[0] == "reset") {
					if (Term.ask("This deletes your saved logins from the keychain and asks the security questions again. Type yes to continue: ") != "yes")
						fail("Nothing was changed.");
					try
						hxpush.core.SecuritySetup.startOver()
					catch (message:String)
						fail(message);
					askInTerminal(false);
				}
				security();
			case "version": Sys.println(AppInfo.NAME + " " + AppInfo.VERSION);
			case "help", "-h", "--help": help();
			default:
				Sys.println('Unknown command: $cmd');
				help();
				Sys.exit(1);
		}
	}

	static function ui(startDir:String, openBrowser:Bool):Void {
		var server = new Server(Token.generate(), Token.generate(), new Api(startDir));
		server.serve(port -> {
			var url = 'http://127.0.0.1:$port/#c=${server.launchCode}';
			Sys.println(AppInfo.NAME + " is running at " + url);
			Sys.println("The link opens one window and stops working after two minutes.");
			Sys.println('It keeps running while its window is focused or an action runs, and stops after ${AppInfo.IDLE_MINUTES} minutes without either. Press Ctrl+C to stop it now.');
			Sys.stdout().flush();
			if (openBrowser)
				try
					Browser.open(url)
				catch (e:Dynamic)
					Sys.println("No browser could be opened. Open the link yourself, or use " + AppInfo.SLUG + " cli.");
		}, () -> {
			Sys.println('Stopped after ${AppInfo.IDLE_MINUTES} minutes without use. Run ${AppInfo.SLUG} to start it again.');
			Sys.stdout().flush();
		});
	}

	/** Asks the security questions that are still open, or all of them. Stops quietly when there is no one to answer. **/
	static function askInTerminal(all:Bool):Void {
		try
			Preferences.questions(all ? null : "start", all)
		catch (e:Closed) {}
	}

	static function security():Void {
		var status = UserCheck.status();
		Sys.println('Running on ${status.os}. ${status.detail}');
		Sys.println('Confirmation is ${Config.load().requireVerification ? "on" : "off"}.');
		if (hxpush.secrets.Vault.available())
			Sys.println('Saved logins are ${Config.load().encryptLogins ? "encrypted with Windows Hello" : "kept in the keychain without extra encryption"}.');
		var notice = Config.securityNotice();
		if (notice != null)
			Sys.println(notice);
		if (hxpush.secrets.Signer.status() == Supported) {
			var hello = Sys.systemName() == "Windows" && hxpush.secrets.Signer.usesWindowsHello();
			var keychain = switch Sys.systemName() {
				case "Windows": "Credential Manager";
				case "Mac": "your keychain";
				default: "your keyring";
			}
			if (hello || hxpush.secrets.Signer.hasKey())
				Sys.println('Security settings are signed${hello ? " with Windows Hello" : ' with a key kept in $keychain'}, so other programs cannot change them by editing the settings file.');
			else
				Sys.println('The first change to a security setting stores a key in $keychain that signs them from then on, so other programs cannot change them by editing the settings file.');
			if (status.available)
				Sys.println('Changing them asks ${UserCheck.method()}. Only approve such a prompt right after you did something in hxPush.');
		} else if (hxpush.secrets.Signer.status() == Broken)
			Sys.println("hxPush's Windows Hello helper is missing or changed. Reinstall hxPush.");
	}

	static function help():Void {
		Sys.println(AppInfo.NAME + " " + AppInfo.VERSION);
		Sys.println("");
		Sys.println("  (no command)                open the web UI, or the menus if you chose them in setup");
		Sys.println("  cli                         open the menus in this terminal");
		Sys.println("  ui                          open the web UI");
		Sys.println("          --no-browser          only print the link");
		Sys.println("  release [patch|minor|major] check, review the notes and release the library in this folder");
		Sys.println("          --dry-run             only check it and list the steps");
		Sys.println("          --notes <file>        use these release notes");
		Sys.println("          --yes                 do not ask before releasing");
		Sys.println("          --approve-commands    trust the folder's git hooks and repository commands");
		Sys.println("  list [--refresh]            your libraries, here and on haxelib");
		Sys.println("  add [folder]                add a library folder");
		Sys.println("  manifest                    show haxelib.json and what is missing");
		Sys.println("          set <field> <value>   set a field and commit (lists and dependencies comma separated)");
		Sys.println("          unset <field>         remove an optional field and commit");
		Sys.println("  changelog                   show the changelog");
		Sys.println("          add [bump]            add a section for the next version and commit");
		Sys.println("  config                      show this library's release settings");
		Sys.println("          set <key> <value>     change one");
		Sys.println("  templates                   show the release note templates");
		Sys.println("          on | off | use <id>   turn them on or off, or choose one");
		Sys.println("  accounts                    show the saved logins");
		Sys.println("          connect <service>     haxelib, github, gitlab or gitea");
		Sys.println("          test <service>        sign in with the saved login, or try your git remotes with git");
		Sys.println("          disconnect <service>  delete a saved login");
		Sys.println("  settings                    show the app settings");
		Sys.println("          set <key> <value>     change one");
		Sys.println("  approve                     review and trust the folder's git hooks and commands");
		Sys.println('  setup [folder]              set up the "${AppInfo.SLUG}" command, security, accounts and release notes');
		Sys.println("          --no-questions        only install the command");
		Sys.println("          --remove              remove it again");
		Sys.println("  security                    how this computer confirms that it is you");
		Sys.println("          setup                 ask the security questions again");
		Sys.println("          reset                 delete saved logins and start the security setup over");
		Sys.println("  version | help");
	}
}
