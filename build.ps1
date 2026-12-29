# Builds "Myssa Night Filter.exe" with the C# compiler that ships with Windows
$code = @'
using System.Diagnostics;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("Myssa Night Filter")]
[assembly: AssemblyProduct("Myssa Night Filter")]
[assembly: AssemblyCompany("Myssa Technologies Company Ltd")]
[assembly: AssemblyCopyright("Myssa Tech")]
[assembly: AssemblyVersion("1.0.0.0")]

class Launcher {
    static void Main(string[] args) {
        string dir = System.AppDomain.CurrentDomain.BaseDirectory;
        string script = Path.Combine(dir, "night-filter-pro.ps1");
        var info = new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -File \"" + script + "\"" + (args.Length > 0 ? " -Tray" : ""));
        info.UseShellExecute = false;
        info.CreateNoWindow = true;
        Process.Start(info);
    }
}
'@
$src = Join-Path $PSScriptRoot "launcher.cs"
Set-Content $src $code
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
& $csc /nologo /target:winexe "/win32icon:$PSScriptRoot\myssa.ico" "/out:$PSScriptRoot\Myssa Night Filter.exe" $src
if ($LASTEXITCODE -eq 0) { Remove-Item $src; Write-Host "Built Myssa Night Filter.exe" }