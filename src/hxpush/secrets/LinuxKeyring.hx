package hxpush.secrets;

/**
	The keyrings found on Linux desktops. The Secret Service (GNOME Keyring, KWallet 6, KeePassXC and others) is reached
	through `secret-tool`, or through Python where `secret-tool` is not installed; older KDE desktops are reached through
	`kwallet-query`. Values always travel on stdin.
**/
class LinuxKeyring {
	static inline var UNAVAILABLE = 3;

	public static function write(service:String, key:String, value:String):Void {
		var problems = [];
		var tools = available();
		for (tool in tools) {
			var result = attempt(tool, "store", service, key, value);
			if (result != null && result.code == 0) {
				for (other in tools)
					if (other != tool)
						attempt(other, "clear", service, key, "");
				return;
			}
			problems.push(problem(tool, result));
		}
		throw failure(problems);
	}

	public static function read(service:String, key:String):String {
		var problems = [];
		for (tool in available()) {
			var result = attempt(tool, "lookup", service, key, "");
			if (result != null && result.code == 0 && StringTools.trim(result.out) != "")
				return result.out;
			problems.push(problem(tool, result));
		}
		throw failure(problems);
	}

	public static function delete(service:String, key:String):Void
		for (tool in available())
			attempt(tool, "clear", service, key, "");

	/** The tools present on this computer, in the order they are tried. **/
	public static function available():Array<String>
		return [for (tool in ["secret-tool", "python3", "kwallet-query"]) if (exists(tool)) tool];

	static function exists(tool:String):Bool
		return try {
			Exec.locate(tool);
			true;
		} catch (e:Dynamic) false;

	static function attempt(tool:String, operation:String, service:String, key:String, value:String):Null<Exec.ExecResult>
		return try switch tool {
			case "secret-tool":
				var names = ["service", service, "account", key];
				switch operation {
					case "store": Exec.run(tool, ["store", '--label=$service $key'].concat(names), value);
					case "lookup": Exec.run(tool, ["lookup"].concat(names));
					default: Exec.run(tool, ["clear"].concat(names));
				}
			case "python3":
				Exec.run(tool, ["-I", "-c", PYTHON, operation, service, key], value);
			default:
				var wallet = kdeWallet();
				switch operation {
					case "store": Exec.run(tool, ["-f", service, "-w", key, wallet], value);
					case "lookup": Exec.run(tool, ["-f", service, "-r", key, wallet]);
					default: Exec.run(tool, ["-f", service, "-w", key, wallet], "\n");
				}
		} catch (e:Dynamic) null;

	static function kdeWallet():String {
		var base = Sys.getEnv("XDG_CONFIG_HOME");
		if (base == null || base == "")
			base = Sys.getEnv("HOME") + "/.config";
		var file = '$base/kwalletrc';
		var pattern = ~/^Default Wallet=(.+)$/m;
		if (sys.FileSystem.exists(file) && pattern.match(sys.io.File.getContent(file)))
			return StringTools.trim(pattern.matched(1));
		return "kdewallet";
	}

	static function problem(tool:String, result:Null<Exec.ExecResult>):String
		return result == null ? '$tool did not start' : result.code == UNAVAILABLE && tool == "python3" ? "Python has no Secret Service module" : '$tool exit ${result.code}';

	static function failure(problems:Array<String>):String
		return "No keyring answered (" + (problems.length == 0 ? "none found" : problems.join(", ")) + "). "
			+ "hxPush keeps logins in your desktop keyring: GNOME Keyring, KWallet or KeePassXC. Unlock it and try again. "
			+ "Where none is reachable, installing secret-tool (libsecret-tools or libsecret) usually helps.";

	static final PYTHON = "
import sys
operation, service, key = sys.argv[1:4]
value = sys.stdin.read()
names = {'service': service, 'account': key}
try:
    import secretstorage
except ImportError:
    secretstorage = None
if secretstorage:
    connection = secretstorage.dbus_init()
    collection = secretstorage.get_default_collection(connection)
    if collection.is_locked():
        collection.unlock()
    if collection.is_locked():
        sys.exit(4)
    items = list(collection.search_items(names))
    if operation == 'store':
        collection.create_item(service + ' ' + key, names, value.encode(), replace=True)
    elif operation == 'lookup':
        if not items:
            sys.exit(1)
        sys.stdout.write(items[0].get_secret().decode())
    else:
        for item in items:
            item.delete()
    sys.exit(0)
try:
    import gi
    gi.require_version('Secret', '1')
    from gi.repository import Secret
except (ImportError, ValueError):
    sys.exit(3)
schema = Secret.Schema.new('org.freedesktop.Secret.Generic', Secret.SchemaFlags.DONT_MATCH_NAME,
    {'service': Secret.SchemaAttributeType.STRING, 'account': Secret.SchemaAttributeType.STRING})
if operation == 'store':
    sys.exit(0 if Secret.password_store_sync(schema, names, Secret.COLLECTION_DEFAULT, service + ' ' + key, value, None) else 1)
if operation == 'lookup':
    found = Secret.password_lookup_sync(schema, names, None)
    if found is None:
        sys.exit(1)
    sys.stdout.write(found)
    sys.exit(0)
Secret.password_clear_sync(schema, names, None)
";
}
