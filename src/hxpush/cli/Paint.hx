package hxpush.cli;

import hxpush.core.Config;

class Paint {
	public static var enabled:Null<Bool>;

	public static function reset():Void
		enabled = null;

	public static function on():Bool {
		if (enabled == null)
			enabled = allowed(Sys.getEnv("NO_COLOR"), wanted()) && Term.colors();
		return enabled;
	}

	public static function allowed(noColor:Null<String>, setting:Bool):Bool
		return setting && (noColor == null || noColor == "");

	static function wanted():Bool
		return try Config.load().colors catch (e:Dynamic) true;

	static function tone(codes:String, value:String):String
		return value == "" || !on() ? value : '\x1b[${codes}m$value\x1b[0m';

	public static function title(value:String):String
		return tone("1;36", value);

	public static function strong(value:String):String
		return tone("1", value);

	public static function accent(value:String):String
		return tone("36", value);

	public static function good(value:String):String
		return tone("32", value);

	public static function warn(value:String):String
		return tone("33", value);

	public static function bad(value:String):String
		return tone("31", value);

	public static function dim(value:String):String
		return tone("90", value);

	public static function failure(message:String):String
		return StringTools.startsWith(StringTools.trim(message), "Nothing was") ? warn(message) : bad(message);

	public static function setting(value:String):String
		return tone("95", value);

	public static function value(shown:String):String {
		var other = shown.indexOf("  (the repository sets ");
		if (other >= 0)
			return value(shown.substr(0, other)) + warn(shown.substr(other));
		var plain = StringTools.trim(shown);
		return switch plain {
			case "on", "saved", "installed": good(shown);
			case "off", "-", "not connected", "not installed", "(not set)", "no haxelib.json", "uses your existing config": dim(shown);
			case "(missing)": bad(shown);
			case "(unsaved changes)": warn(shown);
			default: StringTools.startsWith(plain, "saved, ") ? good(shown) : setting(shown);
		}
	}

	public static function keys(prompt:String):String
		return on() ? ~/\[(\w)\]/g.replace(prompt, "[\x1b[1;36m$1\x1b[0m]") : prompt;

	public static function problems(list:Array<String>):String
		return [for (p in list) bad("Problem:") + " " + p].join("\n");

	public static function notes(text:String):String {
		if (!on())
			return text;
		return [
			for (line in text.split("\n")) {
				var plain = StringTools.trim(line);
				if (StringTools.startsWith(plain, "#"))
					title(line);
				else if (StringTools.endsWith(plain, ":") && !StringTools.startsWith(plain, "-"))
					strong(line);
				else
					line;
			}
		].join("\n");
	}

	public static function json(text:String):String {
		if (!on())
			return text;
		var token = ~/("(?:[^"\\]|\\.)*")(\s*:)?|\b(?:true|false|null)\b|-?\b\d+(?:\.\d+)?\b/;
		var out = new StringBuf();
		var rest = text;
		while (token.match(rest)) {
			out.add(token.matchedLeft());
			var quoted:Null<String> = token.matched(1);
			var colon:Null<String> = token.matched(2);
			out.add(quoted == null ? warn(token.matched(0)) : colon == null ? good(quoted) : accent(quoted) + colon);
			rest = token.matchedRight();
		}
		out.add(rest);
		return out.toString();
	}
}
