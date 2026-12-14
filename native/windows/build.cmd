@echo off
rem Builds bin\hxpush-hello.exe with the C# compiler that ships with Windows.
set NET=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319
set META=%WINDIR%\System32\WinMetadata
if not exist "%~dp0..\..\bin" mkdir "%~dp0..\..\bin"
"%NET%\csc.exe" /nologo /target:exe /optimize+ /out:"%~dp0..\..\bin\hxpush-hello.exe" /r:"%NET%\System.Runtime.dll" /r:"%META%\Windows.Foundation.winmd" /r:"%META%\Windows.Security.winmd" /r:"%META%\Windows.Storage.winmd" /r:"%META%\Windows.UI.winmd" "%~dp0HelloVault.cs"
