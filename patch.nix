# Composable patcher for the Dux Shell package (formerly DankMaterialShell):
# clipboard-modal cleanliness (PasteBot-parity pass, refreshed for Dux Shell
# v2.1.2 and the 2.2-beta master on 2026-12-03).
#
# Usage (compose with your own overrides):
#   dms-paste.lib.patchDms pkgs dux-shell
#
# Upstream still ships a type caption above EVERY plain-text row and one
# preview line (two for long text on 2.2-beta). Changes, all verified by the grep guards inside
# ./patch-clipboard.sh (the build fails if upstream text drifts):
#   1. No per-row type caption for plain "text" entries (Image/Long Text
#      captions stay — they carry information).
#   2. Two preview lines instead of one.
#
# Two upstream packaging layouts exist, and the same patcher script serves
# both:
#   - installed layout (Dux Shell's own flake package): QML lands in
#     $out/share/quickshell/dms/Modals/Clipboard, patched in postInstall;
#   - embedded layout (nixpkgs dux-shell, v2.0.0+): `make sync-shell` bakes
#     quickshell/ into the Go binary, so the quickshell/ source tree is
#     patched in preBuild, before that sync runs.
# Neither layout present is a hard error (the patch would silently no-op).
#
# Row density and modal size are no longer patched: upstream grew the
# `density` setting (Theme.densityLevel, "compact" = the old itemHeight 68)
# and the `clipboardSize` setting (module default: "large"). Drop these two
# remaining legs when upstream grows a caption/preview-lines setting.
pkgs: dms:
dms.overrideAttrs (prev: {
  # patch-clipboard.sh edits the caption binding with perl (multi-line edit);
  # the Go build env does not ship perl by default.
  nativeBuildInputs = (prev.nativeBuildInputs or [ ]) ++ [ pkgs.perl ];

  # Embedded layout: runs before the upstream `make sync-shell`, which is the
  # last point where the quickshell/ source tree still exists.
  preBuild = ''
    if [ -d ../quickshell/Modals/Clipboard ]; then
      sh ${./patch-clipboard.sh} ../quickshell/Modals/Clipboard
      touch "$TMPDIR/dms-paste-clipboard-patched"
    fi
  ''
  + (prev.preBuild or "");

  # Installed layout: QML is copied into $out by upstream's own postInstall.
  postInstall = (prev.postInstall or "") + ''
    clipDir="$out/share/quickshell/dms/Modals/Clipboard"
    if [ -d "$clipDir" ]; then
      sh ${./patch-clipboard.sh} "$clipDir"
    elif [ ! -e "$TMPDIR/dms-paste-clipboard-patched" ]; then
      echo "patchDms: found neither ../quickshell/Modals/Clipboard nor $clipDir — upstream layout changed" >&2
      exit 1
    fi
  '';
})
