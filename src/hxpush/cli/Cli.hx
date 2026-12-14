package hxpush.cli;

import hxpush.core.Config;
import hxpush.core.Pipeline;
import hxpush.core.Semver.BumpKind;
import hxpush.secrets.Redact;
import hxpush.secrets.UserCheck;
import hxpush.server.Api;
import hxpush.server.Server;

/**
	Command line front end. Same core as the UI. Keep commands thin: parse arguments, call core, print.

	Usage: hxpush [command] once `setup` has been run, or haxelib run hxPush [command].
	With no command the UI starts.
**/
class Cli {
	public static function dispatch(args:Array<String>, startDir:String):Void {
		var cmd = args.length > 0 ? args[0] : "ui";
		var rest = args.slice(1);
		switch cmd {
			case "ui": ui(startDir, rest.indexOf("--no-browser") < 0);
			case "list": todo("list: libraries linked to your haxelib account (needs HaxelibClient)");
			case "new": todo("new <name>: create haxelib.json, src folder, first commit");
			case "manifest": todo("manifest: show or edit haxelib.json in the current folder");
			case "changelog": todo("changelog: add a section for the next version");
			case "release":
				askInTerminal(false);
				release(startDir, rest);
			case "setup":
				try
					Setup.run(rest, startDir)
				catch (message:String)
					fail(message);
			case "security":
				if (rest[0] == "setup")
					askInTerminal(true);
				if (rest[0] == "reset") {
					Sys.print("This deletes your saved logins from the keychain and asks the security questions again. Type yes to continue: ");
					Sys.stdout().flush();
					var line = try StringTools.trim(Sys.stdin().readLine()) catch (e:Dynamic) "";
					if (line != "yes")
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
				Browser.open(url);
		}, () -> {
			Sys.println('Stopped after ${AppInfo.IDLE_MINUTES} minutes without use. Run ${AppInfo.SLUG} to start it again.');
			Sys.stdout().flush();
		});
	}

	/** Asks the security questions that are still open, or all of them. Stops quietly when there is no one to answer. **/
	static function askInTerminal(all:Bool):Void {
		var questions = all ? hxpush.core.SecuritySetup.questions() : hxpush.core.SecuritySetup.pending();
		for (q in questions) {
			if (q.where != "start" && !all)
				continue;
			Sys.println("");
			Sys.println(q.title);
			Sys.println(q.text);
			if (q.note != "")
				Sys.println(q.note);
			Sys.print(q.no == null ? "Press Enter. " : '[y] ${q.yes}  [n] ${q.no}: ');
			Sys.stdout().flush();
			var line = try StringTools.trim(Sys.stdin().readLine()).toLowerCase() catch (e:Dynamic) null;
			if (line == null) {
				Sys.println("");
				return;
			}
			try
				hxpush.core.SecuritySetup.answer(q.id, q.no == null || line != "n" && line != "no")
			catch (message:String)
				Sys.println(message);
		}
		Sys.println("");
	}

	static function security():Void {
		var status = UserCheck.status();
		Sys.println('Running on ${status.os}. ${status.detail}');
		Sys.println('Confirmation is ${Config.load().requireVerification ? "on" : "off"}.');
		if (hxpush.secrets.Vault.available())
			Sys.println('Saved logins are ${Config.load().encryptLogins ? "encrypted with Windows Hello" : "kept in the keychain without extra encryption"}.');
		if (Config.wasTampered())
			Sys.println("Security settings were changed outside hxPush, so they were put back to safe values: confirmation and encryption are on, and approvals and release commands were cleared.");
		if (hxpush.secrets.Signer.status() == Supported)
			Sys.println('Security settings are signed and changing them asks ${UserCheck.method()}. Only approve such a prompt right after you did something in hxPush.');
		else if (hxpush.secrets.Signer.status() == Broken)
			Sys.println("hxPush's Windows Hello helper is missing or changed. Reinstall hxPush.");
	}

	static function release(dir:String, args:Array<String>):Void {
		var bump = Patch;
		var dryRun = false;
		var approve = false;
		for (arg in args)
			switch arg {
				case "patch": bump = Patch;
				case "minor": bump = Minor;
				case "major": bump = Major;
				case "--dry-run": dryRun = true;
				case "--approve-commands": approve = true;
				default: fail('Unknown release argument: $arg');
			}
		try {
			var library = Config.resolveLibrary(dir);
			var cfg = library.config;
			if (library.repoFile)
				Sys.println('Using ${Config.repoFileName()} from the repository');
			for (command in [cfg.beforeCommand, cfg.afterCommand])
				if (command != "")
					Sys.println('Would run: ${Redact.scrub(command)}');
			for (hook in library.hooks)
				Sys.println('Git hook in this folder: $hook');
			if (approve && library.unapprovedCommands) {
				if (Config.load().requireVerification && hxpush.secrets.Signer.status() != Supported)
					UserCheck.require('${AppInfo.NAME}: approve commands from a repository');
				Config.approveCommands(cfg.path, library.commandsHash);
				library.unapprovedCommands = false;
				Sys.println("Approved.");
			}
			var plan = Pipeline.prepare(Config.load(), library, bump);
			printPlan(plan, dryRun);
			if (dryRun)
				return;
			Sys.print(plan.resume ? '\nFinish the release of ${plan.version} now? Type yes to continue: ' : '\nRelease ${plan.version} now? Type yes to continue: ');
			Sys.stdout().flush();
			var line = try StringTools.trim(Sys.stdin().readLine()) catch (e:Dynamic) "";
			if (line != "yes")
				fail("Nothing was changed.");
			var saved = Pipeline.has(plan.steps, HaxelibSubmit) ? Api.haxelibLogin() : null;
			if ((saved == null || !saved.asked) && Config.load().requireVerification)
				UserCheck.require('${AppInfo.NAME}: release ${plan.version}');
			hxpush.core.Release.run(plan, library, null, saved == null ? null : saved.login, line -> {
				Sys.println(line);
				Sys.stdout().flush();
			});
		} catch (message:String) {
			fail(Redact.scrub(message));
		}
	}

	static function printPlan(plan:ReleasePlan, dryRun:Bool):Void {
		if (plan.version != "") {
			Sys.println('Next version: ${plan.version} (tag ${plan.tag}, previous ${plan.previousTag == null ? "none" : plan.previousTag})');
			if (plan.notesPlain != "")
				Sys.println("\n" + Redact.scrub(plan.notesPlain));
			Sys.println("\nSteps:");
			for (i => step in plan.steps)
				Sys.println('  ${i + 1}. ${Pipeline.label(step, plan.tag)}');
		}
		for (warning in plan.warnings)
			Sys.println('Warning: $warning');
		for (problem in plan.problems)
			Sys.println('Problem: $problem');
		if (plan.problems.length > 0)
			Sys.println(dryRun ? "\nDry run failed. Nothing was changed." : "\nNot released. Nothing was changed.");
		else if (dryRun)
			Sys.println("\nDry run passed. Nothing was changed.");
		if (plan.problems.length > 0)
			Sys.exit(1);
	}

	static function fail(message:String):Void {
		Sys.println(message);
		Sys.exit(1);
	}

	static function help():Void {
		Sys.println(AppInfo.NAME + " " + AppInfo.VERSION);
		Sys.println("");
		Sys.println("  (no command)            open the UI");
		Sys.println("  list                    libraries linked to your haxelib account");
		Sys.println("  new <name>              create a new library");
		Sys.println("  manifest                show or edit haxelib.json");
		Sys.println("  changelog               add a changelog section");
		Sys.println("  release [bump]          release the next version: patch (default), minor or major");
		Sys.println("          --dry-run         only check it and list the steps");
		Sys.println("          --approve-commands  trust the folder's git hooks and repository commands");
		Sys.println('  setup [folder]          install the "${AppInfo.SLUG}" command on your PATH');
		Sys.println("          --remove          remove it again");
		Sys.println("  security                how this computer confirms that it is you");
		Sys.println("  version | help");
	}

	static function todo(what:String):Void {
		Sys.println("Not implemented yet: " + what);
		Sys.exit(2);
	}
}
