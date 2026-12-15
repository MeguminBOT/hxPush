package hxpush.hosts;

typedef Reply = {
	var status:Int;
	var body:String;
}

/** Requests to git hosts, and signing in to one with a token to show that the token and the address work. **/
class Connection {
	/** One request: a GET, or a POST when there is a body. Replaced by tests only. **/
	public static var send:(url:String, headers:Map<String, String>, ?body:String) -> Reply = request;

	public static function headers(service:String, token:String):Map<String, String> {
		if (~/[\x00-\x20]/.match(token))
			throw "The token contains spaces or line breaks";
		var headers = ["User-Agent" => hxpush.AppInfo.SLUG + "/" + hxpush.AppInfo.VERSION, "Accept" => "application/json"];
		switch service {
			case "github":
				headers.set("Authorization", 'Bearer $token');
				headers.set("Accept", "application/vnd.github+json");
				headers.set("X-GitHub-Api-Version", "2022-11-28");
			case "gitlab":
				headers.set("PRIVATE-TOKEN", token);
			case "gitea":
				headers.set("Authorization", 'token $token');
			default:
				throw "Unknown service";
		}
		return headers;
	}

	/** The account name the token belongs to, or null when the host rejects the token. **/
	public static function account(service:String, address:String, token:String):Null<String> {
		var base = haxe.io.Path.removeTrailingSlashes(address);
		var url = switch service {
			case "github": "https://api.github.com/user";
			case "gitlab": '$base/api/v4/user';
			case "gitea": '$base/api/v1/user';
			default: throw "Unknown service";
		}
		var reply = send(url, headers(service, token));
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

	static function request(url:String, headers:Map<String, String>, ?body:String):Reply {
		var http = new haxe.Http(url);
		http.cnxTimeout = 30;
		for (name => value in headers)
			http.addHeader(name, value);
		if (body != null) {
			http.addHeader("Content-Type", "application/json; charset=utf-8");
			http.setPostData(body);
		}
		var status = 0;
		var error:Null<String> = null;
		http.onStatus = code -> status = code;
		http.onError = message -> error = message;
		http.request(body != null);
		if (status == 0)
			throw 'Could not reach the server: $error';
		var answer = http.responseData;
		return {status: status, body: answer == null ? "" : answer};
	}
}
