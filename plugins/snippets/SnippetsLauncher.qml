import QtQuick
import Quickshell
import Quickshell.Io
import qs.Services
import "SnippetsLogic.js" as Logic

// Snippets launcher plugin (PasteBot-style ⌘⇧C replacement).
//
// Contract (Dux Shell v2.x launcher plugin API, formerly
// DankMaterialShell — same shape as the bundled LauncherExample):
//   - property var pluginService   (injected by PluginService.ensureLauncherInstance)
//   - signal itemsChanged()        (emit when async state makes results stale)
//   - getItems(query)  -> [{ name, comment, action, icon, categories, ... }]
//   - executeItem(item)             Enter/click action
//   - getPasteArgs(item)            Shift+Enter action (launcher sends the
//                                   paste keystroke itself after the copy exits)
//
// Item icons carry their scheme ("material:name"): the launcher renders
// item.icon verbatim for the default icon type, so a bare icon name draws
// nothing. plugin.json's own "icon" stays a bare Material name — that field
// is the plugin's catalog icon, not an item icon.
//
// Storage: one file per snippet in snippetsDir (default ~/.local/share/snippets).
// Filename (minus .txt) is the snippet name; file content is the payload.
// A snippet can also be captured from the live clipboard with the query
// ":s > name" (see getItems). Editing files on disk is picked up on the
// next refresh; refresh runs when the picker opens and after each save.
Item {
    id: root

    property var pluginService: null
    property string trigger: ":s"

    signal itemsChanged()

    // Populated from plugin settings (nix-managed via plugin_settings.json).
    property string snippetsDir: "~/.local/share/snippets"

    property var snippets: []           // [{ fileName, name, content, preview }]
    // Persisted through PluginService state (paste-snippets_state.json under
    // ~/.local/state/dms/plugins) on Dux Shell v2.x. The 1.6.x state writer
    // was broken upstream (issue #3611, fixed by PR #3733, released in
    // v2.0.0); the typeof guards below keep this plugin loading on an older
    // host, where recency simply stays session-scoped.
    property var recentFiles: []        // fileNames, most recent first
    property bool refreshInFlight: false
    property real lastRefreshAt: 0

    function loadSettings() {
        if (!pluginService)
            return;
        const dir = pluginService.loadPluginData("paste-snippets", "snippetsDir", snippetsDir);
        if (dir && dir.trim().length > 0)
            snippetsDir = dir.trim();
        if (typeof pluginService.loadPluginState === "function")
            recentFiles = Logic.sanitizeRecents(pluginService.loadPluginState("paste-snippets", "recentFiles", []));
        refresh();
    }

    onPluginServiceChanged: {
        if (pluginService)
            loadSettings();
    }

    Component.onCompleted: loadSettings()

    function expandedDir() {
        return snippetsDir.startsWith("~/") ? (Quickshell.env("HOME") + "/" + snippetsDir.slice(2)) : snippetsDir;
    }

    // Async scan of the snippets directory. Records are framed with \x1e
    // (record separator) and \x1f (unit separator) so arbitrary multiline
    // content round-trips safely. (Kept as property-assigned children so the
    // functions above can name them; Item would also accept them as children.)
    property Process scanProcess: Process {
        id: scanProcess
        command: ["sh", "-c",
            "DIR=\"$1\"; " +
            "for f in \"$DIR\"/*.txt; do " +
            "  [ -f \"$f\" ] || continue; " +
            "  size=$(wc -c < \"$f\"); " +
            "  if [ \"$size\" -gt 65536 ]; then " +
            "    printf '\\036%s\\037\\001TOO_LARGE\\001%s\\n' \"${f##*/}\" \"$size\"; " +
            "  else " +
            "    printf '\\036%s\\037' \"${f##*/}\"; " +
            "    cat \"$f\"; " +
            "  fi; " +
            "done",
            "scan", root.expandedDir()
        ]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.lastRefreshAt = Date.now();
                root.refreshInFlight = false;
                root.snippets = Logic.sortByRecency(Logic.parseScanRecords(this.text), root.recentFiles);
                // The scan is async: the launcher's first getItems() ran
                // against the previous list, so tell it the results changed.
                root.itemsChanged();
            }
        }
    }

    function refresh() {
        if (refreshInFlight)
            return;
        refreshInFlight = true;
        scanProcess.running = true;
    }

    function maybeRefresh() {
        if (Date.now() - lastRefreshAt > 2000)
            refresh();
    }

    function getItems(query) {
        maybeRefresh();

        const trimmed = (query || "").trim();

        // Save mode: ":s > name" captures the live clipboard as a new snippet.
        if (trimmed.startsWith(">")) {
            const name = trimmed.slice(1).trim();
            if (name.length === 0) {
                return [{
                    name: "Type a name after > to save the clipboard",
                    comment: "Example: " + trigger + " > standup update",
                    action: "hint",
                    icon: "material:info",
                    categories: ["Snippets"]
                }];
            }
            return [{
                name: "Save clipboard as \u201C" + name + "\u201D",
                comment: "Writes " + expandedDir() + "/" + Logic.slugify(name) + ".txt",
                action: "save",
                icon: "material:save",
                categories: ["Snippets"],
                _saveName: name,
                _saveSlug: Logic.slugify(name)
            }];
        }

        // Delete mode: ":s -name" lists matching snippets; Enter trashes
        // the file (trash, never rm — recoverable from the desktop trash).
        if (trimmed.startsWith("-")) {
            const deleteQuery = trimmed.slice(1).trim();
            const dTokens = deleteQuery.length > 0 ? deleteQuery.toLowerCase().split(/\s+/) : [];
            const dItems = [];
            for (let i = 0; i < snippets.length; i++) {
                const snippet = snippets[i];
                if (snippet.oversized)
                    continue;
                const relevance = deleteQuery.length === 0 ? 1 : Logic.score(snippet, deleteQuery.toLowerCase(), dTokens);
                if (relevance === 0)
                    continue;
                dItems.push({
                    name: snippet.name,
                    comment: "Move " + snippet.fileName + " to trash",
                    action: "delete",
                    icon: "material:delete",
                    categories: ["Snippets"],
                    _fileName: snippet.fileName
                });
            }
            if (dItems.length === 0)
                dItems.push({
                    name: "No matching snippets",
                    comment: "Type part of a name after - to trash it",
                    action: "hint",
                    icon: "material:info",
                    categories: ["Snippets"]
                });
            return dItems.slice(0, 50);
        }

        const lowerQuery = trimmed.toLowerCase();
        const tokens = lowerQuery.length > 0 ? lowerQuery.split(/\s+/) : [];
        const items = [];

        for (let i = 0; i < snippets.length; i++) {
            const snippet = snippets[i];
            if (snippet.oversized) {
                items.push({
                    name: snippet.name,
                    comment: snippet.preview,
                    action: "hint",
                    icon: "material:warning",
                    categories: ["Snippets"]
                });
                continue;
            }
            const relevance = lowerQuery.length === 0 ? 1 : Logic.score(snippet, lowerQuery, tokens);
            if (relevance === 0)
                continue;
            items.push({
                name: snippet.name,
                comment: snippet.preview,
                action: "paste",
                icon: "material:text_snippet",
                categories: ["Snippets"],
                _content: snippet.content,
                _fileName: snippet.fileName,
                _preScored: relevance
            });
        }

        if (lowerQuery.length > 0)
            items.sort(function (a, b) { return b._preScored - a._preScored; });

        if (items.length === 0 && lowerQuery.length === 0) {
            items.push({
                name: "No snippets yet",
                comment: "Copy text anywhere, then type " + trigger + " > name — or add files to " + expandedDir(),
                action: "hint",
                icon: "material:info",
                categories: ["Snippets"]
            });
        }

        return items.slice(0, 50);
    }

    function trackRecent(fileName) {
        recentFiles = Logic.updatedRecents(recentFiles, fileName);
        // Re-sort eagerly: the launcher renders `snippets` between scans.
        snippets = Logic.sortByRecency(snippets, recentFiles);
        if (pluginService && typeof pluginService.savePluginState === "function")
            pluginService.savePluginState("paste-snippets", "recentFiles", recentFiles);
        itemsChanged();
    }

    // PasteBot-style Enter: copy into the shell clipboard (which also records
    // it in history), give the launcher time to close and return focus, then
    // synthesize Ctrl+V via the compositor's virtual-keyboard protocol
    // (dms cl send-paste — no wtype, no uinput permissions needed).
    // $1 carries the content as argv, never interpolated into the script.
    function pasteCommand() {
        return "printf '%s' \"$1\" | setsid dms cl copy; sleep 0.3; dms cl send-paste";
    }

    function executeItem(item) {
        if (!item || !item.action)
            return;
        switch (item.action) {
        case "paste":
            Quickshell.execDetached(["sh", "-c", pasteCommand(), "snippet-paste", item._content || ""]);
            ToastService?.showInfo("Pasted snippet: " + item.name);
            trackRecent(item._fileName);
            break;
        case "delete":
            deleteProcess.deleteName = item.name;
            deleteProcess.deleteFile = item._fileName;
            deleteProcess.running = true;
            break;
        case "save":
            saveProcess.saveName = item._saveName;
            saveProcess.saveSlug = item._saveSlug;
            saveProcess.running = true;
            break;
        }
    }

    // The launcher's native Shift+Enter path: it runs these args, then sends
    // the paste keystroke itself once the process exits (Controller copyProcess).
    function getPasteArgs(item) {
        if (!item || item.action !== "paste")
            return null;
        return ["sh", "-c", "printf '%s' \"$1\" | setsid dms cl copy", "snippet-copy", item._content || ""];
    }

    // Delete goes through `trash` (system path — repo doctrine: never rm),
    // so a mistaken delete is recoverable from the desktop trash. The -n
    // guard refuses an empty NAME: `trash "$DIR/"` would swallow the whole
    // snippets directory.
    property Process deleteProcess: Process {
        id: deleteProcess
        property string deleteName: ""
        property string deleteFile: ""
        command: ["sh", "-c",
            "DIR=\"$1\"; NAME=\"$2\"; [ -n \"$NAME\" ] || exit 2; trash \"$DIR/$NAME\"",
            "delete", root.expandedDir(), deleteFile
        ]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.refresh();
            }
        }

        onExited: function (exitCode, exitStatus) {
            if (exitCode === 0)
                ToastService?.showInfo("Snippet trashed: " + deleteName);
            else
                ToastService?.showError("Failed to trash snippet (exit " + exitCode + ")");
        }
    }

    // "dms cl paste" streams the live clipboard to stdout; we write it into
    // the snippets directory. Runs in the shell's session env (WAYLAND_DISPLAY).
    // chmod 600: saved clipboard content can carry secrets; snippets live
    // inside the snapshotted @ home subvol — keep files owner-only.
    property Process saveProcess: Process {
        id: saveProcess
        property string saveName: ""
        property string saveSlug: ""
        command: ["sh", "-c",
            "DIR=\"$1\"; NAME=\"$2\"; " +
            "mkdir -p \"$DIR\" && dms cl paste > \"$DIR/$NAME.txt\" && chmod 600 \"$DIR/$NAME.txt\" && echo saved",
            "save", root.expandedDir(), saveSlug
        ]
        running: false

        stdout: StdioCollector {
            onStreamFinished: {
                root.refresh();
            }
        }

        onExited: function (exitCode, exitStatus) {
            if (exitCode === 0)
                ToastService?.showInfo("Snippet saved: " + saveName);
            else
                ToastService?.showError("Failed to save snippet (exit " + exitCode + ")");
        }
    }
}
