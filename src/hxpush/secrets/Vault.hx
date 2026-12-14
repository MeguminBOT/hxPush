package hxpush.secrets;

/** Extra protection for stored secrets, where the system offers it. **/
class Vault {
	static inline var PREFIX = "hxv1:";

	public static var backend:(operation:String, value:String) -> Null<String> = system;

	/** True where logins can be encrypted without asking more than the usual confirmation. **/
	public static function available():Bool
		return Sys.systemName() == "Windows" && Signer.status() == Supported;

	public static function isSealed(stored:String):Bool
		return StringTools.startsWith(stored, PREFIX);

	public static function seal(value:String):Null<String> {
		var sealed = backend("seal", value);
		return sealed == null ? null : PREFIX + sealed;
	}

	public static function open(stored:String):String {
		var value = backend("open", stored.substr(PREFIX.length));
		if (value == null)
			throw "This computer can no longer unlock the stored secret. Connect the account again.";
		return value;
	}

	static function system(operation:String, value:String):Null<String> {
		var input = haxe.crypto.Base64.encode(haxe.io.Bytes.ofString(value));
		if (operation == "open")
			input = value;
		var result = switch Sys.systemName() {
			case "Windows": Helper.run(operation, input);
			case "Mac": Exec.hasSwift() ? mac(operation, input) : null;
			default: null;
		}
		if (result == null)
			return null;
		var output = Helper.answer(result,
			operation == "open" ? "Not unlocked. Connect the account again if this keeps happening." : "Not confirmed. Nothing was changed.");
		if (output == null)
			return null;
		return operation == "open" ? haxe.crypto.Base64.decode(output).toString() : output;
	}

	static function mac(operation:String, input:String):Exec.ExecResult {
		var folder = hxpush.core.Config.Paths.ensureConfigDir();
		var file = '$folder/vault-${SecureRandom.bytes(8).toHex()}.swift';
		sys.io.File.saveContent(file, MAC);
		try {
			var result = Exec.run("swift", [file, operation], input + "\n");
			sys.FileSystem.deleteFile(file);
			return result;
		} catch (e:Dynamic) {
			sys.FileSystem.deleteFile(file);
			throw e;
		}
	}

	static final MAC = "
import CryptoKit
import Foundation
import LocalAuthentication
import Security

let operation = CommandLine.arguments[1]
let input = readLine() ?? \"\"
if !SecureEnclave.isAvailable {
  print(\"UNSUPPORTED\")
  exit(0)
}
func symmetric(_ secret: SharedSecret) -> SymmetricKey {
  secret.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data(\"hxpush\".utf8), outputByteCount: 32)
}
if operation == \"seal\" {
  let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .userPresence], nil)!
  let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
  let once = P256.KeyAgreement.PrivateKey()
  let box = try AES.GCM.seal(Data(base64Encoded: input)!, using: symmetric(once.sharedSecretFromKeyAgreement(with: key.publicKey)))
  print(\"OK\")
  print([key.dataRepresentation, once.publicKey.x963Representation, box.combined!].map { $0.base64EncodedString() }.joined(separator: \".\"))
} else {
  let parts = input.split(separator: \".\").map { Data(base64Encoded: String($0))! }
  let context = LAContext()
  context.localizedReason = \"unlock a stored hxPush login\"
  let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: parts[0], authenticationContext: context)
  let other = try P256.KeyAgreement.PublicKey(x963Representation: parts[1])
  let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: parts[2]), using: symmetric(key.sharedSecretFromKeyAgreement(with: other)))
  print(\"OK\")
  print(plain.base64EncodedString())
}
";
}
