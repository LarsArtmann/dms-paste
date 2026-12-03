Item {
    // Fixture mirroring upstream ClipboardEntry.qml (Dux Shell 2.2-beta,
    // commit ae8b899) shapes the patcher targets: the caption
    // `text: { switch (entryType) { ... } }` binding whose closing brace sits
    // at the upstream 16-space indent, and the density-aware maximumLineCount
    // expression 2.2 introduced. The indentation is load-bearing —
    // patch-clipboard.sh anchors on the 16-space brace — so preserve it when
    // editing. The qml-preflight check parse-lints this fixture twice (raw and
    // patched), so it must stay valid QML (a bare switch statement in object
    // scope is not).
    Column {
        Column {
            StyledText {
                text: {
                    switch (entryType) {
                    case "image":
                        return I18n.tr("Image") + " • " + entryPreview;
                    case "long_text":
                        return I18n.tr("Long Text");
                    default:
                        return I18n.tr("Text");
                    }
                }
                visible: entryType !== "text"
                font.pixelSize: Theme.fontSizeSmall
                color: root.colorForRole(Theme.primary)
                font.weight: Theme.fontWeightMedium
                width: parent.width
                elide: Text.ElideRight
            }

            StyledText {
                text: entryPreview
                font.pixelSize: Theme.fontSizeMedium
                color: root.contentColor
                width: parent.width
                wrapMode: Text.WordWrap
                maximumLineCount: entryType === "long_text" && Theme.densityLevel > -2 ? 2 : 1
                elide: Text.ElideRight
                textFormat: Text.PlainText
            }
        }
    }
}
