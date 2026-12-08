pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Every copy, whoever made it: what kind (t text, i image, s a password manager's, o other) and
// the start of the text. The bar drops it out of the clock (panels/Clip.qml).
Singleton {
    id: root
    property string kind: ""
    property string text: ""
    signal copied()
    signal summoned()    // SUPER+V: the history drops out of the clock on the focused monitor (panels/Clips.qml)

    IpcHandler {
        target: "clip"
        function toggle(): void { root.summoned() }
    }

    // CLIPBOARD_STATE: data, nil (emptied, e.g. its app quit) or sensitive (KeePassXC & co.)
    // The watch can fire with an unchanged selection (focusing ZapZap does it, even for a
    // screenshot's wl-copy): no copy, so skipped by its hash.
    Process {
        id: watch
        running: true
        command: ["wl-paste", "--watch", "sh", "-c", `
            h=$({ echo "$CLIPBOARD_STATE"; cat; } | md5sum)
            f="$XDG_RUNTIME_DIR/bar-clip-last"
            [ "$h" = "$(cat "$f" 2>/dev/null)" ] && exit 0
            echo "$h" > "$f"
            case $CLIPBOARD_STATE in
                sensitive) echo s ;;
                data) case $(wl-paste -l) in
                    *text/plain*) printf t; wl-paste -n -t text | head -c 400 | tr '\\n\\r\\t' '   '; echo ;;
                    *image/*) echo i ;;
                    *) echo o ;;
                esac ;;
            esac`]
        stdout: SplitParser {
            onRead: line => {
                root.kind = line[0]
                root.text = line.slice(1).replace(/\s+/g, " ").trim()
                root.copied()
            }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 2000; onTriggered: watch.running = true }
}
