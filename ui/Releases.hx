import Dom.*;
import js.html.Element;
import js.html.Node;
import js.html.TextAreaElement;

/** The main screen: library list, and the Release, haxelib.json, Changelog and Config tabs. **/
class Releases {
	static var selected:String;
	static var detail:Dynamic;
	static var tab = "release";
	static var bump = "patch";
	static var plan:Dynamic;
	static var checked = false;
	static var releasing = false;
	static var outcome:Dynamic;
	static var notes = "";
	static var values = new Map<String, String>();
	static var shown = new Map<String, Bool>();
	static var changelog = "";
	static var message = "";
	static var adding = false;
	static var newPath = "";
	static var remote:Dynamic;
	static var loading = false;
	static var ruleErrors:Array<String>;

	public static function start():Void {
		if (Main.params.exists("tab"))
			tab = Main.params.get("tab");
		var libraries:Array<Dynamic> = Main.state.libraries;
		if (libraries.length > 0)
			open(libraries[0].path);
	}

	public static function viewKey():String
		return '$selected|$tab|${remote == null ? "" : remote.name}';

	static function open(path:String):Void {
		selected = path;
		remote = null;
		message = "";
		plan = null;
		checked = false;
		outcome = null;
		Main.api("library", {path: path}, result -> {
			detail = result;
			readManifest();
			changelog = detail.changelog == null ? "" : detail.changelog;
			Main.render();
			if (detail.manifestText != null)
				runPlan(false);
		});
	}

	static function original():Dynamic {
		var source:String = detail.manifestText;
		if (source == null)
			return {};
		return haxe.Json.parse(source.charCodeAt(0) == 0xFEFF ? source.substr(1) : source);
	}

	static function fields():Array<Dynamic>
		return Main.state.fields;

	static function readManifest():Void {
		var manifest = original();
		values = new Map();
		shown = new Map();
		for (f in fields()) {
			var value:Dynamic = Reflect.field(manifest, f.key);
			shown.set(f.key, f.required || value != null);
			values.set(f.key, value == null ? "" : switch (f.kind : String) {
				case "List": (value : Array<String>).join(", ");
				case "Deps", "Docs": [for (n in Reflect.fields(value)) '$n: ${Reflect.field(value, n)}'].join("\n");
				default: Std.string(value);
			});
		}
		if (detail.manifestText == null) {
			values.set("version", "0.0.1");
			values.set("license", "MIT");
		}
	}

	static function buildManifest():Dynamic {
		var manifest = original();
		for (f in fields()) {
			var key:String = f.key;
			if (!shown.get(key)) {
				Reflect.deleteField(manifest, key);
				continue;
			}
			var value = values.get(key);
			Reflect.setField(manifest, key, switch (f.kind : String) {
				case "List": ([for (v in value.split(",")) if (StringTools.trim(v) != "") StringTools.trim(v)] : Dynamic);
				case "Deps", "Docs":
					var object:Dynamic = {};
					for (line in value.split("\n")) {
						var at = line.indexOf(":");
						var name = StringTools.trim(at < 0 ? line : line.substr(0, at));
						if (name != "")
							Reflect.setField(object, name, at < 0 ? "" : StringTools.trim(line.substr(at + 1)));
					}
					object;
				default: value;
			});
		}
		return manifest;
	}

	static function pretty(value:Dynamic):String
		return haxe.Json.stringify(value, null, "  ");

	static function runPlan(byUser:Bool):Void {
		Main.api("release/plan", {path: selected, bump: bump}, result -> {
			plan = result;
			notes = plan.notes;
			checked = byUser;
			Main.render();
		});
	}

	public static function view():Element {
		var libraries:Array<Dynamic> = Main.state.libraries;
		var side:Array<Node> = [text("div", "lab", "Your libraries", "padding:0 14px 8px")];
		for (lib in libraries) {
			var path:String = lib.path;
			var item = button("item " + (path == selected && remote == null ? "sel" : ""), "", () -> open(path));
			item.appendChild(text("span", "", lib.name == null ? "new library" : lib.name));
			item.appendChild(text("span", "hint mono", lib.version == null ? "no haxelib.json" : 'v${lib.version}'));
			side.push(tip(item, path));
		}
		if (libraries.length == 0)
			side.push(text("div", "hint", "No folders added yet.", "padding:0 14px"));
		haxelibList(libraries, side);
		side.push(el("div", "col", [
			button("btn pri", "+ Add library", () -> {
				adding = !adding;
				Main.render();
			}),
			adding ? input(newPath, "Library folder", v -> newPath = v, null, "text", "Full path to the folder") : null,
			adding ? button("btn", "Add folder", () -> Main.api("library/add", {path: newPath}, result -> {
				adding = false;
				newPath = "";
				tab = "manifest";
				Main.reload(() -> open(result.path));
			})) : null
		], "padding:10px 14px"));

		var main:Array<Node> = [];
		if (remote != null)
			main.push(remoteView());
		else if (detail == null)
			main.push(text("div", "hint", "Add the folder of a library to begin."));
		else {
			var name:String = original().name;
			var tabs:Array<Node> = [
				for (t in [["release", "Release"], ["manifest", "haxelib.json"], ["changelog", "Changelog"], ["config", "Config"]])
					(button("tab " + (tab == t[0] ? "sel" : ""), t[1], () -> {
						tab = t[0];
						message = "";
						Main.render();
					}) : Node)
			];
			main.push(el("div", "", [
				el("div", "col", [
					text("h1", "mono", name == null ? "New library" : name),
					text("div", "hint mono", selected, "padding-bottom:8px")
				]),
				el("div", "row", tabs, "gap:0")
			], "display:flex;align-items:flex-end;justify-content:space-between;gap:12px;flex-wrap:wrap;border-bottom:1px solid var(--line)"));
			main.push(switch tab {
				case "manifest": manifestTab();
				case "changelog": changelogTab();
				case "config": configTab();
				default: releaseTab();
			});
		}
		return el("div", "body", [el("div", "side", side), el("div", "main", main)]);
	}

	/** Libraries on the haxelib account that no added folder is named after. **/
	static function haxelibList(folders:Array<Dynamic>, side:Array<Node>):Void {
		if (Main.state.accounts.haxelib == null)
			return;
		side.push(text("div", "lab", "On haxelib, no folder yet", "padding:12px 14px 8px"));
		var list:Dynamic = Main.state.haxelib;
		if (list != null) {
			var local = [for (f in folders) if (f.name != null) (f.name : String).toLowerCase()];
			var libraries:Array<Dynamic> = list.libraries;
			for (lib in libraries) {
				var name:String = lib.name;
				if (local.indexOf(name.toLowerCase()) >= 0)
					continue;
				var item = button("item " + (remote != null && remote.name == name ? "sel" : ""), "", () -> {
					remote = lib;
					newPath = "";
					Main.render();
				});
				item.appendChild(text("span", "", name));
				item.appendChild(text("span", "hint mono", 'v${lib.latestVersion}'));
				side.push(item);
			}
			var warning:String = list.warning;
			if (warning != "")
				side.push(text("div", "hint", warning, "padding:0 14px"));
		}
		var load:Element = null;
		load = button("btn sm", loading ? "Asking haxelib" : list == null ? "Load from haxelib" : "Refresh", () -> {
			loading = true;
			Main.render();
			Main.api("haxelib/libraries", {}, _ -> {
				loading = false;
				Main.reload(() -> {
					var folders:Array<Dynamic> = Main.state.libraries;
					if (detail == null && remote == null && folders.length > 0)
						open(folders[0].path);
				});
			});
		}, "margin:4px 14px;align-self:flex-start");
		if (loading)
			Dom.busy(load);
		side.push(tip(load, "Ask haxelib for the libraries on your account, and find their folders on this computer"));
	}

	static function remoteView():Element {
		var name:String = remote.name;
		return el("div", "col", [
			text("h1", "mono", name),
			text("div", "hint", 'Published on haxelib as v${remote.latestVersion}. To release it from here, add the folder with its source code.'),
			input(newPath, "Library folder", v -> newPath = v, null, "text", "Full path to the folder"),
			button("btn pri", "Add folder", () -> Main.api("library/add", {path: newPath}, result -> {
				newPath = "";
				tab = "release";
				Main.reload(() -> open(result.path));
			}), "align-self:flex-start")
		], "max-width:440px;gap:12px");
	}

	static function releaseTab():Element {
		if (detail.manifestText == null)
			return text("div", "msg bad", "This folder has no haxelib.json. Create it on the haxelib.json tab.");
		var bumps:Array<Node> = [text("span", "lab", "Version bump", "margin-right:6px")];
		for (kind in ["patch", "minor", "major"])
			bumps.push(tip(button("btn " + (kind == bump ? "sel" : ""), kind, () -> {
				bump = kind;
				runPlan(false);
			}), switch kind {
				case "patch": "Fixes only: 1.2.3 becomes 1.2.4";
				case "minor": "New features: 1.2.3 becomes 1.3.0";
				default: "Breaking changes: 1.2.3 becomes 2.0.0";
			}));
		if (plan == null)
			return el("div", "col", [el("div", "row", bumps), text("div", "hint", "Checking the repository")]);
		bumps.push(text("span", "mono", 'v${original().version} → v${plan.version}', "margin-left:auto"));

		var preview = el("pre", "code json", null, "min-height:180px");
		function refresh() {
			var manifest = original();
			manifest.version = plan.version;
			manifest.releasenote = notes;
			highlight(preview, pretty(manifest));
		}
		refresh();
		var steps:Array<String> = plan.steps;
		var tiles:Array<Node> = [
			for (i => label in steps)
				(el("div", "step " + (i == 0 ? "next" : ""), [
					text("div", "lab", i == 0 ? "First" : 'Step ${i + 1}', "color:inherit"),
					text("div", "", label, "font-size:12px;font-weight:600")
				]) : Node)
		];
		var problems:Array<String> = plan.problems;
		var warnings:Array<String> = plan.warnings;
		var results:Array<Node> = [];
		for (warning in warnings)
			results.push(text("div", "msg", 'Warning: $warning', "border:1px solid var(--stroke)"));
		for (problem in problems)
			results.push(text("div", "msg bad", problem));
		if (outcome != null) {
			var log:Array<String> = outcome.log;
			if (log.length > 0)
				results.push(text("pre", "code", log.join("\n"), "white-space:pre-wrap;margin:0"));
			results.push(outcome.error == null ? text("div", "msg good", 'Released ${outcome.version}.') : text("div", "msg bad", outcome.error));
		} else if (checked && problems.length == 0)
			results.push(text("div", "msg good", "Dry run passed. Nothing was changed."));
		var cfg:Dynamic = detail.effective;
		var before:String = cfg.beforeCommand;
		var after:String = cfg.afterCommand;
		var commands = [for (c in [before, after]) if (c != "") c];

		return el("div", "col", [
			el("div", "row", bumps),
			el("div", "row", [
				el("div", "col", [
					text("div", "lab", "Release notes, from the commits since " + (plan.previousTag == null ? "the start" : plan.previousTag)),
					area(notes, "Release notes", v -> {
						notes = v;
						refresh();
					}, "height:180px")
				], "flex:1 1 260px"),
				el("div", "col", [text("div", "lab", "haxelib.json after release"), preview], "flex:1 1 260px")
			], "gap:16px;align-items:stretch"),
			el("div", "row", tiles, "align-items:stretch"),
			commands.length == 0 ? null : text("div", "hint", "Commands that would run: " + commands.join(" ; ")),
			el("div", "col", results),
			el("div", "row", [
				tip(button("btn", "Dry run", () -> runPlan(true)), "Check the repository and list the release steps without changing anything"),
				releaseButton(problems.length == 0 && (checked || cfg.dryRunFirst != true || plan.resume == true), steps),
				text("span", "hint", cfg.dryRunFirst == true && !checked && plan.resume != true ? "Run the dry run first. It is required in this library's Config tab." : "")
			])
		], "gap:14px");
	}

	static function releaseButton(ready:Bool, steps:Array<String>):Element {
		var version:String = plan.version;
		var resume = plan.resume == true;
		var release = button("btn pri", releasing ? "Releasing" : resume ? 'Finish $version' : 'Release $version', () -> {
			var submits = steps.indexOf("Submit to haxelib") >= 0;
			var body = "Steps: " + steps.join(", ") + "." + (submits ? " A version on haxelib cannot be changed or removed afterwards." : "");
			Dom.dialog(resume ? 'Finish the release of $version?' : 'Release $version?', body, resume ? "Finish release" : "Release", run);
		});
		if (releasing)
			Dom.busy(release);
		else if (!ready)
			release.setAttribute("disabled", "");
		return tip(release, resume ? "Run the steps that did not finish last time" : "Commit, tag and push the release, then publish it");
	}

	static function run():Void {
		releasing = true;
		outcome = null;
		Main.render();
		var path = selected;
		Main.api("release/run", {path: path, bump: bump, notes: notes}, result -> {
			releasing = false;
			Main.reload(() -> {
				open(path);
				outcome = result;
				Main.render();
			});
		}, () -> releasing = false);
	}

	static function manifestTab():Element {
		var preview = el("pre", "code json", null, "min-height:240px");
		var status = el("div", "msg");
		function refresh() {
			highlight(preview, pretty(buildManifest()));
			var missing:Array<String> = [];
			for (f in fields())
				if (f.required && StringTools.trim(values.get(f.key)) == "")
					missing.push(f.key);
			status.className = "msg " + (missing.length == 0 ? "good" : "bad");
			status.textContent = missing.length == 0 ? "All required fields present" : "Missing: " + missing.join(", ");
		}
		var rows:Array<Node> = [];
		for (f in fields()) {
			var key:String = f.key;
			var required:Bool = f.required;
			var head:Array<Node> = [
				text("span", "mono", key, "font-size:13px;font-weight:600"),
				text("span", "badge " + (required ? "req" : "opt"), required ? "required" : "optional"),
				text("span", "hint", f.hint, "flex:1")
			];
			if (!required)
				head.push(button("btn sm", shown.get(key) ? "Remove" : "Add", () -> {
					shown.set(key, !shown.get(key));
					Main.render();
				}));
			var control:Node = null;
			if (shown.get(key)) {
				function set(v:String) {
					values.set(key, v);
					refresh();
				}
				control = switch (f.kind : String) {
					case "Deps", "Docs": area(values.get(key), key, set, "height:56px");
					case "Note": area(values.get(key), key, set, "height:96px");
					default: input(values.get(key), key, set);
				}
			}
			rows.push(el("div", "col", [el("div", "row", head), control],
				"flex:none;padding-bottom:8px;border-bottom:1px solid var(--line)"));
		}
		refresh();
		return el("div", "row", [
			el("div", "col", rows, "flex:2 1 320px;max-height:560px;overflow-y:auto;gap:10px;padding-right:8px"),
			el("div", "col", [
				text("div", "lab", "Preview"),
				preview,
				status,
				button("btn pri", "Save and commit", () -> Main.api("manifest/save", {path: selected, manifest: buildManifest()}, result -> {
					var note = result.committed ? "Written and committed." : "Nothing changed.";
					Main.reload(() -> Main.api("library", {path: selected}, fresh -> {
						detail = fresh;
						readManifest();
						message = note;
						plan = null;
						Main.render();
						runPlan(false);
					}));
				})),
				text("div", "hint", message == "" ? "Writes haxelib.json and commits it with your git identity." : message)
			], "flex:1 1 240px;gap:10px")
		], "gap:18px;align-items:flex-start");
	}

	static function markdown(source:String):Array<Node> {
		var blocks:Array<Node> = [];
		for (raw in source.split("\n")) {
			var line = StringTools.trim(StringTools.replace(raw, "**", ""));
			if (line == "")
				continue;
			var block = if (StringTools.startsWith(line, "### "))
				text("div", "", line.substr(4), "font-size:13px;font-weight:700;margin:10px 0 4px;color:var(--muted)")
			else if (StringTools.startsWith(line, "## "))
				text("div", "", line.substr(3),
					"font-size:16px;font-weight:700;margin:14px 0 4px;padding-bottom:4px;border-bottom:1px solid var(--line)")
			else if (StringTools.startsWith(line, "# "))
				text("div", "", line.substr(2), "font-size:21px;font-weight:700;margin:0 0 8px")
			else if (StringTools.startsWith(line, "- "))
				text("div", "", "• " + line.substr(2), "line-height:1.5;padding-left:14px")
			else
				text("div", "", line, "line-height:1.5;margin:6px 0");
			blocks.push(block);
		}
		return blocks;
	}

	static function changelogTab():Element {
		var preview = el("div", "panel", markdown(changelog), "flex:1 1 280px;min-width:0;max-height:420px;padding:12px 16px;overflow-y:auto");
		var source:TextAreaElement = area(changelog, "Changelog source", v -> {
			changelog = v;
			fill(preview, markdown(v));
		}, "flex:1 1 280px;width:auto;min-width:0;min-height:320px");
		var tools:Array<Node> = [text("span", "mono", detail.effective.changelogPath, "font-weight:600;margin-right:8px")];
		for (tool in [["H2", "## "], ["H3", "### "], ["Bullet", "- "], ["Link", "[text](https://)"], ["Code", "`code`"]])
			tools.push(tip(button("btn sm", tool[0], () -> {
				var at = source.selectionStart;
				changelog = source.value.substr(0, at) + tool[1] + source.value.substr(at);
				Main.render();
			}), 'Insert ${tool[1]} at the cursor'));
		if (detail.manifestText != null && plan != null)
			tools.push(tip(button("btn sm pri", 'Add section for v${plan.version}', () -> {
				Main.api("changelog/section", {path: selected, text: changelog, bump: bump, notes: notes}, result -> {
					changelog = result.text;
					Main.render();
				});
			}, "margin-left:auto"), "Insert a section for the next version with the generated release notes. Not saved yet"));
		return el("div", "col", [
			el("div", "row", tools),
			el("div", "row", [source, preview], "gap:16px;align-items:stretch"),
			el("div", "row", [
				button("btn sel", "Save and commit", () -> Main.api("changelog/save", {path: selected, text: changelog}, result -> {
					message = result.committed ? "Written and committed." : "Nothing changed.";
					detail.changelog = changelog;
					plan = null;
					Main.render();
					runPlan(false);
				})),
				text("span", "hint", message)
			])
		], "gap:12px");
	}

	static function saveConfig(rebuild:Bool):Void {
		var rules:Array<Dynamic> = detail.config.rules;
		Main.api("config/save", {path: selected, config: detail.config}, _ -> {
			Main.api("notes/preview", {commits: [], rules: rules}, checkedRules -> {
				ruleErrors = checkedRules.errors;
				Main.api("library", {path: selected}, fresh -> {
					detail = fresh;
					plan = null;
					if (rebuild)
						Main.render();
					runPlan(false);
				});
			});
		});
	}

	static function configTab():Element {
		var cfg:Dynamic = detail.config;
		var inputs:Array<Node> = [];
		for (f in [
			["tagFormat", "Tag format", "{version} is replaced when tagging"],
			["branch", "Release branch", "Releases are made from this branch"],
			["changelogPath", "Changelog path", "Relative to the library folder"],
			["manifestPath", "Manifest path", "Where haxelib.json lives"],
			["beforeCommand", "Before release command", "A failure stops the release"],
			["afterCommand", "After release command", "Runs after a successful release"]
		])
			inputs.push(el("div", "col", [
				text("div", "lab", f[1]),
				input(Reflect.field(cfg, f[0]), f[1], v -> Reflect.setField(cfg, f[0], v), () -> saveConfig(false)),
				text("span", "hint", f[2])
			]));
		var toggles:Array<Node> = [];
		for (t in [
			["publishGitHub", "GitHub release", "Create a release page on GitHub with the release notes"],
			["publishGitLab", "GitLab release", "Create a release on GitLab. Not available yet"],
			["publishGitea", "Codeberg / Gitea release", "Create a release on Codeberg, Gitea or Forgejo. Not available yet"],
			["publishHaxelib", "haxelib", "Submit the new version to haxelib"],
			["updateChangelog", "Update changelog", "Add the release notes to the changelog"],
			["dryRunFirst", "Dry run first", "Require a dry run before a release"]
		]) {
			var on:Bool = Reflect.field(cfg, t[0]);
			toggles.push(tip(switcher(t[1], on, v -> {
				Reflect.setField(cfg, t[0], v);
				saveConfig(true);
			}), t[2]));
		}
		var rules:Array<Dynamic> = cfg.rules;
		var overriding:Bool = cfg.overrideRules;
		var modes:Array<Node> = [
			for (mode in [false, true])
				(button("btn " + (overriding == mode ? "sel" : ""), mode ? "Own rules for this library" : "Follow the Templates page", () -> {
					cfg.overrideRules = mode;
					saveConfig(true);
				}) : Node)
		];
		if (overriding) {
			modes.push(tip(button("btn", "Copy the chosen template", () -> {
				cfg.rules = haxe.Json.parse(haxe.Json.stringify(Templates.chosenRules()));
				saveConfig(true);
			}, "margin-left:auto"), "Replace this library's rules with the template chosen on the Templates page"));
			modes.push(button("btn", "Add rule", () -> {
				rules.push({pattern: "", replace: "$1", group: "Other", active: true});
				saveConfig(true);
			}));
		}
		var repo:Array<Node> = [];
		if (detail.repoFile != null)
			repo.push(text("div", "msg", '${detail.repoFile} in this repository overrides some of these settings.',
				"border:1px solid var(--stroke)"));
		if (detail.unapproved) {
			var hooks:Array<String> = detail.hooks;
			var lines:Array<String> = [];
			if (detail.effective.beforeCommand != "" || detail.effective.afterCommand != "")
				lines.push('before: ${detail.effective.beforeCommand}\nafter: ${detail.effective.afterCommand}');
			if (hooks.length > 0)
				lines.push('git hooks: ${hooks.join(", ")}');
			repo.push(el("div", "col", [
				text("div", "msg bad",
					"This folder runs programs you have not approved when hxPush commits or releases. Read them before approving."),
				text("pre", "code", lines.join("\n"), "min-height:0"),
				button("btn", "Approve", () -> Main.api("config/approve", {path: selected, hash: detail.commandsHash}, _ -> open(selected)),
					"align-self:flex-start")
			]));
		}
		return el("div", "col", [
			el("div", "col", repo),
			el("div", "", inputs, "display:grid;grid-template-columns:repeat(auto-fit, minmax(260px, 1fr));gap:12px 18px"),
			el("div", "col", [
				text("div", "lab", "Publish to"),
				el("div", "", toggles, "display:grid;grid-template-columns:repeat(auto-fill, minmax(230px, 1fr));gap:4px 18px"),
				text("div", "hint",
					"Release pages are optional. Every release is committed, tagged and pushed, so each haxelib version has a tag.")
			]),
			el("div", "col", [
				text("div", "lab", "Release note rules"),
				el("div", "row", modes),
				overriding ? Dom.rules(rules, ruleErrors, saveConfig) : text("div", "hint",
					Main.state.settings.useTemplates == true ? "This library uses the template chosen on the Templates page."
					: "Templates are off on the Templates page, so the release notes list the commit subjects as written.")
			])
		], "gap:16px");
	}
}
