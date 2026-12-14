import Dom.*;
import js.html.Element;
import js.html.Node;

/** The security choices, asked before the first use of hxPush and before a part that needs a new choice. **/
class Setup {
	public static function pending(where:String):Array<Dynamic> {
		var all:Array<Dynamic> = Main.state.securityPending;
		return all == null ? [] : [for (q in all) if (q.where == where) q];
	}

	public static function view(heading:String, questions:Array<Dynamic>):Element {
		var cards:Array<Node> = [
			text("h1", "", heading),
			text("div", "hint", Main.state.encryption == true
				? "Choose how hxPush protects your logins and actions. You can change these later in Settings, except encryption: once it is on it cannot be turned off. To undo it you have to set hxPush up again with Start over in Settings, which deletes your saved logins."
				: "Choose how hxPush protects your logins and actions. You can change this later in Settings.", "font-size:13px")
		];
		for (q in questions) {
			var buttons:Array<Node> = [button("btn pri", q.yes, () -> choose(q.id, true))];
			if (q.no != null)
				buttons.push(button("btn", q.no, () -> choose(q.id, false)));
			cards.push(el("div", "panel col", [
				text("div", "", q.title, "font-weight:600"),
				text("div", "hint", q.text, "font-size:13px"),
				q.note == "" ? null : text("div", "hint", q.note),
				el("div", "row", buttons, "gap:10px;margin-top:4px")
			], "padding:16px 18px;gap:8px"));
		}
		return el("div", "body", [el("div", "main", cards, "padding:28px 32px;gap:16px;max-width:620px")]);
	}

	static function choose(id:String, yes:Bool):Void
		Main.api("security/choose", {id: id, yes: yes}, _ -> Main.reload(() -> if (Main.page == "accounts") Accounts.load()));
}
