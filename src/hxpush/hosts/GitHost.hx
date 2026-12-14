package hxpush.hosts;

typedef HostRelease = {
	var tag:String;
	var name:String;
	var bodyMarkdown:String;
	var prerelease:Bool;
	var draft:Bool;
}

/** A git hosting service that supports release pages with Markdown. One implementation per service. **/
interface GitHost {
	/** "github" | "gitlab" | "gitea". Also the SecretStore key prefix. **/
	function id():String;

	/** Checks the stored token and returns only valid yes/no. Never return or log the token. **/
	function tokenIsValid():Bool;

	/** Creates the release page for an existing pushed tag. Returns the release URL. **/
	function createRelease(repo:String, release:HostRelease):String;
}

class GitHubHost implements GitHost {
	public function new() {}

	public function id()
		return "github";

	public function tokenIsValid():Bool
		throw "TODO: GET /user with the token, expect 200";

	public function createRelease(repo:String, release:HostRelease):String
		throw "TODO: POST /repos/{owner}/{repo}/releases";
}

class GitLabHost implements GitHost {
	public function new() {}

	public function id()
		return "gitlab";

	public function tokenIsValid():Bool
		throw "TODO";

	public function createRelease(repo:String, release:HostRelease):String
		throw "TODO: POST /projects/:id/releases. Support self-hosted instance URLs.";
}

class GiteaHost implements GitHost {
	public function new() {}

	public function id()
		return "gitea";

	public function tokenIsValid():Bool
		throw "TODO";

	public function createRelease(repo:String, release:HostRelease):String
		throw "TODO: Gitea/Forgejo/Codeberg release API. Needs an instance URL.";
}
