#Requires AutoHotkey v2.0
#SingleInstance Force
#UseHook

KeyHistory 0

; App names are data. Never evaluate or launch anything from the list.
ReadApps(path) {
    apps := Map()
    apps.CaseSense := false
    lines := StrSplit(FileRead(path, "UTF-8"), "`n", "`r")
    if lines[1] = "; Pruva shortcuts v1" {
        for name in lines
            if RegExMatch(name, "i)^.+\.exe$")
                apps[name] := true
    }
    return apps
}

Matches(apps, exe, cls) {
    return apps.Has(exe) && (exe != "explorer.exe" || cls = "CabinetWClass")
}

EnabledHere(apps) {
    try {
        id := WinExist("A")
        if !id || !Matches(apps, WinGetProcessName(id), WinGetClass(id))
            return false
        ; Use the client area so a maximized window's resize border does not count.
        WinGetClientPos &x, &y, &w, &h, id
        loop MonitorGetCount() {
            MonitorGet A_Index, &l, &t, &r, &b
            if x <= l && y <= t && x + w >= r && y + h >= b
                return false
        }
        return true
    } catch {
        return false
    }
}

apps := ReadApps(A_ScriptDir "\apps.txt")
if A_Args.Length && A_Args[1] = "--check" {
    if !Matches(apps, "EPICGAMESLAUNCHER.exe", "Tauri Window") || !Matches(apps, "explorer.exe", "CabinetWClass")
        ExitApp 21
    if Matches(apps, "explorer.exe", "Shell_TrayWnd") || Matches(apps, "game.exe", "Tauri Window")
        ExitApp 22
    ExitApp 0
}
if !apps.Count
    ExitApp
A_IconTip := "Pruva | Win+C, V, X, A"

#HotIf EnabledHere(apps)
#c::Send "^c"
#v::Send "^v"
#x::Send "^x"
#a::Send "^a"
#HotIf
