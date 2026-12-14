package hxpush.secrets;

enum abstract CheckResult(String) from String to String {
	var Verified = "Verified";
	var Available = "Available";
	var NotSetUp = "NotSetUp";
	var Refused = "Refused";
}

typedef CheckStatus = {
	var os:String;
	var method:String;
	var available:Bool;
	var detail:String;
}

/** Asks the operating system to confirm that the person at the computer is its user. **/
class UserCheck {
	/** Runs one of "check" or "verify". Replaced by tests only. **/
	public static var backend:(operation:String, reason:String) -> CheckResult = ask;

	public static function method():String
		return switch Sys.systemName() {
			case "Windows": "Windows Hello";
			case "Mac": "Touch ID or your password";
			case "Linux": fingerprint() ? "your fingerprint (fprintd)" : "your system password (polkit)";
			default: "no supported method";
		}

	/** Why nothing can be asked on this computer. **/
	public static function missing():String
		return switch Sys.systemName() {
			case "Mac" if (!Exec.hasSwift()):
				"Touch ID is reached through swift, which comes with the Xcode Command Line Tools (xcode-select --install). They are not installed, so hxPush cannot ask.";
			case "Linux":
				"No enrolled fingerprint (fprintd), and no desktop session with polkit to ask for your password.";
			case "Windows":
				"Windows Hello (PIN, fingerprint or face) is not set up for this account.";
			case "Mac":
				"Touch ID or a login password is not available for this account.";
			default:
				'${method()} is not available here.';
		}

	public static function status():CheckStatus {
		var result = backend("check", "");
		return {
			os: Sys.systemName() == "Mac" ? "macOS" : Sys.systemName(),
			method: method(),
			available: result == Available,
			detail: switch result {
				case Available: 'Sensitive actions can be confirmed with ${method()}.';
				case NotSetUp: missing() + " Sensitive actions run without asking.";
				default: 'The system could not be asked, so sensitive actions are refused.';
			}
		};
	}

	public static function require(reason:String):Void {
		switch backend("check", "") {
			case NotSetUp:
				return;
			case Available:
			default:
				throw "Your system could not be asked to confirm it is you. Nothing was changed.";
		}
		if (backend("verify", reason) != Verified)
			throw "Not confirmed. Nothing was changed.";
	}

	static function ask(operation:String, reason:String):CheckResult {
		reason = ~/[\r\n"]+/g.replace(reason, " ");
		return try {
			switch Sys.systemName() {
				case "Windows": answer(Exec.run("powershell", ["-NoProfile", "-NonInteractive", "-Command", WINDOWS],
					'$operation\n$reason\n'));
				case "Mac": Exec.hasSwift() ? answer(Exec.run("swift", ["-", operation, reason], MAC)) : NotSetUp;
				case "Linux": linux(operation);
				default: NotSetUp;
			}
		} catch (e:Dynamic) Refused;
	}

	static function answer(result:Exec.ExecResult):CheckResult
		return result.code == 0 ? StringTools.trim(result.out) : Refused;

	/** A fingerprint where one is enrolled, otherwise polkit, which needs a desktop session to show its dialog. **/
	static function linux(operation:String):CheckResult {
		if (fingerprint()) {
			if (operation == "check")
				return Available;
			var result = Exec.run(FPRINTD + "-verify", []);
			return result.code == 0 && result.out.indexOf("verify-match (done)") >= 0 ? Verified : Refused;
		}
		var polkit = [for (tool in ["/usr/bin/pkexec", "/usr/bin/run0"]) if (sys.FileSystem.exists(tool)) tool][0];
		if (polkit == null || !desktop())
			return NotSetUp;
		if (operation == "check")
			return Available;
		return Exec.run(polkit, ["/bin/true"]).code == 0 ? Verified : Refused;
	}

	static inline var FPRINTD = "/usr/bin/fprintd";

	static function fingerprint():Bool {
		if (Sys.systemName() != "Linux" || !sys.FileSystem.exists(FPRINTD + "-verify") || !sys.FileSystem.exists(FPRINTD + "-list"))
			return false;
		return try {
			var user = StringTools.trim(Exec.run("/usr/bin/id", ["-un"]).out);
			var listed = Exec.run(FPRINTD + "-list", [user]);
			listed.code == 0 && ~/^\s*-\s*#\d+:/m.match(listed.out);
		} catch (e:Dynamic) false;
	}

	static function desktop():Bool {
		var display = Sys.getEnv("DISPLAY"), wayland = Sys.getEnv("WAYLAND_DISPLAY");
		return (display != null && display != "") || (wayland != null && wayland != "");
	}

	static final MAC = "
import Foundation
import LocalAuthentication

let operation = CommandLine.arguments[1]
let context = LAContext()
var problem: NSError?
if !context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) {
  print(\"NotSetUp\")
  exit(0)
}
if operation == \"check\" {
  print(\"Available\")
  exit(0)
}
let done = DispatchSemaphore(value: 0)
var confirmed = false
context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: CommandLine.arguments[2]) { success, _ in
  confirmed = success
  done.signal()
}
done.wait()
print(confirmed ? \"Verified\" : \"Refused\")
";

	static final WINDOWS = "
$ErrorActionPreference = 'Stop'
$operation = [Console]::In.ReadLine()
$reason = [Console]::In.ReadLine()
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Security.Credentials.UI.UserConsentVerifier, Windows.Security.Credentials.UI, ContentType = WindowsRuntime]
[void][Windows.Foundation.IAsyncOperation`1, Windows.Foundation, ContentType = WindowsRuntime]
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 2 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' -and $_.GetParameters()[1].ParameterType.Name -eq 'CancellationToken' } | Select-Object -First 1
function Wait-Operation($asyncOperation, $type, $milliseconds) {
  $source = New-Object System.Threading.CancellationTokenSource($milliseconds)
  $task = $asTask.MakeGenericMethod($type).Invoke($null, @($asyncOperation, $source.Token))
  return $task.GetAwaiter().GetResult()
}
$availability = Wait-Operation ([Windows.Security.Credentials.UI.UserConsentVerifier]::CheckAvailabilityAsync()) ([Windows.Security.Credentials.UI.UserConsentVerifierAvailability]) 15000
if ('DeviceNotPresent', 'NotConfiguredForUser', 'DisabledByPolicy' -contains \"$availability\") { 'NotSetUp'; exit }
if (\"$availability\" -ne 'Available') { 'Refused'; exit }
if ($operation -eq 'check') { 'Available'; exit }
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.WindowsRuntime;
[ComImport, Guid(\"39E050C3-4E74-441A-8DC0-B81104DF949C\"), InterfaceType(ComInterfaceType.InterfaceIsIInspectable)]
public interface IUserConsentVerifierInterop {
  [return: MarshalAs(UnmanagedType.IInspectable)]
  object RequestVerificationForWindowAsync(IntPtr window, [MarshalAs(UnmanagedType.HString)] string message, [In] ref Guid riid);
}
public static class ConsentPrompt {
  [DllImport(\"user32.dll\")]
  static extern IntPtr GetForegroundWindow();
  public static object Show(Type verifier, string message, Guid riid) {
    var factory = (IUserConsentVerifierInterop)WindowsRuntimeMarshal.GetActivationFactory(verifier);
    return factory.RequestVerificationForWindowAsync(GetForegroundWindow(), message, ref riid);
  }
}
'@
$resultType = [Windows.Security.Credentials.UI.UserConsentVerificationResult]
$riid = [Windows.Foundation.IAsyncOperation`1].MakeGenericType($resultType).GUID
$prompt = [ConsentPrompt]::Show([Windows.Security.Credentials.UI.UserConsentVerifier], $reason, $riid)
if (\"$(Wait-Operation $prompt $resultType 120000)\" -eq 'Verified') { 'Verified' } else { 'Refused' }
";
}
