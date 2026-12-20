@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "net=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319"
if not exist "%net%\csc.exe" (
    echo Windows .NET Framework 4.8 x64 compiler is required.
    popd
    exit /b 1
)
if not exist bin mkdir bin
set "target=/target:winexe /out:bin\DesktopPanel.exe"
if /i "%~1"=="test" set "target=/target:exe /out:bin\PanelTests.exe /main:DesktopPanel.PanelTests tests\PanelTests.cs"
"%net%\csc.exe" /nologo /noconfig /warnaserror /optimize+ /platform:x64 /codepage:65001 %target% ^
  /lib:"%net%","%net%\WPF" /r:System.dll,System.Core.dll,System.Xml.dll,System.Xaml.dll,System.Web.Extensions.dll ^
  /r:WindowsBase.dll,PresentationCore.dll,PresentationFramework.dll ^
  /win32manifest:src\app.manifest /resource:themes\Graphite.xaml,Graphite.xaml src\*.cs
set "result=%errorlevel%"
popd
exit /b %result%
