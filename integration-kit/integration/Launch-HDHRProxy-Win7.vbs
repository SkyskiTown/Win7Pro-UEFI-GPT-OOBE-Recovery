' Win7: start only after OOBE has finished; never in Audit Mode.
' Task Scheduler may launch this script on any administrator logon.
On Error Resume Next
Set sh = CreateObject("WScript.Shell")
state = sh.RegRead("HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Setup\State\ImageState")
If Err.Number <> 0 Then WScript.Quit 2
If UCase(CStr(state)) <> "IMAGE_STATE_COMPLETE" Then WScript.Quit 0
If Not CreateObject("Scripting.FileSystemObject").FileExists("C:\HDHRProxy\.win7-unified-installed") Then WScript.Quit 3
If Not CreateObject("Scripting.FileSystemObject").FileExists("C:\Program Files\Python38\pythonw.exe") Then WScript.Quit 4
sh.CurrentDirectory = "C:\HDHRProxy"
' Unified runtime owns the proxy and only starts EPG after readiness checks.
sh.Run """C:\Program Files\Python38\pythonw.exe"" ""C:\HDHRProxy\unified_runtime.py""", 0, False