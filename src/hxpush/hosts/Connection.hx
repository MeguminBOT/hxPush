package hxpush.hosts;

typedef Reply = {
	var status:Int;
	var body:String;
}

/** Signs in to a git host with a token, to show that the token and the address work. **/
class Connection {
	/** One GET request. Replaced by tests only. **/
	public static var get:(url:String, headers:Map<String, String>) -> Reply = request;

	/** The account name the token belongs to, or null when the host rejects the token. **/
	public static function account(service:String, address:String, token:String):Null<String> {
		if (~/[\x00-\x20]/.match(token))
			throw "The token contains spaces or line breaks";
		var base = haxe.io.Path.removeTrailingSlashes(address);
		var headers = ["User-Agent" => hxpush.AppInfo.SLUG + "/" + hxpush.AppInfo.VERSION, "Accept" => "application/json"];
		var url = switch service {
			case "github":
				headers.set("Authorization", 'Bearer $token');
				"https://api.github.com/user";
			case "gitlab":
				headers.set("PRIVATE-TOKEN", token);
				'$base/api/v4/user';
			case "gitea":
				headers.set("Authorization", 'token $token');
				'$base/api/v1/user';
			default: throw "Unknown service";
		}
		var reply = get(url, headers);
		if (reply.status == 401 || reply.status == 403)
			return null;
		if (reply.status != 200)
			throw 'The server answered with status ${reply.status}. Check the address.';
		var user:Dynamic = try haxe.Json.parse(reply.body) catch (e:Dynamic) null;
		var name:Dynamic = user == null ? null : service == "gitlab" ? user.username : user.login;
		if (!Std.isOfType(name, String))
			throw "The server did not answer like that service. Check the address.";
		return name;
	}

	static function request(url:String, headers:Map<String, String>):Reply {
		var http = new haxe.Http(url);
		for (name => value in headers)
			http.addHeader(name, value);
		var status = 0;
		var body = "";
		var error:Null<String> = null;
		http.onStatus = code -> status = code;
		http.onData = data -> body = data;
		http.onError = message -> error = message;
		http.request(false);
		if (status == 0)
			throw 'Could not reach the server: $error';
		return {status: status, body: body};
	}
}
