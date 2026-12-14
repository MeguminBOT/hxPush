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
		return tip(button("btn off", "Encrypt logins with Windows Hello: off", () -> {
			settings.encryptLogins = true;
			Main.api("settings/save", {settings: settings}, _ -> Main.reload(), () -> settings.encryptLogins = false);
		}, "align-self:flex-start"), "Once on, encryption stays on");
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
			var toggle = button("btn " + (on ? "on" : "off"), "", () -> {
				Reflect.setField(settings, t[0], !on);
				Main.saveSettings();
			}, "display:flex;align-items:center;justify-content:space-between;gap:12px;text-align:left;padding:9px 12px");
			toggle.appendChild(el("span", "col", [text("span", "", t[1]), text("span", "hint", t[2], "color:inherit;font-weight:400")], "gap:2px"));
			toggle.appendChild(text("span", "", on ? "On" : "Off"));
			toggles.push(toggle);
		}

		var accounts:Dynamic = Main.state.accounts;
		var logins:Array<Node> = [];
		for (service in Reflect.fields(accounts)) {
			var account:Dynamic = Reflect.field(accounts, service);
			logins.push(el("div", "panel row", [
				text("span", "", account.username == "" ? service : '$service: ${account.username}', "flex:1"),
				tip(button("btn sm", "Remove", () -> Main.api("account/disconnect", {service: service}, _ -> Main.reload())),
					"Delete this login from the OS keychain")
			], "padding:6px 10px;font-size:13px"));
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
				el("div", "col", toggles),
				text("div", "hint", "Tokens are always redacted in anything hxPush prints or shows.")
			], "flex:1 1 320px;gap:12px"),
			el("div", "col", [
				text("div", "lab", "Security"),
				verification(settings),
				encryption(settings),
				tip(button("btn sm", "Start over", () -> {
					if (js.Browser.window.confirm("Start over deletes your saved logins from the keychain and asks the security questions again. Continue?"))
						Main.api("security/reset", {}, _ -> Main.reload());
				}, "align-self:flex-start"), "Delete saved logins and choose the security settings again"),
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
		var toggle = button("btn " + (on ? "on" : "off"), 'Confirm it is me: ${on ? "on" : "off"}', () -> {
			settings.requireVerification = !on;
			Main.api("settings/save", {settings: settings}, _ -> Main.render(), () -> settings.requireVerification = on);
		}, "align-self:flex-start");
		var test = button("btn sm", "Try it", () -> {
			tested = "";
			Main.api("security/test", {}, _ -> {
				tested = "Done.";
				Main.render();
			});
		});
		return el("div", "col", [
			tip(toggle, "Ask before showing, saving or deleting a login, allowing repository commands, or changing security settings"),
			text("div", "hint", security == null ? "Checking this computer" : 'Running on ${security.os}. ${security.detail}'),
			security != null && security.available ? el("div", "row", [test, text("span", "ok", tested)]) : null
		]);
	}
}
