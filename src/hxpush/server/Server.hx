package hxpush.server;

import sys.net.Host;
import sys.net.Socket;

typedef Request = {
	var method:String;
	var path:String;
	var headers:Map<String, String>;
	var body:String;
}

typedef Response = {
	var status:Int;
	var contentType:String;
	var body:String;
}

/** Local-only HTTP server for the UI. **/
class Server {
	public final token:String;
	public final launchCode:String;
	public var port(default, null):Int = 0;

	var listener:Socket;
	var api:Api;
	final files = new Map<String, String>();
	var launchUsed = false;
	var launchUntil = 0.;
	var open = 0;
	var busy = 0;
	var lastSeen = 0.;
	final lock = new sys.thread.Mutex();

	static inline var IDLE_MINUTES = AppInfo.IDLE_MINUTES;

	static inline var MAX_BODY = 2000000;
	static inline var MAX_LINE = 8192;
	static inline var MAX_HEADERS = 64;
	static inline var MAX_CLIENTS = 64;
	static inline var REQUEST_SECONDS = 10;
	static inline var LAUNCH_SECONDS = 120;

	public function new(token:String, launchCode:String, api:Api) {
		this.token = token;
		this.launchCode = launchCode;
		this.api = api;
	}

	/**
		Binds and then serves (blocks). Call `onReady` once the port is known. With `onIdle`, the server stops once the
		window has been out of focus and nothing has run for IDLE_MINUTES: `onIdle` runs, then the process exits.
	**/
	public function serve(onReady:Int->Void, ?onIdle:Void->Void):Void {
		listener = new Socket();
		listener.bind(new Host("127.0.0.1"), 0);
		listener.listen(16);
		port = listener.host().port;
		launchUntil = Sys.time() + LAUNCH_SECONDS;
		lastSeen = Sys.time();
		onReady(port);
		if (onIdle != null)
			sys.thread.Thread.create(() -> {
				while (!idle())
					Sys.sleep(5);
				onIdle();
				Sys.exit(0);
			});
		while (true) {
			var client = listener.accept();
			lock.acquire();
			var full = open >= MAX_CLIENTS;
			if (!full)
				open++;
			lock.release();
			if (full) {
				try
					client.close()
				catch (e:Dynamic) {}
				continue;
			}
			sys.thread.Thread.create(() -> {
				handle(client);
				lock.acquire();
				open--;
				lock.release();
			});
		}
	}

	function handle(c:Socket):Void {
		try {
			c.setTimeout(10);
			var req = readRequest(c);
			var res = req == null ? text(400, "bad request") : route(req);
			c.output.writeString('HTTP/1.1 ${res.status} ${reason(res.status)}\r\n'
				+ 'Content-Type: ${res.contentType}\r\nContent-Length: ${haxe.io.Bytes.ofString(res.body).length}\r\n'
				+ 'Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nReferrer-Policy: no-referrer\r\n'
				+ "Content-Security-Policy: default-src 'self'; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n"
				+ 'Cross-Origin-Opener-Policy: same-origin\r\nCross-Origin-Resource-Policy: same-origin\r\n'
				+ 'Connection: close\r\n\r\n' + res.body);
			c.output.flush();
		} catch (e:Dynamic) {}
		try
			c.close()
		catch (e:Dynamic) {}
	}

	function readRequest(c:Socket):Null<Request> {
		var deadline = Sys.time() + REQUEST_SECONDS;
		var first = StringTools.trim(readLine(c.input, deadline)).split(" ");
		if (first.length < 2)
			return null;
		var headers = new Map<String, String>();
		var count = 0;
		while (true) {
			var line = StringTools.trim(readLine(c.input, deadline));
			if (line == "")
				break;
			if (++count > MAX_HEADERS)
				return null;
			var i = line.indexOf(":");
			if (i > 0)
				headers.set(line.substr(0, i).toLowerCase(), StringTools.trim(line.substr(i + 1)));
		}
		var len = headers.exists("content-length") ? Std.parseInt(headers.get("content-length")) : 0;
		if (len == null || len < 0 || len > MAX_BODY)
			return null;
		var body = haxe.io.Bytes.alloc(len);
		var got = 0;
		while (got < len) {
			if (Sys.time() > deadline)
				return null;
			got += c.input.readBytes(body, got, len - got < 65536 ? len - got : 65536);
		}
		return {method: first[0], path: first[1], headers: headers, body: body.toString()};
	}

	static function readLine(input:haxe.io.Input, deadline:Float):String {
		var line = new haxe.io.BytesBuffer();
		var length = 0;
		while (true) {
			var byte = input.readByte();
			if (byte == 10)
				break;
			if (++length > MAX_LINE || Sys.time() > deadline)
				throw "request too large or too slow";
			line.addByte(byte);
		}
		return line.getBytes().toString();
	}

	/** Trades the code from the launch link for the session token, once. **/
	function session(req:Request):Response {
		lock.acquire();
		var ok = req.method == "POST" && !launchUsed && Sys.time() < launchUntil
			&& constantTimeEquals(req.headers.get("x-launch-code"), launchCode);
		if (ok)
			launchUsed = true;
		lock.release();
		if (ok)
			activity(0);
		if (!ok)
			return text(401, "This link was already used or has expired. Start hxPush again to open a new window.");
		return {status: 200, contentType: "application/json; charset=utf-8", body: haxe.Json.stringify({token: token})};
	}

	function route(req:Request):Response {
		var host = req.headers.get("host");
		if (host != '127.0.0.1:$port' && host != 'localhost:$port')
			return text(403, "forbidden host");
		if (req.path == "/api/session")
			return session(req);
		if (StringTools.startsWith(req.path, "/api/")) {
			if (!constantTimeEquals(req.headers.get("x-session-token"), token))
				return text(401, "unauthorized");
			if (req.path == "/api/alive") {
				activity(0);
				return {status: 200, contentType: "application/json; charset=utf-8", body: "{}"};
			}
			activity(1);
			var response = api.handle(req);
			activity(-1);
			return response;
		}
		return serveStatic(req.path);
	}

	/** Notes that the window is in use. `change` counts actions that are still running. **/
	function activity(change:Int):Void {
		lock.acquire();
		busy += change;
		lastSeen = Sys.time();
		lock.release();
	}

	/** True once nothing is running and the window has not been used for IDLE_MINUTES. **/
	public function idle():Bool {
		lock.acquire();
		var result = busy == 0 && Sys.time() - lastSeen > IDLE_MINUTES * 60;
		lock.release();
		return result;
	}

	function serveStatic(path:String):Response {
		var path = path.split("?")[0];
		var file = switch path {
			case "/", "/index.html": {name: "index.html", type: "text/html"};
			case "/theme.css": {name: "theme.css", type: "text/css"};
			case "/dist/ui.js": {name: "dist/ui.js", type: "text/javascript"};
			default: null;
		}
		if (file == null)
			return text(404, "not found");
		var name = 'ui/${file.name}';
		lock.acquire();
		var body = files.get(name);
		lock.release();
		if (body == null) {
			try
				body = hxpush.core.Integrity.read(name).toString()
			catch (e:String)
				return text(500, e);
			lock.acquire();
			files.set(name, body);
			lock.release();
		}
		return {status: 200, contentType: file.type + "; charset=utf-8", body: body};
	}

	static function constantTimeEquals(a:Null<String>, b:String):Bool {
		if (a == null || a.length != b.length)
			return false;
		var diff = 0;
		for (i in 0...a.length)
			diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
		return diff == 0;
	}

	static function text(status:Int, body:String):Response
		return {status: status, contentType: "text/plain; charset=utf-8", body: body};

	static function reason(status:Int):String
		return switch status {
			case 200: "OK";
			case 400: "Bad Request";
			case 401: "Unauthorized";
			case 403: "Forbidden";
			case 404: "Not Found";
			case 501: "Not Implemented";
			default: "Error";
		}
}

class Token {
	public static function generate():String
		return hxpush.secrets.SecureRandom.bytes(16).toHex();
}

class Browser {
	public static function open(url:String):Void {
		switch Sys.systemName() {
			case "Windows": Sys.command(hxpush.secrets.Exec.locate("cmd"), ["/c", "start", "", url]);
			case "Mac": Sys.command("/usr/bin/open", [url]);
			default: Sys.command(hxpush.secrets.Exec.locate("xdg-open"), [url]);
		}
	}
}
