import Dom.*;
import hxpush.AppInfo;
import hxpush.core.Options;
import js.html.Element;
import js.html.Node;

/** Privacy, stored logins and appearance. **/
class Settings {
	static var security:Dynamic;
	static var tested = "";

	/** Asks the server how this computer confirms the user. Runs when the page is opened. **/
	public static function load():Void {
		tested = "";
		Main.api("security/status", {}, result -> {
			security = result;
			Main.render();
		});
	}

	static function encryption(settings:Dynamic):Element {
		if (Main.state.encryption != true)
			return null;
		if (settings.encryptLogins == true)
			return text("div", "hint", "Saved logins are encrypted with Windows Hello. This stays on; Start over deletes the saved logins and asks again.");
		return card(Options.SECURITY[1].label, Options.SECURITY[1].hint, false, _ -> {
			settings.encryptLogins = true;
			Main.api("settings/save", {settings: settings}, _ -> Main.reload(), () -> settings.encryptLogins = false);
		});
	}

	public static function view():Element {
		var settings:Dynamic = Main.state.settings;
		var toggles:Array<Node> = [];
		for (t in Options.PRIVACY) {
			var on:Bool = Reflect.field(settings, t.key);
			toggles.push(card(t.label, t.hint, on, v -> {
				Reflect.setField(settings, t.key, v);
				Main.saveSettings();
			}));
		}

		var accounts:Dynamic = Main.state.accounts;
		var logins:Array<Node> = [];
		for (service in Reflect.fields(accounts)) {
			var account:Dynamic = Reflect.field(accounts, service);
			logins.push(el("div", "card", [
				text("span", "", account.username == "" ? service : '$service: ${account.username}', "flex:1"),
				tip(button("btn sm", "Remove", () -> Main.api("account/disconnect", {service: service}, _ -> Main.reload())),
					"Delete this login from the OS keychain")
			], "padding:8px 12px"));
		}
		if (logins.length == 0)
			logins.push(text("div", "hint", "No stored logins"));

		var themes:Array<Node> = [];
		for (theme in Options.THEMES)
			themes.push(button("btn " + (settings.theme == theme.key ? "sel" : ""), theme.label, () -> {
				settings.theme = theme.key;
				Main.saveSettings();
			}));
		var starts:Array<Node> = [];
		for (start in Options.START)
			starts.push(tip(button("btn " + (settings.startIn == start.key ? "sel" : ""), start.label, () -> {
				settings.startIn = start.key;
				Main.saveSettings();
			}), start.hint));

		return el("div", "cols", [
			el("div", "col", [
				text("h1", "", "Settings"),
				text("div", "lab", "Privacy"),
				text("div", "hint", "This tool collects no data. The only optional logging is a local error log, and sending one is always up to you.",
					"font-size:13px"),
				el("div", "col", toggles, "gap:4px"),
				text("div", "hint", "Passwords and tokens are never written to logs or output. hxPush only says whether a login is valid.")
			], "flex:1 1 320px;gap:12px"),
			el("div", "col", [
				text("div", "lab", "Security"),
				verification(settings),
				encryption(settings),
				tip(button("btn", "Start over", () -> Dom.dialog("Start over?",
					"This deletes your saved logins from the keychain and asks the security questions again.", "Start over",
					() -> Main.api("security/reset", {}, _ -> Main.reload())), "align-self:flex-start"), "Delete saved logins and choose the security settings again"),
				text("div", "lab", "Stored logins", "margin-top:8px"),
				el("div", "col", logins),
				text("div", "hint", "Logins are stored in your OS keychain and nowhere else."),
				text("div", "lab", "Appearance", "margin-top:8px"),
				el("div", "row", themes),
				text("div", "hint", "System follows your operating system setting."),
				text("div", "lab", 'What ${AppInfo.SLUG} opens', "margin-top:8px"),
				el("div", "row", starts),
				text("div", "hint", '${AppInfo.SLUG} cli and ${AppInfo.SLUG} ui always open the one you name.'),
				card(Options.TERMINAL[0].label, Options.TERMINAL[0].hint, settings.colors == true, v -> {
					settings.colors = v;
					Main.saveSettings();
				}),
				text("div", "lab", "Settings folder", "margin-top:8px"),
				text("div", "hint mono", Main.state.configDir)
			], "flex:1 1 320px;gap:8px")
		]);
	}

	static function verification(settings:Dynamic):Element {
		var on:Bool = settings.requireVerification;
		var toggle = card(Options.SECURITY[0].label, Options.SECURITY[0].hint, on, v -> {
				settings.requireVerification = v;
				Main.api("settings/save", {settings: settings}, _ -> Main.render(), () -> settings.requireVerification = on);
			});
		var test = button("btn", "Try it", () -> {
			tested = "";
			Main.api("security/test", {}, _ -> {
				tested = "Done.";
				Main.render();
			});
		});
		return el("div", "col", [
			toggle,
			text("div", "hint", security == null ? "Checking this computer" : 'Running on ${security.os}. ${security.detail}'),
			security != null && security.available ? el("div", "row", [test, text("span", "ok", tested)]) : null
		]);
	}
}
