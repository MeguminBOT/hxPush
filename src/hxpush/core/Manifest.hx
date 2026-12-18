package hxpush.core;

import haxe.DynamicAccess;

/** Contents of a haxelib.json. **/
typedef Manifest = {
	var name:String;
	var version:String;
	@:optional var url:String;
	var license:String;
	var contributors:Array<String>;
	var releasenote:String;
	@:optional var description:String;
	@:optional var tags:Array<String>;
	@:optional var classPath:String;
	@:optional var main:String;
	@:optional var dependencies:DynamicAccess<String>;
	@:optional var documentation:{?defines:String, ?metadata:String};
}

/** Describes one field so the UI can render the editor (required badge, hint, add/remove). **/
typedef FieldInfo = {
	var key:String;
	var required:Bool;
	var hint:String;
	var kind:FieldKind;
}

enum FieldKind {
	Text;
	Note; // several lines of text
	List; // comma separated in the UI, array in JSON
	Deps; // "name: version" per line in the UI, object in JSON
	Docs; // defines and metadata file paths, object in JSON
}

class ManifestTools {
	public static final LICENSES = ["GPL", "LGPL", "BSD", "Public", "MIT", "Apache"];

	static final VERSION = ~/^(\d|[1-9]\d*)\.(\d|[1-9]\d*)\.(\d|[1-9]\d*)(-(alpha|beta|rc)(\.(\d|[1-9]\d*))?)?$/;

	static final NAME = ~/^[A-Za-z0-9_.-]{3,}$/;

	public static final FIELDS:Array<FieldInfo> = [
		{key: "name", required: true, hint: "Library name", kind: Text},
		{key: "version", required: true, hint: "Semantic version", kind: Text},
		{key: "url", required: false, hint: "Project page or repository", kind: Text},
		{key: "license", required: true, hint: "GPL, LGPL, BSD, Public, MIT or Apache", kind: Text},
		{key: "contributors", required: true, hint: "Comma-separated haxelib usernames", kind: List},
		{key: "releasenote", required: true, hint: "Plain text on the library page", kind: Note},
		{key: "description", required: false, hint: "Short description", kind: Text},
		{key: "tags", required: false, hint: "Comma-separated", kind: List},
		{key: "classPath", required: false, hint: "Source folder", kind: Text},
		{key: "main", required: false, hint: "Class executed by haxelib run", kind: Text},
		{key: "dependencies", required: false, hint: "name: version, version optional", kind: Deps},
		{key: "documentation", required: false, hint: "JSON files describing defines and metadata", kind: Docs},
	];

	public static function load(path:String):Manifest {
		return haxe.Json.parse(stripBom(sys.io.File.getContent(path)));
	}

	/** Writes the known fields of `m` into the file. A field absent from `m` is removed, unknown keys stay untouched. **/
	public static function save(path:String, m:Manifest):Void {
		var text = sys.FileSystem.exists(path) ? sys.io.File.getContent(path) : "{}\n";
		var body = stripBom(text);
		haxe.Json.parse(body);
		var bom = text.substr(0, text.length - body.length);
		sys.io.File.saveContent(path, bom + JsonEdit.update(body, m, [for (f in FIELDS) f.key]));
	}

	public static function stripBom(text:String):String {
		var bom = String.fromCharCode(0xFEFF);
		return StringTools.startsWith(text, bom) ? text.substr(bom.length) : text;
	}

	/** Returns human-readable problems; empty means valid. **/
	public static function validate(m:Manifest):Array<String> {
		var problems = [];
		for (f in FIELDS) {
			if (!f.required)
				continue;
			var v:Dynamic = Reflect.field(m, f.key);
			if (v == null || (Std.isOfType(v, String) && StringTools.trim(v) == ""))
				problems.push('missing required field: ${f.key}');
		}
		if (m.name != null && m.name != "" && !isValidName(m.name))
			problems.push('invalid library name: ${m.name}');
		if (m.version != null && m.version != "" && !VERSION.match(m.version))
			problems.push('version must be MAJOR.MINOR.PATCH with an optional -alpha, -beta or -rc: ${m.version}');
		if (m.contributors != null && m.contributors.length == 0)
			problems.push('contributors needs at least one username');
		if (m.dependencies != null)
			for (name => version in m.dependencies)
				if (version != "" && !VERSION.match(version))
					problems.push('dependency $name must be a released version or empty: $version');
		if (m.license != null && LICENSES.indexOf(m.license) < 0)
			problems.push('unknown license: ${m.license}');
		return problems;
	}

	static function isValidName(name:String):Bool {
		var lower = name.toLowerCase();
		return NAME.match(name) && lower != "haxe" && lower != "all" && !StringTools.endsWith(lower, ".zip")
			&& !StringTools.endsWith(lower, ".hxml");
	}
}
