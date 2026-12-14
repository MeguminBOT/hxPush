import js.Browser.document;
import js.html.Element;
import js.html.InputElement;
import js.html.Node;
import js.html.TextAreaElement;

/** Small helpers for building the page. No view layer: screens build their elements and rebuild them on change. **/
class Dom {
	public static function el(tag:String, cls = "", ?kids:Array<Node>, ?css:String):Element {
		var e = document.createElement(tag);
		if (cls != "")
			e.className = cls;
		if (css != null)
			e.setAttribute("style", css);
		if (kids != null)
			for (k in kids)
				if (k != null)
					e.appendChild(k);
		return e;
	}

	public static function text(tag:String, cls:String, value:String, ?css:String):Element {
		var e = el(tag, cls, null, css);
		e.textContent = value;
		return e;
	}

	public static function button(cls:String, label:String, onClick:Void->Void, ?css:String):Element {
		var e = text("button", cls, label, css);
		e.setAttribute("type", "button");
		e.onclick = _ -> onClick();
		return e;
	}

	/** A Fluent switch. `label` sits after the track; an empty label needs `name` for screen readers. **/
	public static function switcher(label:String, on:Bool, toggle:Bool->Void, name = "", ?css:String):Element {
		var e = button("switch", "", () -> toggle(!on), css);
		e.setAttribute("role", "switch");
		e.setAttribute("aria-checked", on ? "true" : "false");
		e.appendChild(el("span", "track"));
		if (label != "")
			e.appendChild(text("span", "", label));
		if (name != "")
			e.setAttribute("aria-label", name);
		return e;
	}

	/** A settings card: title and description on the left, a switch on the right. **/
	public static function card(title:String, description:String, on:Bool, toggle:Bool->Void):Element
		return el("div", "card", [
			el("div", "col", [text("span", "", title), text("span", "hint", description)], "gap:2px;flex:1"),
			switcher(on ? "On" : "Off", on, toggle, title, "flex-direction:row-reverse")
		]);

	/** Shows the button as working: disabled with a spinner. **/
	public static function busy(target:Element):Void {
		target.setAttribute("disabled", "");
		target.classList.add("busy");
	}

	/** The open dialog. Main.render puts it back after rebuilding the page. **/
	public static var overlay:Element;

	/** A modal Fluent dialog with a main action and Cancel, which has the focus. **/
	public static function dialog(title:String, body:String, action:String, onConfirm:Void->Void):Void {
		var previous = document.activeElement;
		var keys:js.html.KeyboardEvent->Void = null;
		function close() {
			if (overlay != null)
				overlay.remove();
			overlay = null;
			document.removeEventListener("keydown", keys);
			if (previous != null && document.body.contains(previous))
				previous.focus();
		}
		var confirm = button("btn pri", action, () -> {
			close();
			onConfirm();
		});
		var cancel = button("btn", "Cancel", close);
		var heading = text("h2", "", title);
		heading.id = "dialog-title";
		var box = el("div", "dialog", [heading, text("div", "", body), el("div", "actions", [confirm, cancel])]);
		box.setAttribute("role", "dialog");
		box.setAttribute("aria-modal", "true");
		box.setAttribute("aria-labelledby", "dialog-title");
		close();
		overlay = el("div", "scrim", [box]);
		overlay.onclick = e -> if (e.target == overlay) close();
		keys = e -> {
			if (e.key == "Escape")
				close();
			else if (e.key == "Tab") {
				e.preventDefault();
				(document.activeElement == confirm ? cancel : confirm).focus();
			}
		};
		document.addEventListener("keydown", keys);
		document.getElementById("app").appendChild(overlay);
		cancel.focus();
	}

	/** A field for ordinary text, such as a name or an address, in the body font instead of the code font. **/
	public static function plain<T:Element>(field:T):T {
		field.classList.add("text");
		return field;
	}

	/** Gives an element a tooltip, see `Tooltip`. **/
	public static function tip<T:Element>(target:T, value:String):T {
		target.setAttribute("data-tip", value);
		return target;
	}

	/** `onInput` runs on every keystroke and must not rebuild the page; `onChange` runs when the field is left. **/
	public static function input(value:String, label:String, onInput:String->Void, ?onChange:Void->Void, type = "text",
			placeholder = ""):InputElement {
		var e:InputElement = cast el("input", "in");
		e.type = type;
		e.value = value;
		e.placeholder = placeholder;
		e.setAttribute("aria-label", label);
		e.oninput = _ -> onInput(e.value);
		if (onChange != null)
			e.onchange = _ -> onChange();
		return e;
	}

	public static function area(value:String, label:String, onInput:String->Void, css = ""):TextAreaElement {
		var e:TextAreaElement = cast el("textarea", "in", null, css);
		e.value = value;
		e.setAttribute("aria-label", label);
		e.oninput = _ -> onInput(e.value);
		return e;
	}

	public static function fill(target:Element, kids:Array<Node>):Void {
		target.textContent = "";
		for (k in kids)
			if (k != null)
				target.appendChild(k);
	}

	public static function highlight(target:Element, json:String):Void {
		var token = ~/("(?:\\.|[^"\\])*")(\s*:)?|(-?\d+(?:\.\d+)?)|(true|false|null)|([{}\[\],:])/;
		target.textContent = "";
		function add(value:String, cls:String)
			target.appendChild(text("span", cls, value));
		var rest = json;
		while (token.match(rest)) {
			add(token.matchedLeft(), "");
			if (token.matched(1) != null) {
				add(token.matched(1), token.matched(2) != null ? "tk" : "ts");
				if (token.matched(2) != null)
					add(token.matched(2), "tp");
			} else if (token.matched(3) != null)
				add(token.matched(3), "tn");
			else if (token.matched(4) != null)
				add(token.matched(4), "tl");
			else
				add(token.matched(5), "tp");
			rest = token.matchedRight();
		}
		add(rest, "");
	}

	/** Release note rules. `changed` receives true when the table has to be rebuilt. Read only without `changed`. **/
	public static function rules(rules:Array<Dynamic>, errors:Null<Array<String>>, ?changed:Bool->Void):Element {
		var editable = changed != null;
		var heads = [
			["Match (regex)", "Commit subjects this rule applies to"],
			["Replace", "Text for the release note. $1, $2 are the captured groups"],
			["Group", "Heading the note goes under. \"drop\" leaves the commit out"],
			["Active", "Inactive rules are skipped"],
			["", ""]
		];
		var rows:Array<Node> = [
			el("div", "rules lab", [for (h in heads) (h[1] == "" ? text("span", "", h[0]) : tip(text("span", "", h[0]), h[1]) : Node)])
		];
		for (i => rule in rules) {
			var bad = errors != null && errors[i] != null;
			var remove = editable ? tip(button("btn sm subtle", "\u2715", () -> {
				rules.splice(i, 1);
				changed(true);
			}), "Delete this rule") : el("span");
			remove.setAttribute("aria-label", "Delete this rule");
			var fields = [
				input(rule.pattern, "Match pattern", v -> rule.pattern = v, () -> changed(false)),
				input(rule.replace, "Replacement", v -> rule.replace = v, () -> changed(false)),
				input(rule.group, "Group", v -> rule.group = v, () -> changed(false))
			];
			if (bad)
				fields[0].style.borderColor = "var(--bad)";
			var active = switcher("", rule.active, on -> {
				rule.active = on;
				changed(true);
			}, "Active");
			if (!editable) {
				for (field in fields)
					field.readOnly = true;
				active.setAttribute("disabled", "");
			}
			rows.push(el("div", "rules", [fields[0], fields[1], fields[2], active, remove]));
			if (bad)
				rows.push(text("div", "hint", "Invalid regular expression", "color:var(--bad);font-weight:600"));
		}
		return el("div", "col", rows);
	}
}
