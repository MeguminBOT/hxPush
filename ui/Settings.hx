import Dom.*;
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
		return card("Encrypt logins with Windows Hello", "Once on, encryption stays on. Start over is the only way back.", false, _ -> {
			settings.encryptLogins = true;
			Main.api("settings/save", {settings: settings}, _ -> Main.reload(), () -> settings.encryptLogins = false);
		});
	}

	public static function view():Element {
		var settings:Dynamic = Main.state.settings;
		var toggles:Array<Node> = [];
		for (t in [
			["saveErrorLogs", "Save error logs locally", "Optional. Logs stay on your computer. Logging is not implemented yet"],
			["checkForUpdates", "Check for tool updates", "Nothing about you is sent. The check is not implemented yet"],
			["offlineMode", "Offline mode", "hxPush only goes online when you run an action that needs it. This switch has no effect yet"]
		]) {
			var on:Bool = Reflect.field(settings, t[0]);
			toggles.push(card(t[1], t[2], on, v -> {
				Reflect.setField(settings, t[0], v);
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
		for (theme in ["system", "light", "dark"])
			themes.push(button("btn " + (settings.theme == theme ? "sel" : ""), theme.charAt(0).toUpperCase() + theme.substr(1), () -> {
				settings.theme = theme;
				Main.saveSettings();
			}));

		return el("div", "cols", [
			el("div", "col", [
				text("h1", "", "Settings"),
				text("div", "lab", "Privacy"),
				text("div", "hint", "This tool collects no data. The only optional logging is a local error log, and sending one is always up to you.",
					"font-size:13px"),
				el("div", "col", toggles, "gap:4px"),
				text("div", "hint", "Tokens are always redacted in anything hxPush prints or shows.")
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
				text("div", "lab", "Settings folder", "margin-top:8px"),
				text("div", "hint mono", Main.state.configDir)
			], "flex:1 1 320px;gap:8px")
		]);
	}

	static function verification(settings:Dynamic):Element {
		var on:Bool = settings.requireVerification;
		var toggle = card("Confirm it is me",
			"Ask before releasing, showing, saving or deleting a login, allowing repository commands, or changing security settings", on, v -> {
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
