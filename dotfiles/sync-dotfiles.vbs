Set WshShell = CreateObject("WScript.Shell")
command = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""D:\Scripts\Tool-box\dotfiles\sync-dotfiles.ps1"""
WshShell.Run command, 0, False
