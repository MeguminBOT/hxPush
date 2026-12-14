import js.Browser.document;
import js.Browser.window;
import js.html.Element;
import js.html.Event;

/**
	One shared tooltip for every element made with `Dom.tip`. It appears after a short hover, or at once on keyboard
	focus, and Escape, a click or scrolling closes it.
**/
class Tooltip {
	static inline var DELAY = 400;
	static inline var GAP = 6;
	static inline var EDGE = 8;

	static var box:Element;
	static var anchor:Element;
	static var timer = 0;

	public static function init():Void {
		box = Dom.el("div", "tip");
		box.id = "tip";
		box.setAttribute("role", "tooltip");
		box.hidden = true;
		document.body.appendChild(box);
		document.addEventListener("mouseover", (e:Event) -> {
			var next = owner(e);
			if (next == anchor)
				return;
			hide();
			if (next != null) {
				anchor = next;
				timer = window.setTimeout(show, DELAY);
			}
		});
		document.addEventListener("focusin", (e:Event) -> {
			var next = owner(e);
			hide();
			if (next != null && next.matches(":focus-visible")) {
				anchor = next;
				show();
			}
		});
		document.addEventListener("focusout", (_:Event) -> hide());
		document.documentElement.addEventListener("mouseleave", (_:Event) -> hide());
		document.addEventListener("mousedown", (_:Event) -> close());
		document.addEventListener("keydown", (e:js.html.KeyboardEvent) -> if (e.key == "Escape") close());
		window.addEventListener("scroll", (_:Event) -> close(), true);
		window.addEventListener("resize", (_:Event) -> close());
	}

	/** Forgets the current element. Call before the page is rebuilt. **/
	public static function hide():Void {
		close();
		anchor = null;
	}

	/** Closes the tooltip but remembers the element, so it stays closed until the pointer leaves. **/
	static function close():Void {
		window.clearTimeout(timer);
		box.hidden = true;
		if (anchor != null)
			anchor.removeAttribute("aria-describedby");
	}

	static function owner(e:Event):Null<Element> {
		var target:Element = cast e.target;
		return target.closest("[data-tip]");
	}

	static function show():Void {
		if (!anchor.isConnected)
			return;
		box.textContent = anchor.getAttribute("data-tip");
		box.style.left = "0";
		box.style.top = "0";
		box.hidden = false;
		var at = anchor.getBoundingClientRect();
		var width = box.offsetWidth;
		var height = box.offsetHeight;
		var view = document.documentElement;
		var left = Math.max(EDGE, Math.min(at.left + (at.width - width) / 2, view.clientWidth - width - EDGE));
		var top = at.bottom + GAP;
		if (top + height > view.clientHeight - EDGE)
			top = at.top - height - GAP;
		box.style.left = '${left}px';
		box.style.top = '${top}px';
		anchor.setAttribute("aria-describedby", box.id);
	}
}
