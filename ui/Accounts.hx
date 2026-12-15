import Dom.*;
import js.html.Element;
import js.html.InputElement;
import js.html.Node;

typedef Service = {
	var id:String;
	var name:String;
	var sub:String;
	var secret:String;
	var url:String;
	var hint:String;
}

/** Connections. Secrets are sent to the OS keychain and only read back when the user presses Show. **/
class Accounts {
	static var SERVICES:Array<Service> = [
		{id: "haxelib", name: "Haxelib", sub: "lib.haxe.org", secret: "Password", url: "",
			hint: "Needed to submit releases. The login is checked with the haxelib server, and only the hash that haxelib expects is stored."},
		{id: "github", name: "GitHub", sub: "release pages", secret: "Personal access token", url: "",
			hint: "For release pages on github.com. Use a fine-grained token with access to your library repositories and the repository permission Contents set to Read and write."},
		{id: "gitlab", name: "GitLab", sub: "gitlab.com or self-hosted", secret: "Access token", url: "https://gitlab.com",
			hint: "For GitLab release pages, which are not available yet. Set the instance URL for self-hosted servers."},
		{id: "git", name: "Local git", sub: "uses your existing config", secret: "", url: "",
			hint: "Commits and pushes use your own git setup, so SSH keys and credential helpers keep working."},
		{id: "gitea", name: "Codeberg / Gitea / Forgejo", sub: "self-hosted friendly", secret: "Access token", url: "https://codeberg.org",
			hint: "For Codeberg, Gitea and Forgejo release pages, which are not available yet. Enter the server address and a token."}
	];

	static var selected = 0;
	static var revealed:String;
	static var visible = false;
	static var result = "";
	static var passed = false;
	static var typedName:String;

	static var protection:Dynamic;

	/** Asks which saved logins are not encrypted yet. Runs when the page is opened. **/
	public static function load():Void {
		Main.api("account/protection", {}, result -> {
			protection = result;
			Main.render();
		});
	}

	static function protectionNotice():Element {
		if (protection == null || !protection.supported)
			return null;
		var unprotected:Array<String> = protection.unprotected;
		if (unprotected.length == 0)
			return null;
		return el("div", "msg bad row", [
			text("span", "", 'Saved login not encrypted yet: ${unprotected.join(", ")}.', "flex:1"),
			button("btn sm", "Encrypt now", () -> Main.api("account/protect", {}, _ -> load()))
		], "max-width:540px");
	}

	/** Hides a revealed secret, for example when the page is left. **/
	public static function forget():Void
		revealed = null;

	public static function viewKey():String
		return '$selected';

	public static function view():Element {
		var accounts:Dynamic = Main.state.accounts;
		var side:Array<Node> = [text("div", "lab", "Connections", "padding:0 14px 8px")];
		for (i => service in SERVICES) {
			var stored = Reflect.field(accounts, service.id) != null;
			var item = button("item " + (i == selected ? "sel" : ""), "", () -> {
				selected = i;
				revealed = null;
				visible = false;
				result = "";
				typedName = null;
				Main.error = "";
				Main.render();
			}, "flex-direction:row;align-items:center;justify-content:space-between");
			item.appendChild(el("span", "col", [text("span", "", service.name), text("span", "hint", service.sub)], "gap:2px"));
			if (service.id != "git")
				item.appendChild(text("span", "badge " + (stored ? "opt" : "req"), stored ? "Saved" : "Not connected"));
			side.push(item);
		}

		var service = SERVICES[selected];
		var main:Array<Node> = [
			protectionNotice(),
			el("div", "col", [text("h1", "", service.name), text("div", "hint", service.hint, "max-width:540px;font-size:13px")])
		];
		if (service.id == "git") {
			var git = Main.state.git;
			function shown(v:String)
				return v == "" ? "(not set)" : v;
			main.push(el("div", "panel mono", [
				text("div", "", 'user.name = ${shown(git.name)}'),
				text("div", "", 'user.email = ${shown(git.email)}'),
				text("div", "", 'credential.helper = ${shown(git.helper)}')
			], "max-width:440px;padding:12px 14px;font-size:12px;line-height:1.8"));
			main.push(el("div", "row", [testButton("git", () -> {service: "git"}, "Reach the remote of each added library")]));
			main.push(resultLine());
		} else
			form(service, Reflect.field(accounts, service.id), main);
		return el("div", "body", [el("div", "side wide", side), el("div", "main", main, "padding:22px 32px;gap:16px")]);
	}

	static function form(service:Service, account:Dynamic, main:Array<Node>):Void {
		var username:String = typedName != null ? typedName : account == null ? "" : account.username;
		var url:String = account == null ? service.url : account.url;
		var secret = "";
		if (account != null)
			main.push(el("div", "panel col", [
				el("div", "row", [
					text("span", "lab", "Stored secret", "flex:1"),
					button("btn sm", revealed == null ? "Show" : "Hide", () -> {
						if (revealed != null) {
							revealed = null;
							Main.render();
						} else
							Main.api("account/secret", {service: service.id}, result -> {
								revealed = result.secret == null ? "(missing from the keychain)" : result.secret;
								var shown = revealed;
								js.Browser.window.setTimeout(() -> if (revealed == shown) {
									revealed = null;
									Main.render();
								}, 30000);
								Main.render();
							});
					})
				]),
				text("div", "mono " + (revealed == null ? "blur" : ""), revealed == null ? "hidden-hidden-hidden-hidden" : revealed,
					"font-size:13px;word-break:break-all"),
				text("div", "hint", "Saved in the OS keychain.")
			], "max-width:440px;padding:12px 14px;gap:8px"));
		var fields:Array<Node> = [];
		if (service.id == "haxelib")
			fields.push(el("div", "col", [text("div", "lab", "Username"), plain(input(username, "Username", v -> username = typedName = v))]));
		if (service.url != "")
			fields.push(el("div", "col", [text("div", "lab", "Instance URL"), plain(input(url, "Instance URL", v -> url = v))]));
		if (service.id == "haxelib")
			fields.push(el("div", "col", [
				text("div", "lab", "Server, leave empty for lib.haxe.org"),
				plain(input(url, "Server", v -> url = StringTools.trim(v), null, "text", "https://lib.haxe.org"))
			]));
		var box:InputElement = input("", service.secret, v -> secret = v, null, visible ? "text" : "password");
		var toggle:Element = null;
		toggle = button("btn sm", visible ? "Hide" : "Show", () -> {
			visible = box.type == "password";
			box.type = visible ? "text" : "password";
			toggle.textContent = visible ? "Hide" : "Show";
		}, "min-width:56px");
		fields.push(el("div", "col", [text("div", "lab", service.secret), el("div", "row", [box, toggle], "flex-wrap:nowrap")]));
		main.push(el("div", "col", fields, "max-width:440px;gap:12px"));
		if (service.id == "github") {
			var link = text("a", "", "Create a token on GitHub");
			link.setAttribute("href", "https://github.com/settings/personal-access-tokens/new?name=hxPush&description=Release%20pages&contents=write");
			link.setAttribute("target", "_blank");
			link.setAttribute("rel", "noopener noreferrer");
			main.push(el("div", "", [link]));
		}
		var connect:Element = null;
		connect = button("btn pri", account == null ? "Connect" : "Replace", () -> {
			var checks = service.id == "haxelib" || service.id == "github";
			connect.textContent = checks ? "Checking the login" : "Saving to the keychain";
			Dom.busy(connect);
			Main.api("account/connect", {service: service.id, username: username, url: url, secret: secret}, _ -> {
				revealed = null;
				typedName = null;
				result = checks ? "Connection works." : "";
				passed = true;
				Main.reload(service.id == "haxelib" ? () -> Main.api("haxelib/libraries", {}, _ -> Main.reload(Releases.start)) : null);
			});
		});
		main.push(el("div", "row", [
			connect,
			testButton(service.id, () -> {service: service.id, username: username, url: url, secret: secret},
				"Sign in with what you typed, or with the saved login when the box is empty"),
			account == null ? null : tip(button("btn", "Disconnect", () -> Main.api("account/disconnect", {service: service.id}, _ -> {
				revealed = null;
				result = "";
				Main.reload(load);
			})), "Delete the stored secret from the OS keychain"),
			text("span", "hint", "Secrets go to your OS keychain, encrypted with Windows Hello if you chose that, and stay blurred until you press Show.")
		], "gap:12px"));
		main.push(resultLine());
	}

	/** Does not rebuild the page before the answer arrives, so typed text stays in the boxes. **/
	static function testButton(id:String, input:Void->Dynamic, hint:String):Element {
		var button:Element = null;
		button = Dom.button("btn", "Test connection", () -> {
			button.textContent = "Testing";
			Dom.busy(button);
			function reset() {
				button.textContent = "Test connection";
				button.removeAttribute("disabled");
				button.classList.remove("busy");
			}
			Main.api("account/test", input(), answer -> {
				reset();
				passed = answer.ok;
				result = answer.message;
				var line = js.Browser.document.getElementById("test-result");
				if (line != null) {
					line.textContent = result;
					line.className = passed ? "ok" : "msg bad";
				}
			}, reset);
		});
		return tip(button, hint);
	}

	static function resultLine():Element {
		var line = text("div", passed ? "ok" : "msg bad", result, "white-space:pre-line;max-width:540px");
		line.id = "test-result";
		line.setAttribute("role", "status");
		return line;
	}
}
