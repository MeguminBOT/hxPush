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
			Sys.println(Paint.warn("\nStopped. Anything already saved is kept."));
			Sys.exit(1);
		} catch (e:Stop) {
			Sys.println(Paint.failure(e.message));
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
				Sys.println(Paint.bad('Unknown command: $cmd'));
				help();
				Sys.exit(1);
		}
	}

	static function ui(startDir:String, openBrowser:Bool):Void {
		var server = new Server(Token.generate(), Token.generate(), new Api(startDir));
		server.serve(port -> {
			var url = 'http://127.0.0.1:$port/#c=${server.launchCode}';
			Sys.println(AppInfo.NAME + " is running at " + Paint.accent(url));
			Sys.println("The link opens one window and stops working after two minutes.");
			Sys.println('It keeps running while its window is focused or an action runs, and stops after ${AppInfo.IDLE_MINUTES} minutes without either. Press Ctrl+C to stop it now.');
			Sys.stdout().flush();
			if (openBrowser)
				try
					Browser.open(url)
				catch (e:Dynamic)
					Sys.println(Paint.warn("No browser could be opened. Open the link yourself, or use " + AppInfo.SLUG + " cli."));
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
		Sys.println('Confirmation is ${Config.load().requireVerification ? Paint.good("on") : Paint.warn("off")}.');
		if (hxpush.secrets.Vault.available())
			Sys.println('Saved logins are ${Config.load().encryptLogins ? Paint.good("encrypted with Windows Hello") : Paint.warn("kept in the keychain without extra encryption")}.');
		var notice = Config.securityNotice();
		if (notice != null)
			Sys.println(Paint.warn(notice));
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
			Sys.println(Paint.bad("hxPush's Windows Hello helper is missing or changed. Reinstall hxPush."));
	}

	static function line(text:String):Void {
		var sub = text.charAt(2) == " ";
		var name = text.substr(0, sub ? 32 : 30);
		Sys.println((sub ? Paint.accent(name) : Paint.title(name)) + text.substr(name.length));
	}

	static function help():Void {
		Sys.println(Paint.title(AppInfo.NAME + " " + AppInfo.VERSION));
		Sys.println("");
		line("  (no command)                open the web UI, or the menus if you chose them in setup");
		line("  cli                         open the menus in this terminal");
		line("  ui                          open the web UI");
		line("          --no-browser          only print the link");
		line("  release [patch|minor|major] check, review the notes and release the library in this folder");
		line("          --dry-run             only check it and list the steps");
		line("          --notes <file>        use these release notes");
		line("          --yes                 do not ask before releasing");
		line("          --approve-commands    trust the folder's git hooks and repository commands");
		line("  list [--refresh]            your libraries, here and on haxelib");
		line("  add [folder]                add a library folder");
		line("  manifest                    show haxelib.json and what is missing");
		line("          set <field> <value>   set a field and commit (lists and dependencies comma separated)");
		line("          unset <field>         remove an optional field and commit");
		line("  changelog                   show the changelog");
		line("          add [bump]            add a section for the next version and commit");
		line("  config                      show this library's release settings");
		line("          set <key> <value>     change one");
		line("  templates                   show the release note templates");
		line("          on | off | use <id>   turn them on or off, or choose one");
		line("  accounts                    show the saved logins");
		line("          connect <service>     haxelib, github, gitlab or gitea");
		line("          test <service>        sign in with the saved login, or try your git remotes with git");
		line("          disconnect <service>  delete a saved login");
		line("  settings                    show the app settings");
		line("          set <key> <value>     change one");
		line("  approve                     review and trust the folder's git hooks and commands");
		line('  setup [folder]              set up the "${AppInfo.SLUG}" command, security, accounts and release notes');
		line("          --no-questions        only install the command");
		line("          --remove              remove it again");
		line("  security                    how this computer confirms that it is you");
		line("          setup                 ask the security questions again");
		line("          reset                 delete saved logins and start the security setup over");
		line("  version | help");
	}
}
