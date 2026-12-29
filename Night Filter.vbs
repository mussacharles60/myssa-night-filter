folder = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File """ & folder & "\night-filter-pro.ps1"""
If WScript.Arguments.Count > 0 Then cmd = cmd & " -Tray"
' 0 = run with the window hidden
CreateObject("WScript.Shell").Run cmd, 0, False