using System;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using Windows.Foundation;
using Windows.Security.Credentials;
using Windows.Security.Cryptography;
using Windows.Security.Cryptography.Core;

[assembly: AssemblyTitle("hxPush Windows Hello helper")]
[assembly: AssemblyProduct("hxPush")]
[assembly: AssemblyCompany("MeguminBOT")]
[assembly: AssemblyVersion("0.0.1.0")]

static class HelloVault
{
    const string KeyName = "hxPush";

    static T Wait<T>(IAsyncOperation<T> operation)
    {
        for (int waited = 0; operation.Status == AsyncStatus.Started; waited += 50)
        {
            if (waited >= 120000)
                throw new TimeoutException();
            Thread.Sleep(50);
        }
        return operation.GetResults();
    }

    static int Main()
    {
        try
        {
            string operation = Console.In.ReadLine();
            string payload = Console.In.ReadLine();
            if (!new[] { "check", "seal", "open", "sign", "verify" }.Contains(operation))
                return 2;
            if (!Wait(KeyCredentialManager.IsSupportedAsync()))
            {
                Console.WriteLine("UNSUPPORTED");
                return 0;
            }
            string result;
            switch (operation)
            {
                case "check": result = "supported"; break;
                case "seal": result = Seal(Convert.FromBase64String(payload)); break;
                case "open": result = Open(payload); break;
                case "sign": result = Convert.ToBase64String(Sign(Convert.FromBase64String(payload), true)); break;
                default: result = Verify(payload) ? "valid" : "invalid"; break;
            }
            Console.WriteLine("OK");
            Console.WriteLine(result);
            return 0;
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error.GetType().Name);
            return 1;
        }
    }

    static string Seal(byte[] plain)
    {
        var challenge = new byte[32];
        using (var random = RandomNumberGenerator.Create())
            random.GetBytes(challenge);
        byte[] signature = Sign(challenge, true);
        using (var aes = Aes.Create())
        {
            aes.Key = Derive(signature, "hxpush encrypt");
            aes.GenerateIV();
            byte[] data;
            using (var encryptor = aes.CreateEncryptor())
                data = encryptor.TransformFinalBlock(plain, 0, plain.Length);
            byte[] tag = Tag(signature, challenge, aes.IV, data);
            return string.Join(".", new[] { challenge, aes.IV, data, tag }.Select(Convert.ToBase64String));
        }
    }

    static string Open(string payload)
    {
        byte[][] parts = payload.Split('.').Select(Convert.FromBase64String).ToArray();
        if (parts.Length != 4)
            throw new FormatException();
        byte[] signature = Sign(parts[0], false);
        byte[] expected = Tag(signature, parts[0], parts[1], parts[2]);
        int difference = expected.Length ^ parts[3].Length;
        for (int i = 0; i < expected.Length && i < parts[3].Length; i++)
            difference |= expected[i] ^ parts[3][i];
        if (difference != 0)
            throw new CryptographicException();
        using (var aes = Aes.Create())
        {
            aes.Key = Derive(signature, "hxpush encrypt");
            aes.IV = parts[1];
            using (var decryptor = aes.CreateDecryptor())
                return Convert.ToBase64String(decryptor.TransformFinalBlock(parts[2], 0, parts[2].Length));
        }
    }

    [DllImport("user32.dll")]
    static extern IntPtr GetForegroundWindow();

    [DllImport("Windows.UI.dll")]
    static extern int GetWindowIdFromWindow(IntPtr window, out Windows.UI.WindowId id);

    /// The window the person is looking at, so the prompt opens in front of it.
    static bool Foreground(out Windows.UI.WindowId id)
    {
        id = default(Windows.UI.WindowId);
        try
        {
            IntPtr window = GetForegroundWindow();
            return window != IntPtr.Zero && GetWindowIdFromWindow(window, out id) == 0;
        }
        catch (Exception)
        {
            return false;
        }
    }

    static KeyCredentialRetrievalResult Create()
    {
        Windows.UI.WindowId window;
        if (Foreground(out window))
            try
            {
                return Wait(KeyCredentialManager.RequestCreateForWindowAsync(window, KeyName, KeyCredentialCreationOption.FailIfExists));
            }
            catch (InvalidCastException) { }
            catch (MissingMethodException) { }
            catch (TypeLoadException) { }
        return Wait(KeyCredentialManager.RequestCreateAsync(KeyName, KeyCredentialCreationOption.FailIfExists));
    }

    static KeyCredentialOperationResult RequestSign(KeyCredential credential, byte[] challenge)
    {
        var data = CryptographicBuffer.CreateFromByteArray(challenge);
        Windows.UI.WindowId window;
        if (Foreground(out window))
            try
            {
                return Wait(credential.RequestSignForWindowAsync(window, data));
            }
            catch (InvalidCastException) { }
            catch (MissingMethodException) { }
            catch (TypeLoadException) { }
        return Wait(credential.RequestSignAsync(data));
    }

    static byte[] Sign(byte[] challenge, bool create)
    {
        KeyCredentialRetrievalResult key = Wait(KeyCredentialManager.OpenAsync(KeyName));
        if (key.Status == KeyCredentialStatus.NotFound && create)
            key = Create();
        if (key.Status != KeyCredentialStatus.Success)
            throw new UnauthorizedAccessException();
        KeyCredentialOperationResult signed = RequestSign(key.Credential, challenge);
        if (signed.Status != KeyCredentialStatus.Success)
            throw new UnauthorizedAccessException();
        byte[] signature;
        CryptographicBuffer.CopyToByteArray(signed.Result, out signature);
        return signature;
    }

    static bool Verify(string payload)
    {
        string[] parts = payload.Split('.');
        if (parts.Length != 2)
            throw new FormatException();
        KeyCredentialRetrievalResult key = Wait(KeyCredentialManager.OpenAsync(KeyName));
        if (key.Status != KeyCredentialStatus.Success)
            return false;
        var provider = AsymmetricKeyAlgorithmProvider.OpenAlgorithm(AsymmetricAlgorithmNames.RsaSignPkcs1Sha256);
        CryptographicKey publicKey = provider.ImportPublicKey(key.Credential.RetrievePublicKey());
        return CryptographicEngine.VerifySignature(publicKey,
            CryptographicBuffer.CreateFromByteArray(Convert.FromBase64String(parts[0])),
            CryptographicBuffer.CreateFromByteArray(Convert.FromBase64String(parts[1])));
    }

    static byte[] Derive(byte[] signature, string purpose)
    {
        using (var hmac = new HMACSHA256(signature))
            return hmac.ComputeHash(Encoding.UTF8.GetBytes(purpose));
    }

    static byte[] Tag(byte[] signature, byte[] challenge, byte[] iv, byte[] data)
    {
        using (var hmac = new HMACSHA256(Derive(signature, "hxpush authenticate")))
            return hmac.ComputeHash(challenge.Concat(iv).Concat(data).ToArray());
    }
}
