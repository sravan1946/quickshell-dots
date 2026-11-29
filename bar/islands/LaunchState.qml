pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// What the app launcher (Launchpad.qml, SUPER+A) knows: the apps, how often each was launched
// from it (kept across restarts), and how to run one.
Singleton {
    id: root
    signal launched()    // the bar shows panels/Launched.qml
    property var last: null      // the entry launched last


    readonly property var apps: DesktopEntries.applications.values.filter(e => !e.noDisplay)
    property var counts: ({})    // desktop id → launches (ponytail: never decay; add one if old favourites crowd the top)
    property var icons: ({})     // icon name → its file

    function icon(name) { return icons[name] ? "file://" + icons[name] : Quickshell.iconPath(name, "application-x-executable") }

    // its own systemd unit: a child of the bar would live in the bar's service and die with it
    // on every restart. %f %U … are for files and links handed over; a launch from here has none
    function run(e, a) {
        let cmd = (a ?? e).command.filter(x => !/^%[a-zA-Z]$/.test(x))
        if (e.runInTerminal) cmd = ["kitty", "-e", ...cmd]
        Quickshell.execDetached(["systemd-run", "--user", "--collect", "--quiet", "--slice=app-graphical.slice",
            "-p", "ExitType=cgroup", "--description=" + e.name,
            "--working-directory=" + (e.workingDirectory || Quickshell.env("HOME")), "--", ...cmd])
        last = e
        launched()
        counts[e.id] = (counts[e.id] ?? 0) + 1
        countsChanged()
        countsFile.setText(JSON.stringify(counts))
    }

    FileView {
        id: countsFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell-launch.json"
        printErrors: false
        onLoaded: { try { root.counts = JSON.parse(text()) } catch (e) {} }
    }

    // every icon looked up in one go (Util.findIcon: crisp at 1.5x, unlike the icon provider)
    // whenever the set of apps changes, so nothing waits on it
    onAppsChanged: scanT.restart()
    Timer { id: scanT; interval: 500; onTriggered: scan.running = true }
    Process {
        id: scan
        command: ["sh", "-c", 's=$1; shift; for n; do printf "%s\\t%s\\n" "$n" "$(sh -c "$0" sh "$n" "" "$s")"; done',
            Util.findIcon, "scalable 256x256 128x128 96x96 64x64 48x48",
            ...new Set(root.apps.map(e => e.icon).filter(i => i))]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {}
                for (const l of text.split("\n")) { const [n, f] = l.split("\t"); if (f) out[n] = f }
                root.icons = out
            }
        }
    }
}
