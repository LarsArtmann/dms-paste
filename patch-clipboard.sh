#!/usr/bin/env sh
# Patch one directory of Dux Shell clipboard-modal QML (PasteBot-parity pass):
#   1. hide the per-row type caption for plain "text" entries (Image / Long
#      Text captions stay — they carry information);
#   2. render two preview lines instead of one.
#
# The same script serves both upstream packaging layouts: it runs against
# $out/share/quickshell/dms/Modals/Clipboard on an installed package, and
# against the quickshell/ source tree before the embedded-shell build bakes
# QML into the binary.
#
# Anchors are the exact upstream text (Dux Shell v2.1.2 and 2.2-beta). Every
# leg ends in a grep assertion plus a negative check for the pre-patch text,
# so upstream drift FAILS the build instead of silently shipping an
# unpatched shell. Fix the anchors and the fixtures
# (tests/fixtures/ClipboardEntry*.qml) — never delete a guard.
#
# Usage: patch-clipboard.sh <Clipboard QML directory>
set -eu

dir=${1:?usage: patch-clipboard.sh <Clipboard QML directory>}
entry="$dir/ClipboardEntry.qml"

[ -f "$entry" ] || {
	echo "patch-clipboard: no ClipboardEntry.qml under $dir" >&2
	exit 1
}
chmod u+w "$dir" "$entry"

caption='visible: entryType !== "text"'

# The caption lives in a StyledText whose `text: { switch (entryType) ... }`
# binding closes with a 16-space brace. Insert `visible:` right after that
# binding closes — QML property scope, not the JS block — so Column drops
# the item from layout for plain text rows.
if ! grep -qF "$caption" "$entry"; then
	perl -0pi -e 's/(switch \(entryType\) \{.*?\n                \}\n)/$1                visible: entryType !== "text"\n/s' "$entry"
fi

# One sed expression per known upstream shape (2.1.2, then 2.2-beta). An
# unknown third expression matches neither and the guard below fails the
# build. The result is two preview lines for every entry type.
sed -i \
	-e 's/maximumLineCount: entryType === "long_text" ? 3 + Math.min(0, Theme.densityLevel) : 1/maximumLineCount: 2/' \
	-e 's/maximumLineCount: entryType === "long_text" && Theme.densityLevel > -2 ? 2 : 1/maximumLineCount: 2/' \
	"$entry"

grep -qF "$caption" "$entry" || {
	echo "patch-clipboard drift: caption anchor not found in $entry" >&2
	exit 1
}
grep -q 'maximumLineCount: 2' "$entry" || {
	echo "patch-clipboard drift: preview-line anchor not found in $entry" >&2
	exit 1
}

# Negative guards. 1) The inserted line must sit directly after the closed
# caption binding (16-space brace) — a stray match elsewhere does not count,
# and a silently-skipped perl leg would leave the caption visible. 2) The
# pre-patch preview expression must be gone, so a silently-skipped sed leg
# cannot hide behind an unrelated "maximumLineCount: 2".
awk '
	prev == "                }" && $0 == "                visible: entryType !== \"text\"" { found = 1 }
	{ prev = $0 }
	END { exit found ? 0 : 1 }
' "$entry" || {
	echo "patch-clipboard drift: caption patch did not land after the closed text binding" >&2
	exit 1
}
if grep -q 'maximumLineCount: entryType === "long_text"' "$entry"; then
	echo "patch-clipboard drift: preview-line sed target survived" >&2
	exit 1
fi

echo "patch-clipboard: patched $entry"
