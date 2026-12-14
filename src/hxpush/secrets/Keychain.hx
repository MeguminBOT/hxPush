package hxpush.secrets;

/** The OS keychain, driven through the system's own tools. **/
class Keychain {
	public static function write(service:String, key:String, value:String):Void {
		var encoded = haxe.crypto.Base64.encode(haxe.io.Bytes.ofString(value));
		switch Sys.systemName() {
			case "Windows":
				if (encoded.length > 3400)
					throw "The secret is too long for Windows Credential Manager";
				windows("set", service, key, encoded);
			case "Mac":
				var command = 'add-generic-password -U -s ${quote(service)} -a ${quote(key)} -w "$encoded"\n';
				if (command.length >= 4096)
					throw "The secret is too long for the macOS keychain tool";
				check("security", Exec.run("security", ["-i"], command));
			default:
				LinuxKeyring.write(service, key, encoded);
		}
		if (read(service, key) != value)
			throw "The keychain did not keep the value";
	}

	public static function read(service:String, key:String):String {
		var result = switch Sys.systemName() {
			case "Windows": windows("get", service, key, "");
			case "Mac": check("security", Exec.run("security", ["find-generic-password", "-s", service, "-a", key, "-w"]));
			default: LinuxKeyring.read(service, key);
		}
		return haxe.crypto.Base64.decode(StringTools.trim(result)).toString();
	}

	public static function delete(service:String, key:String):Void {
		switch Sys.systemName() {
			case "Windows": windows("delete", service, key, "");
			case "Mac": check("security", Exec.run("security", ["delete-generic-password", "-s", service, "-a", key]));
			default: LinuxKeyring.delete(service, key);
		}
	}

	static function quote(s:String):String {
		if (s.indexOf("\n") >= 0 || s.indexOf("\r") >= 0)
			throw "Keychain names cannot contain line breaks";
		return '"' + StringTools.replace(StringTools.replace(s, "\\", "\\\\"), '"', '\\"') + '"';
	}

	static function check(tool:String, result:Exec.ExecResult):String {
		if (result.code != 0)
			throw 'The OS keychain is not available or refused the request ($tool exit ${result.code}). '
				+ "Unlock it and try again. " + Redact.scrub(result.err);
		return result.out;
	}

	static function windows(operation:String, service:String, key:String, value:String):String {
		var target = '$service/$key';
		if (target.indexOf("\n") >= 0 || target.indexOf("\r") >= 0)
			throw "Keychain names cannot contain line breaks";
		return check("powershell",
			Exec.run("powershell", ["-NoProfile", "-NonInteractive", "-Command", WINDOWS_SCRIPT], '$operation\n$target\n$value\n'));
	}

	static final WINDOWS_SCRIPT = "
$ErrorActionPreference = 'Stop'
$operation = [Console]::In.ReadLine()
$target = [Console]::In.ReadLine()
$value = [Console]::In.ReadLine()
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class NativeCredential {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  struct Credential {
    public int Flags; public int Type; public string TargetName; public string Comment; public long LastWritten;
    public int BlobSize; public IntPtr Blob; public int Persist; public int AttributeCount; public IntPtr Attributes;
    public string TargetAlias; public string UserName;
  }
  [DllImport(\"advapi32.dll\", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern bool CredWriteW(ref Credential credential, int flags);
  [DllImport(\"advapi32.dll\", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern bool CredReadW(string target, int type, int flags, out IntPtr credential);
  [DllImport(\"advapi32.dll\", CharSet = CharSet.Unicode, SetLastError = true)]
  static extern bool CredDeleteW(string target, int type, int flags);
  [DllImport(\"advapi32.dll\")]
  static extern void CredFree(IntPtr buffer);

  public static void Write(string target, byte[] blob) {
    var credential = new Credential { Type = 1, TargetName = target, Persist = 2, UserName = target };
    credential.BlobSize = blob.Length;
    credential.Blob = Marshal.AllocHGlobal(blob.Length);
    try {
      Marshal.Copy(blob, 0, credential.Blob, blob.Length);
      if (!CredWriteW(ref credential, 0)) throw new Win32Exception();
    } finally { Marshal.FreeHGlobal(credential.Blob); }
  }

  public static byte[] Read(string target) {
    IntPtr pointer;
    if (!CredReadW(target, 1, 0, out pointer)) throw new Win32Exception();
    try {
      var credential = (Credential)Marshal.PtrToStructure(pointer, typeof(Credential));
      var blob = new byte[credential.BlobSize];
      Marshal.Copy(credential.Blob, blob, 0, credential.BlobSize);
      return blob;
    } finally { CredFree(pointer); }
  }

  public static void Delete(string target) {
    if (!CredDeleteW(target, 1, 0)) throw new Win32Exception();
  }
}
'@
if ($operation -eq 'set') { [NativeCredential]::Write($target, [Text.Encoding]::ASCII.GetBytes($value)) }
elseif ($operation -eq 'get') { [Console]::Out.Write([Text.Encoding]::ASCII.GetString([NativeCredential]::Read($target))) }
else { [NativeCredential]::Delete($target) }
";
}
