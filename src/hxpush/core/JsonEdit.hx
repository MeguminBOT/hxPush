package hxpush.core;

private typedef Member = {
	var key:String;
	var start:Int;
	var valueStart:Int;
	var valueEnd:Int;
}

private typedef ObjectSpan = {
	var members:Array<Member>;
	var close:Int;
}

/** Changes chosen keys of a JSON object inside its source text, leaving key order, other keys and formatting alone. **/
class JsonEdit {
	public static function update(text:String, target:Dynamic, keys:Array<String>):String {
		var eol = text.indexOf("\r\n") >= 0 ? "\r\n" : "\n";
		var open = skipSpace(text, 0);
		var first = scan(text, open).members[0];
		var unit = "  ";
		if (first != null) {
			var line = text.lastIndexOf("\n", first.start);
			if (line >= 0)
				unit = text.substring(line + 1, first.start);
		}
		return updateObject(text, open, target, keys, unit, eol, 1);
	}

	static function updateObject(text:String, open:Int, target:Dynamic, keys:Array<String>, unit:String, eol:String, depth:Int):String {
		for (key in keys) {
			var span = scan(text, open);
			var at = -1;
			for (i in 0...span.members.length)
				if (span.members[i].key == key)
					at = i;
			var member = at < 0 ? null : span.members[at];
			var value:Dynamic = Reflect.field(target, key);

			if (value == null) {
				if (member != null)
					text = remove(text, open, span, at);
			} else if (member == null) {
				var entry = eol + repeat(unit, depth) + haxe.Json.stringify(key) + ": " + render(value, unit, eol, depth, false);
				if (span.members.length == 0)
					text = text.substring(0, open + 1) + entry + eol + repeat(unit, depth - 1) + text.substr(span.close);
				else {
					var end = span.members[span.members.length - 1].valueEnd;
					text = text.substring(0, end) + "," + entry + text.substr(end);
				}
			} else {
				var source = text.substring(member.valueStart, member.valueEnd);
				var old:Dynamic = haxe.Json.parse(source);
				if (equal(old, value))
					continue;
				if (isObject(old) && isObject(value)) {
					var nested = [for (m in scan(text, member.valueStart).members) m.key];
					var added = [for (f in Reflect.fields(value)) if (nested.indexOf(f) < 0) f];
					added.sort(Reflect.compare);
					text = updateObject(text, member.valueStart, value, nested.concat(added), unit, eol, depth + 1);
				} else {
					var multiline = source.indexOf("\n") >= 0;
					text = text.substring(0, member.valueStart) + render(value, unit, eol, depth, multiline) + text.substr(member.valueEnd);
				}
			}
		}
		return text;
	}

	static function remove(text:String, open:Int, span:ObjectSpan, at:Int):String {
		var members = span.members;
		if (members.length == 1)
			return text.substring(0, open + 1) + text.substr(span.close);
		if (at == 0)
			return text.substring(0, members[0].start) + text.substr(members[1].start);
		return text.substring(0, members[at - 1].valueEnd) + text.substr(members[at].valueEnd);
	}

	static function render(value:Dynamic, unit:String, eol:String, depth:Int, multiline:Bool):String {
		if (Std.isOfType(value, Array)) {
			var items = [for (v in (value : Array<Dynamic>)) render(v, unit, eol, depth + 1, false)];
			if (!multiline || items.length == 0)
				return "[" + items.join(", ") + "]";
			var pad = eol + repeat(unit, depth + 1);
			return "[" + pad + items.join("," + pad) + eol + repeat(unit, depth) + "]";
		}
		if (isObject(value)) {
			var names = Reflect.fields(value);
			names.sort(Reflect.compare);
			if (names.length == 0)
				return "{}";
			var pad = eol + repeat(unit, depth + 1);
			var entries = [
				for (n in names)
					haxe.Json.stringify(n) + ": " + render(Reflect.field(value, n), unit, eol, depth + 1, false)
			];
			return "{" + pad + entries.join("," + pad) + eol + repeat(unit, depth) + "}";
		}
		return haxe.Json.stringify(value);
	}

	static function isObject(v:Dynamic):Bool
		return Type.typeof(v).match(TObject);

	static function equal(a:Dynamic, b:Dynamic):Bool {
		if (Std.isOfType(a, Array) && Std.isOfType(b, Array)) {
			var x:Array<Dynamic> = a;
			var y:Array<Dynamic> = b;
			if (x.length != y.length)
				return false;
			for (i in 0...x.length)
				if (!equal(x[i], y[i]))
					return false;
			return true;
		}
		if (isObject(a) && isObject(b)) {
			var names = Reflect.fields(a);
			if (names.length != Reflect.fields(b).length)
				return false;
			for (n in names)
				if (!Reflect.hasField(b, n) || !equal(Reflect.field(a, n), Reflect.field(b, n)))
					return false;
			return true;
		}
		return a == b;
	}

	static function repeat(s:String, times:Int):String
		return [for (_ in 0...times) s].join("");

	static function scan(text:String, open:Int):ObjectSpan {
		var members:Array<Member> = [];
		var i = skipSpace(text, open + 1);
		while (text.charAt(i) != "}") {
			var start = i;
			var keyEnd = skipString(text, i);
			var valueStart = skipSpace(text, skipSpace(text, keyEnd) + 1);
			var valueEnd = skipValue(text, valueStart);
			members.push({
				key: haxe.Json.parse(text.substring(start, keyEnd)),
				start: start,
				valueStart: valueStart,
				valueEnd: valueEnd
			});
			i = skipSpace(text, valueEnd);
			if (text.charAt(i) == ",")
				i = skipSpace(text, i + 1);
		}
		return {members: members, close: i};
	}

	static function skipSpace(text:String, i:Int):Int {
		while (i < text.length && StringTools.isSpace(text, i))
			i++;
		return i;
	}

	static function skipString(text:String, i:Int):Int {
		i++;
		while (i < text.length && text.charAt(i) != '"')
			i += text.charAt(i) == "\\" ? 2 : 1;
		return i + 1;
	}

	static function skipValue(text:String, i:Int):Int {
		var depth = 0;
		while (i < text.length) {
			var c = text.charAt(i);
			if (c == '"') {
				i = skipString(text, i);
				if (depth == 0)
					return i;
				continue;
			}
			if (c == "{" || c == "[")
				depth++;
			else if (c == "}" || c == "]") {
				if (depth == 0)
					return i;
				if (--depth == 0)
					return i + 1;
			} else if (depth == 0 && (c == "," || StringTools.isSpace(text, i)))
				return i;
			i++;
		}
		return i;
	}
}
