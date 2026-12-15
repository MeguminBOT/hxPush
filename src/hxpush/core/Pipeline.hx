package hxpush.core;

import hxpush.core.Config.GlobalConfig;
import hxpush.core.Config.LibraryConfig;
import hxpush.core.Config.ResolvedLibrary;
import hxpush.core.Manifest;
import hxpush.core.Manifest.ManifestTools;
import hxpush.core.Semver.BumpKind;
import hxpush.git.Git;
import hxpush.hosts.GitHubHost;

enum Step {
	WriteFiles; // haxelib.json (+ changelog when enabled), committed
	CommitAndTag; // tags that commit
	Push;
	HostRelease(hostId:String); // GitHub / GitLab page, Markdown notes
	HaxelibSubmit; // plain text note, always last
}

typedef ReleasePlan = {
	var version:String;
	var tag:String;
	var previousTag:Null<String>;
	var notesPlain:String;
	var notesMarkdown:String;
	var changelogSection:String;
	var steps:Array<Step>;
	var resume:Bool;
	var problems:Array<String>;
	var warnings:Array<String>;
}

/**
	The release sequence. ORDER IS A REQUIREMENT: git host release pages come before the haxelib submit.
	Host release pages are optional. Committing, tagging that commit and pushing are not: every release has them.
	The same order is shown in the UI (Release tab) and used by the CLI.
**/
class Pipeline {
	public static function plan(cfg:LibraryConfig):Array<Step> {
		var steps = [WriteFiles, CommitAndTag, Push];
		if (cfg.publishGitHub)
			steps.push(HostRelease("github"));
		if (cfg.publishGitLab)
			steps.push(HostRelease("gitlab"));
		if (cfg.publishGitea)
			steps.push(HostRelease("gitea"));
		if (cfg.publishHaxelib)
			steps.push(HaxelibSubmit);
		return steps;
	}

	/** Name of a step in an unfinished release record. **/
	public static function key(s:Step):String
		return switch s {
			case WriteFiles: "files";
			case CommitAndTag: "tag";
			case Push: "push";
			case HostRelease(id): id;
			case HaxelibSubmit: "haxelib";
		}

	public static function has(steps:Array<Step>, step:Step):Bool {
		for (s in steps)
			if (Type.enumEq(s, step))
				return true;
		return false;
	}

	public static function label(s:Step, tag:String, changelog = true):String
		return switch s {
			case WriteFiles: changelog ? "Commit haxelib.json and changelog" : "Commit haxelib.json";
			case CommitAndTag: 'Tag $tag';
			case Push: "Push to remote";
			case HostRelease("github"): "Create GitHub release";
			case HostRelease("gitlab"): "Create GitLab release";
			case HostRelease("gitea"): "Create Codeberg / Gitea release";
			case HostRelease(other): 'Create $other release';
			case HaxelibSubmit: "Submit to haxelib";
		}

	/**
		Works out the next release and checks that it can happen. Reads files and local git only: nothing is
		written, run or sent. Anything in `problems` blocks the release.
	**/
	public static function prepare(global:GlobalConfig, library:ResolvedLibrary, bump:BumpKind):ReleasePlan {
		var cfg = library.config;
		var plan:ReleasePlan = {
			version: "",
			tag: "",
			previousTag: null,
			notesPlain: "",
			notesMarkdown: "",
			changelogSection: "",
			steps: Pipeline.plan(cfg),
			resume: false,
			problems: [],
			warnings: []
		};

		var manifestFile = cfg.path + "/" + cfg.manifestPath;
		if (!sys.FileSystem.exists(manifestFile)) {
			plan.problems.push('${cfg.manifestPath} not found in ${cfg.path}');
			return plan;
		}
		var manifest = ManifestTools.load(manifestFile);
		var git = new Git(cfg.path);
		var unfinished = Config.unfinishedRelease(cfg.path);
		if (unfinished != null && git.isRepo()) {
			if (git.isHeadTagged(unfinished.tag) || !git.tagExists(unfinished.tag) && git.head() == unfinished.commit)
				return resume(library, plan, unfinished, manifest);
			plan.warnings.push('The release of ${unfinished.version} did not finish and its commit is no longer the last one. Releasing again starts a new version.');
		}
		var current = manifest.version == null ? null : Semver.parse(manifest.version);
		if (current == null) {
			plan.problems.push('${cfg.manifestPath} has no usable version');
			return plan;
		}
		var next = current.bump(bump);
		plan.version = next.toString();
		plan.tag = StringTools.replace(cfg.tagFormat, "{version}", plan.version);
		if (cfg.tagFormat.indexOf("{version}") < 0)
			plan.problems.push('tag format has no {version}: ${cfg.tagFormat}');

		var commits:Array<String> = [];
		if (!git.isRepo())
			plan.problems.push("not a git repository");
		else {
			if (!git.isClean())
				plan.problems.push("the working tree has uncommitted changes");
			if (!git.isValidBranchName(cfg.branch))
				plan.problems.push('not a valid branch name: ${cfg.branch}');
			var branch = git.currentBranch();
			if (branch != cfg.branch)
				plan.problems.push('on branch $branch, releases are made from ${cfg.branch}');
			if (!git.isValidTagName(plan.tag))
				plan.problems.push('not a valid tag name: ${plan.tag}');
			else if (git.tagExists(plan.tag))
				plan.problems.push('tag ${plan.tag} already exists');
			plan.previousTag = git.lastTag(StringTools.replace(cfg.tagFormat, "{version}", "*"));
			if (plan.previousTag != null) {
				var released = versionOfTag(cfg.tagFormat, plan.previousTag);
				if (released != null && next.compare(released) <= 0)
					plan.problems.push('${plan.version} is not higher than the last tag ${plan.previousTag}');
			}
			commits = git.subjectsSince(plan.previousTag);
			if (git.remoteUrl() == null)
				plan.problems.push("no git remote named origin");
		}

		var rules = ReleaseNotes.rulesFor(global, cfg);
		for (i => error in ReleaseNotes.validate(rules))
			if (error != null)
				plan.problems.push('invalid release note rule: ${rules[i].pattern}');
		var options = {stripPrNumbers: global.stripPrNumbers, capitalizeFirst: global.capitalizeFirst};
		plan.notesPlain = ReleaseNotes.build(commits, rules, options, PlainText);
		plan.notesMarkdown = ReleaseNotes.build(commits, rules, options, Markdown);
		if (plan.notesPlain == "")
			plan.problems.push("no release notes: no commits to report since the last tag");
		if (cfg.updateChangelog)
			plan.changelogSection = '## [${plan.version}] - ${Changelog.today()}\n\n${plan.notesMarkdown}';

		manifest.version = plan.version;
		manifest.releasenote = plan.notesPlain == "" ? "-" : plan.notesPlain;
		for (problem in ManifestTools.validate(manifest))
			plan.problems.push('${cfg.manifestPath}: $problem');

		accountProblems(plan, manifest, git);
		if (library.unapprovedCommands)
			plan.problems.push("this folder has git hooks or repository commands you have not approved");
		return plan;
	}

	/** The rest of a release that stopped part way. The version, tag and notes are the ones it started with. **/
	static function resume(library:ResolvedLibrary, plan:ReleasePlan, unfinished:Config.UnfinishedRelease, manifest:Manifest):ReleasePlan {
		var cfg = library.config;
		var git = new Git(cfg.path);
		plan.resume = true;
		plan.version = unfinished.version;
		plan.tag = unfinished.tag;
		plan.notesPlain = unfinished.notes;
		plan.notesMarkdown = unfinished.markdown == null ? unfinished.notes : unfinished.markdown;
		plan.steps = [for (step in plan.steps) if (unfinished.done.indexOf(key(step)) < 0) step];
		plan.previousTag = git.lastTag(StringTools.replace(cfg.tagFormat, "{version}", "*"));
		if (plan.previousTag == plan.tag)
			plan.previousTag = null;
		plan.warnings.push('The release of ${plan.version} stopped part way. Releasing again finishes the remaining steps.');
		if (!git.isClean())
			plan.problems.push("the working tree has uncommitted changes");
		if (git.currentBranch() != cfg.branch)
			plan.problems.push('on branch ${git.currentBranch()}, releases are made from ${cfg.branch}');
		accountProblems(plan, manifest, git);
		if (library.unapprovedCommands)
			plan.problems.push("this folder has git hooks or repository commands you have not approved");
		return plan;
	}

	static function accountProblems(plan:ReleasePlan, manifest:Manifest, git:Git):Void {
		for (step in plan.steps)
			switch step {
				case HostRelease("github"):
					var remote = git.remoteUrl();
					if (remote != null && GitHubHost.repoOf(remote) == null)
						plan.problems.push("origin is not a github.com repository. Turn off GitHub release in the Config tab.");
					if (Config.accounts().github == null)
						plan.problems.push("connect your GitHub account in Accounts, or turn off GitHub release in the Config tab");
				case HostRelease(_):
					plan.problems.push('${label(step, plan.tag)} is not available yet. Turn it off in the Config tab.');
				case HaxelibSubmit:
					var account:Dynamic = Config.accounts().haxelib;
					if (account == null)
						plan.problems.push("connect your haxelib account in Accounts, or turn off Submit to haxelib in the Config tab");
					else if (manifest.contributors == null || manifest.contributors.indexOf(account.username) < 0)
						plan.problems.push('your haxelib user ${account.username} is not in contributors');
				default:
			}
	}

	static function versionOfTag(format:String, tag:String):Null<Semver> {
		var parts = format.split("{version}");
		if (parts.length != 2 || !StringTools.startsWith(tag, parts[0]) || !StringTools.endsWith(tag, parts[1]))
			return null;
		return Semver.parse(tag.substring(parts[0].length, tag.length - parts[1].length));
	}
}
