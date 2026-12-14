import Dom.*;
import hxpush.AppInfo;
import js.Browser.document;
import js.Browser.window;
import js.html.Node;
import js.html.XMLHttpRequest;

/**
	Browser UI, compiled to ui/dist/ui.js with `haxe ui.hxml` and shipped inside the haxelib package, so users never
	build anything.
**/
class Main {
	static var token = "";

	public static var state:Dynamic;
	public static var page = "releases";
	public static var params = new Map<String, String>();
	public static var error = "";

	static inline var ENTER_MS = 160;
	static var shownPage = "";
	static var shownView = "";
	static var enterClass = "";
	static var enteredAt = 0.;

	static function main() {
		for (part in window.location.hash.substr(1).split("&")) {
			var at = part.indexOf("=");
			if (at > 0)
				params.set(part.substr(0, at), part.substr(at + 1));
		}
		if (params.exists("p"))
			page = params.get("p");
		window.history.replaceState(null, "", window.location.pathname);
		document.title = AppInfo.NAME;
		Tooltip.init();
		window.matchMedia("(prefers-color-scheme: dark)").addListener(_ -> render());
		var storage = window.sessionStorage;
		if (!params.exists("c")) {
			var saved = storage.getItem("token");
			token = saved == null ? "" : saved;
			start();
			return;
		}
		var x = new XMLHttpRequest();
		x.open("POST", "/api/session");
		x.setRequestHeader("X-Launch-Code", params.get("c"));
		x.onload = () -> {
			if (x.status != 200) {
				error = x.responseText;
				render();
				return;
			}
			token = haxe.Json.parse(x.responseText).token;
			storage.setItem("token", token);
			start();
		};
		x.onerror = () -> {
			error = "The server is not answering. Start it again.";
			render();
		};
		x.send();
	}

	static inline var ALIVE_MS = 30000;
	static var stopped = false;

	/** Tells the server the window is in use while it has focus, so the server does not stop. **/
	static function keepAlive():Void {
		function ping() {
			if (stopped || !document.hasFocus() || document.visibilityState != js.html.VisibilityState.VISIBLE)
				return;
			var x = new XMLHttpRequest();
			x.open("POST", "/api/alive");
			x.setRequestHeader("X-Session-Token", token);
			x.onload = () -> if (x.status != 200) gone();
			x.onerror = gone;
			x.send("{}");
		}
		window.setInterval(ping, ALIVE_MS);
		window.addEventListener("focus", ping);
	}

	static function gone():Void {
		if (stopped)
			return;
		stopped = true;
		error = 'hxPush has stopped, most likely after ${AppInfo.IDLE_MINUTES} minutes without use. Run hxpush to start it again.';
		render();
	}

	static function start():Void {
		keepAlive();
		reload(() -> {
			Releases.start();
			if (page == "templates")
				Templates.preview();
			if (page == "settings")
				Settings.load();
			if (page == "accounts")
				Accounts.load();
		});
	}

	public static function reload(?then:Void->Void):Void {
		api("state", {}, result -> {
			state = result;
			render();
			if (then != null)
				then();
		});
	}

	/** Requests that can wait for the system's "confirm it is you" prompt. **/
	static var CONFIRMED = [
		"account/connect", "account/disconnect", "account/secret", "account/protect", "account/test", "config/save", "config/approve", "settings/save", "security/test", "security/choose", "security/reset", "release/run"
	];

	public static function api(route:String, body:Dynamic, done:Dynamic->Void, ?failed:Void->Void):Void {
		var x = new XMLHttpRequest();
		x.open("POST", "/api/" + route);
		x.setRequestHeader("X-Session-Token", token);
		var waiting:js.html.Element = null;
		var timer = CONFIRMED.indexOf(route) < 0 ? 0 : window.setTimeout(() -> {
			waiting = text("div", "toast", "Still working. If your system asks you to confirm it is you, answer that prompt.");
			waiting.setAttribute("role", "status");
			document.body.appendChild(waiting);
		}, 900);
		function settled() {
			window.clearTimeout(timer);
			if (waiting != null)
				waiting.remove();
		}
		x.onload = () -> {
			settled();
			var result:Dynamic = try haxe.Json.parse(x.responseText) catch (e:Dynamic) {error: x.responseText};
			if (x.status == 401)
				result = {error: "This window is no longer connected. Start hxPush again to open a new one."};
			if (x.status == 200) {
				error = "";
				done(result);
			} else {
				error = result.error;
				if (failed != null)
					failed();
				render();
			}
		};
		x.onerror = () -> {
			settled();
			error = "The server is not answering. Start it again.";
			render();
		};
		x.send(haxe.Json.stringify(body));
	}

	static function dark():Bool {
		var theme:String = state.settings.theme;
		return theme == "system" ? window.matchMedia("(prefers-color-scheme: dark)").matches : theme == "dark";
	}

	public static function saveSettings():Void
		api("settings/save", {settings: state.settings}, _ -> render());

	/**
		Plays the entrance animation when the page, or the selection or tab on it, changes. A rebuild while it runs
		picks it up where it was, so it never restarts.
	**/
	static function animate(content:js.html.Element):Void {
		var view = switch page {
			case "releases": Releases.viewKey();
			case "accounts": Accounts.viewKey();
			default: "";
		}
		var now = window.performance.now();
		if (page != shownPage || view != shownView) {
			enterClass = page != shownPage ? "enter-page" : "enter-view";
			enteredAt = now;
			shownPage = page;
			shownView = view;
		}
		var since = now - enteredAt;
		if (since >= ENTER_MS)
			return;
		content.classList.add(enterClass);
		content.style.setProperty("--since", '-${since}ms');
	}

	public static function render():Void {
		var app = document.getElementById("app");
		Tooltip.hide();
		if (state == null) {
			fill(app, [text("div", "msg bad", error)]);
			return;
		}
		app.setAttribute("data-theme", dark() ? "dark" : "light");
		var links:Array<Node> = [
			for (name in ["releases", "templates", "accounts", "settings"]) {
				var link = text("a", name == page ? "sel" : "", name.charAt(0).toUpperCase() + name.substr(1));
				link.setAttribute("href", "#");
				link.onclick = e -> {
					e.preventDefault();
					page = name;
					error = "";
					Accounts.forget();
					if (name == "accounts")
						Accounts.load();
					render();
					if (name == "templates")
						Templates.preview();
					if (name == "settings")
						Settings.load();
				};
				(link : Node);
			}
		];
		var header = el("div", "hdr", [
			text("div", "brand", AppInfo.NAME),
			el("nav", "", links),
			button("tgl", dark() ? "Light mode" : "Dark mode", () -> {
				state.settings.theme = dark() ? "light" : "dark";
				saveSettings();
			})
		]);
		var first = Setup.pending("start");
		var content = first.length > 0 ? Setup.view("Before you start", first) : switch page {
			case "templates": Templates.view();
			case "accounts": Setup.pending("accounts").length > 0 ? Setup.view("Saved logins", Setup.pending("accounts")) : Accounts.view();
			case "settings": Settings.view();
			default: Releases.view();
		}
		var banner = error == "" ? null : text("div", "msg bad", error, "margin:8px 16px");
		var tampered = state.tampered != true ? null : text("div", "msg bad",
			"Security settings were changed outside hxPush, so they were put back to safe values: confirmation and encryption are on, and approvals and release commands were cleared.",
			"margin:8px 16px");
		animate(content);
		var scroll = window.scrollY;
		fill(app, [first.length > 0 ? el("div", "hdr", [text("div", "brand", AppInfo.NAME)]) : header, tampered, banner, content]);
		if (Dom.overlay != null)
			app.appendChild(Dom.overlay);
		window.scrollTo(0, scroll);
	}
}
