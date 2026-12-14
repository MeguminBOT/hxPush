package hxpush.core;

/** Keep a Changelog style editing of CHANGELOG.md. **/
class Changelog {
	/**
		Inserts `section` (already markdown, starting with "## [x.y.z] - date") above the first
		released section, below "## [Unreleased]". Appends when no released section exists.
		The path comes from the library's config, default CHANGELOG.md.
	**/
	public static function insertSection(text:String, section:String):String {
		var lines = text.split("\n");
		var at = -1;
		for (i in 0...lines.length) {
			if (StringTools.startsWith(lines[i], "## ") && lines[i].indexOf("Unreleased") < 0) {
				at = i;
				break;
			}
		}
		var block = StringTools.rtrim(section).split("\n").concat([""]);
		if (at < 0) {
			var tail = StringTools.rtrim(text);
			return tail + "\n\n" + block.join("\n");
		}
		return lines.slice(0, at).concat(block).concat(lines.slice(at)).join("\n");
	}

	/** Date used in headings: YYYY-MM-DD, local time. **/
	public static function today():String {
		return DateTools.format(Date.now(), "%Y-%m-%d");
	}
}
