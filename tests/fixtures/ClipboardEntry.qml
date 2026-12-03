Item {
    // Fixture mirroring upstream ClipboardEntry.qml (Dux Shell v2.1.2) shapes
    // the patcher targets: the caption `text: { switch (entryType) { ... } }`
    // binding whose closing brace sits at the upstream 16-space indent, and
    // the density-aware maximumLineCount expression. The indentation is
    // load-bearing — patch-clipboard.sh anchors on the 16-space brace — so
    // preserve it when editing. The qml-preflight check parse-lints this
    // fixture twice (raw and patched), so it must stay valid QML (a bare
    // switch statement in object scope is not).
    Column {
        Column {
            StyledText {
                text: {
                    switch (entryType) {
                    case "image":
                        return "Image";
                    case "long_text":
                        return "Long Text";
                    default:
                        return "Text";
                    }
                }
                font.pixelSize: Theme.fontSizeSmall
            }

            StyledText {
                text: entryPreview
                maximumLineCount: entryType === "long_text" ? 3 + Math.min(0, Theme.densityLevel) : 1
            }
        }
    }
}
