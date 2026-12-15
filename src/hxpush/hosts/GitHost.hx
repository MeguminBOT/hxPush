package hxpush.hosts;

typedef HostRelease = {
	var tag:String;
	var bodyMarkdown:String;
}

/** A git hosting service with release pages, for one repository and one login. **/
interface GitHost {
	/** Throws when the login cannot create releases in the repository. Creates and changes nothing. **/
	function check():Void;

	/** Creates the release page for a tag that is already pushed and returns its address. A page that is already there is kept. **/
	function createRelease(release:HostRelease):String;
}
