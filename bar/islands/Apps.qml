pragma Singleton
import QtQuick
import Quickshell

// Names and ids for Hyprland windows: the desktop entry's name ("Brave", not
// "brave-browser"), else the app id.
Singleton {
    function id(t) { return t?.wayland?.appId || t?.lastIpcObject?.class || "" }
    function entry(appId) { return appId ? DesktopEntries.heuristicLookup(appId) ?? DesktopEntries.heuristicLookup(appId.toLowerCase()) : null }
    function name(t) {
        const a = id(t)
        const n = entry(a)?.name ?? a
        return n.length > 18 ? n.split(" ")[0] : n
    }
    // the part of a window's title that says what's in it, without the app's own name:
    // "LiteLLM Dashboard - Brave" -> "LiteLLM Dashboard", "• Discord | #general | x" -> "#general"
    function crumb(t) {
        const app = name(t).toLowerCase(), cls = id(t).toLowerCase()
        const parts = (t?.title ?? "").split(/\s+[|—–-]\s+/).map(s => s.replace(/^[•✳*]\s*/, "").trim())
            .filter(s => s && !s.toLowerCase().includes(app) && !(cls && s.toLowerCase().includes(cls)) && s.toLowerCase() !== "discord")
        return parts.find(s => /^[#@~\/]/.test(s)) ?? parts[0] ?? ""
    }
    // icon themes name files in lower case ("Termius" -> termius.svg)
    function icon(appId) { return entry(appId)?.icon || appId.toLowerCase() }
}
