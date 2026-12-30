# Builds "Myssa Night Filter.exe" with the C# compiler that ships with Windows
# App details come from app.json
$meta = Get-Content "$PSScriptRoot\app.json" -Raw -Encoding UTF8 | ConvertFrom-Json
if ($meta.version -notmatch '^\d+\.\d+\.\d+$') { Write-Host "version in app.json must look like 1.2.3"; exit 1 }
$exe = "$($meta.name).exe"

$code = @'
using System.Diagnostics;
using System.IO;
using System.Reflection;

__INFO__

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
# All build output goes to dist\
$app = Join-Path $PSScriptRoot "dist\app"
New-Item -ItemType Directory -Force $app | Out-Null
$src = Join-Path $app "launcher.cs"
$attributes = [ordered]@{
    AssemblyTitle = $meta.name; AssemblyProduct = $meta.name; AssemblyDescription = $meta.description
    AssemblyCompany = $meta.company; AssemblyCopyright = $meta.copyright
    AssemblyVersion = "$($meta.version).0"; AssemblyFileVersion = "$($meta.version).0"
    AssemblyInformationalVersion = $meta.version
}
$lines = foreach ($key in $attributes.Keys) { "[assembly: $key(`"$($attributes[$key])`")]" }
Set-Content $src $code.Replace("__INFO__", ($lines -join "`r`n")) -Encoding UTF8
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
& $csc /nologo /target:winexe "/win32icon:$PSScriptRoot\myssa.ico" "/out:$app\$exe" $src
if ($LASTEXITCODE -ne 0) { Write-Host "Build failed"; exit 1 }
Remove-Item $src
Copy-Item "$PSScriptRoot\night-filter-pro.ps1", "$PSScriptRoot\myssa.ico", "$PSScriptRoot\app.json", "$PSScriptRoot\LICENSE.txt" $app -Force
Write-Host "Built dist\app\$exe (version $($meta.version))"

# Package everything into dist\MyssaNightFilter-Setup.exe with Inno Setup
$iscc = Get-ChildItem "$env:LOCALAPPDATA\Programs\Inno Setup *\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup *\ISCC.exe", "$env:ProgramFiles\Inno Setup *\ISCC.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $iscc) { Write-Host "Inno Setup not found. Install it, then run this again."; exit 1 }
& $iscc.FullName "/DAppName=$($meta.name)" "/DAppVersion=$($meta.version)" "/DCompany=$($meta.company)" "/DWebsite=$($meta.website)" "/DSetupName=$($meta.setupName)" "$PSScriptRoot\installer.iss"
if ($LASTEXITCODE -eq 0) { Write-Host "Setup file is in the dist folder" }
