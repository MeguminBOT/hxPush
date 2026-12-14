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

	/** Editable release note rules. `changed` receives true when the table has to be rebuilt. **/
	public static function rules(rules:Array<Dynamic>, errors:Null<Array<String>>, changed:Bool->Void):Element {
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
			var remove = tip(button("btn sm", "x", () -> {
				rules.splice(i, 1);
				changed(true);
			}), "Delete this rule");
			remove.setAttribute("aria-label", "Delete this rule");
			var pattern = input(rule.pattern, "Match pattern", v -> rule.pattern = v, () -> changed(false));
			if (bad)
				pattern.style.borderColor = "var(--bad)";
			rows.push(el("div", "rules", [
				pattern,
				input(rule.replace, "Replacement", v -> rule.replace = v, () -> changed(false)),
				input(rule.group, "Group", v -> rule.group = v, () -> changed(false)),
				button("btn sm " + (rule.active ? "on" : "off"), rule.active ? "On" : "Off", () -> {
					rule.active = !rule.active;
					changed(true);
				}),
				remove
			]));
			if (bad)
				rows.push(text("div", "hint", "Invalid regular expression", "color:var(--bad);font-weight:600"));
		}
		return el("div", "col", rows);
	}
}
