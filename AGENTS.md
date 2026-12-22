# dms-paste: Agent Guide

PasteBot-style paste workflow for Dux Shell (Quickshell; the shell was renamed from DankMaterialShell to Dux Shell at v2.0.0, repo [duxlabs-dev/dux-shell](https://github.com/duxlabs-dev/dux-shell)): snippets launcher plugin (`:s`), clipboard-parity settings, and the clipboard-modal patcher. Extracted from SystemNix 2026-10-16 (provenance: `docs/status/2026-10-16_02-15_pastebot-parity-clipboard-snippets-status.html` there).

## Hard rules

- **The plugin is QML running inside Dux Shell** — never introduce wtype/ydotool/uinput; paste synthesis goes through `dms cl copy` + `dms cl send-paste` (the compositor's virtual-keyboard protocol). The `dms` CLI name survived the rename.
- **`trash`, never `rm`** — delete mode must stay recoverable; keep the empty-name guard.
- **Every patch anchor is guarded** — each leg of `patch-clipboard.sh` ends in a `grep -q` positive assertion plus a negative assertion that the pre-patch text is gone; if upstream QML drifts, the build FAILS by design (proven by the doctored-copy legs in `checks.patch-contract`). Fix the anchors and the `tests/fixtures/ClipboardEntry*.qml` fixtures (one per known upstream shape, each with a `.patched.qml` golden), never delete a guard.
- **The patcher must serve BOTH upstream packaging layouts** — Dux Shell's own flake package installs QML to `$out/share/quickshell/dms/Modals/Clipboard` (patched in `postInstall`), while nixpkgs' `dux-shell` runs `make sync-shell` and bakes `quickshell/` into the Go binary (patched in `preBuild`). `patch.nix` fails the build when neither layout is present rather than silently shipping an unpatched shell.
- **Settings are `mkDefault`** — the module encodes a baseline, not a mandate. Consumers override.
- **Manifest and launcher API are gated** — `checks.plugin-contract` validates `plugin.json` against the vendored upstream schema (`tests/fixtures/plugin-schema-<version>.json`, a copy of the shell's `quickshell/PLUGINS/plugin-schema.json`, whitespace-normalised by the repo's dprint) and asserts the QML surface the shell actually calls: `Item` root, `signal itemsChanged()` emitted when the async scan lands, the three functions, scheme-prefixed item icons, and the house rules (no wtype, trash-not-rm, chmod 600). Doctored copies prove each leg bites. Re-copy the schema under a new versioned filename when upstream changes it; `id` follows the schema's camelCase pattern since the 2026-12-20 rename (`paste-snippets` → `pasteSnippets`; the former hyphen deviation and its `--id-pattern` override are retired — the rename's remaining consumer wave is tracked in TODO_LIST).
- **`snippet content may carry secrets`** — the save flow chmods 600; never relax that.

## Upstream facts (Dux Shell v2.1.2, verified 2026-12-03 from the source tree)

- **Rename:** DankMaterialShell → Dux Shell, `AvengeMedia/*` → `duxlabs-dev/*`. The **home-manager option namespace is still `programs.dank-material-shell`** (their `distro/nix/home.nix`), and plugin settings still land in `~/.config/dms/plugin_settings.json`; nixpkgs also renamed the _NixOS_ options (`programs.dms-shell` → `programs.dux-shell`), which this repo does not touch.
- **Packaging:** nixpkgs' `dux-shell` embeds the whole `quickshell/` tree via `make sync-shell` + `go:embed`; the shell's own flake package still installs it under `share/quickshell/dms`. `patch.nix` covers both.
- **Plugin API (launcher):** plain `Item` root, `pluginService`, `trigger`, `signal itemsChanged()`, `getItems(query)` (query arrives with the trigger stripped), `executeItem(item)`, `getPasteArgs(item)`; `plugin.json` requires a `capabilities` array (schema: `.agents/skills/dms-plugin-dev/assets/plugin-schema.json` in the shell repo, byte-copied here as `tests/fixtures/plugin-schema-2.1.2.json`).
- **Item icons carry their scheme:** the launcher renders `item.icon` verbatim for the default icon type (`LauncherRow.iconValue` → `case "image": return item.icon`), so a plugin item must say `"material:name"` or `"unicode:..."` — a bare name draws nothing. `plugin.json`'s own `icon` is the opposite: a bare Material name for the plugin catalog.
- **Plugin state:** `savePluginState`/`loadPluginState` work again (the 1.6.x writer bug #3611 was fixed by PR #3733 and released in v2.0.0); state file is `~/.local/state/dms/plugins/<id>_state.json`.
- **Clipboard knobs upstream now owns:** `settings.clipboardSize` (`micro`/`compact`/`medium`/`large`), `settings.density` (`spacious`/`comfortable`/`compact`/`dense`; compact = the old itemHeight 68), `clipboardVisibleEntryActions`, `clipboardEnterToPaste`, `clipboardClickToPaste`, `clipboardSettings.maxHistory`. Only the per-row "Text" caption and the single preview line still need patching.

## Layout

- `plugins/snippets/` — the launcher plugin (contract: `getItems` / `executeItem` / `getPasteArgs` / `itemsChanged`; storage: one `.txt` per snippet; `\x1e`/`\x1f`-framed async scan via `Quickshell.Io`)
- `plugins/snippets/SnippetsLogic.js` — the plugin's pure logic (scoring/slugify/framing/recency/state sanitizing), imported by the QML and executed under node by `checks.plugin-logic`; keep it Qt-free and argument-pure
- `module.nix` — HM module, parameterized over `pluginSrc` (imported via `homeModules.dms-paste`)
- `patch.nix` — `lib.patchDms pkgs dux-shell` (composable `overrideAttrs`, both layouts)
- `patch-clipboard.sh` — the actual anchoring/editing script (shared by both layouts and by the checks)
- `tests/fixtures/ClipboardEntry.qml` (v2.1.2) and `tests/fixtures/ClipboardEntry-2.2.qml` (2.2-beta) — upstream-shaped QML the `patch-contract` and `qml-preflight` checks build/parse against; the matching `.patched.qml` files are the committed golden outputs the patcher must reproduce byte for byte
- `tests/fixtures/plugin-schema-2.1.2.json` — copy of upstream's plugin manifest schema (dprint normalises its whitespace; compare against the tarball semantically with a JSON load, not `diff`; rewrite the filename when re-copying)
- `tests/plugin-logic/`, `tests/plugin-contract.mjs`, `tests/plugin-manifest-check.py`, `tests/features-counts.sh`, `tests/qml-preflight.sh`, `tests/anchors.sh` — the node harness (logic + plugin surface) and the doc/QML gates (all wired as flake checks)

## Verification

CI runs `nix flake check` on every push/PR (`.github/workflows/check.yml`, x86_64-linux; actions pinned to commit SHAs, superseded runs cancelled, runner pinned to `ubuntu-24.04` ahead of the ubuntu-latest → Ubuntu 26.04 rollout). Dependabot opens weekly grouped PRs bumping those SHAs — verify a new SHA against the upstream tag object (`gh api /repos/<owner>/<repo>/git/ref/tags/<tag>`) before merging. Locally the same: `nix flake check` — `module-contract` (eval), `patch-contract` (real builds of the patcher over both packaging-layout fixtures, plus drift/idempotency/missing-file self-tests AND a golden-file diff), `formatting` (treefmt/nix), `dprint` (json/yaml/markdown/dockerfile, hermetic via store-path plugins), `features-counts` (numeric counts + "no STATUS" sentence claims), `plugin-logic` (node, incl. deterministic fuzz over the framing and recents sanitizing), `plugin-contract` (manifest-vs-schema + launcher-API surface, python + node, four doctored legs), `qml-preflight` (qmllint parse gate over plugin QML, fixtures AND the patcher's output), `anchors` (every FEATURES evidence citation resolves; backticked symbol claims verified near the cite — update `path:line` anchors in the same commit that moves code). Nix files: this repo's own treefmt (`nix fmt`), never ad-hoc nixfmt/statix/alejandra. JSON/YAML/Markdown/Dockerfile: `dprint` (pinned in the devShell — `nix develop` — and in the check; plugin hashes live in `flake.nix` `dprintCheck`, add one there when bumping a plugin in `dprint.json`). `dprint.json` is auto-generated config — don't hand-curate it.

nixpkgs rides `nixpkgs-unstable` via flake.lock, and with it the qmllint (qt6.qtdeclarative) and nodejs the checks use: a qt major can change qmllint categories/exit codes (CI catches that) — bump flake.lock deliberately, never in passing. The same lock decides which `dux-shell` a consumer gets from nixpkgs: v2.1.2 is the version this repo's anchors were verified against (2026-12-03); re-verify `ClipboardEntry.qml` before bumping past a shell major.

BuildFlow runs oxfmt over the JS; `.oxfmtrc.json` exists solely to keep it off `plugins/snippets/SnippetsLogic.js` (the QML `.pragma library` line is not parseable standard JS — the pragma is deliberate, see hard rules). The old stale-verdict caveat is gone: BuildFlow#68 (result cache not keyed on `.oxfmtrc.*`) was fixed 2026-11-06 and the fix is in the installed buildflow (verified by ancestry 2026-12-03), so no `BUILDFLOW_NO_RESULT_CACHE=1` workaround is needed.

### Verifying the patcher against the real package

The fixture builds cover the anchors; two impure builds cover both real layouts (run them before a release that touches `patch-clipboard.sh`). Each layout currently ships a different shell shape: nixpkgs (embedded) is 2.1.2, the shell's own flake (installed) is 2.2-beta:

```bash
# embedded layout: nixpkgs dux-shell bakes quickshell/ into the Go binary
out=$(nix build --impure --no-link --print-out-paths --expr 'let f = builtins.getFlake "'"$PWD"'"; pkgs = import f.inputs.nixpkgs { system = "x86_64-linux"; }; in f.lib.patchDms pkgs pkgs.dux-shell')
grep -ac 'visible: entryType !== "text"' "$out/bin/.dms-wrapped"   # expect 1

# installed layout: the shell's own flake package, QML under share/quickshell/dms
out=$(nix build --impure --no-link --print-out-paths --expr 'let f = builtins.getFlake "'"$PWD"'"; pkgs = import f.inputs.nixpkgs { system = "x86_64-linux"; }; shell = (builtins.getFlake "github:duxlabs-dev/dux-shell").packages.x86_64-linux.default; in f.lib.patchDms pkgs shell')
grep -n 'visible: entryType !== "text"\|maximumLineCount: 2' "$out/share/quickshell/dms/Modals/Clipboard/ClipboardEntry.qml"
```

Verified green 2026-12-03: the embedded leg against nixpkgs `dux-shell` 2.1.2, the installed leg against the shell's master `80cfeba` (2.2-beta; patched QML at lines 250/264 of the installed `ClipboardEntry.qml`); earlier the same day the installed leg was green against `v2.1.2` (lines 192/206). **The patcher accepts two upstream shapes:** 2.1.2's preview expression `? 3 + Math.min(0, Theme.densityLevel) : 1` and 2.2-beta's `&& Theme.densityLevel > -2 ? 2 : 1` (one `sed -e` each; a third expression fails the guard). On 2.2 the preview leg only widens the two lines from `long_text` to every entry type. When master moves again, re-fetch the file and add the new expression with its own fixture + golden before a 2.2 nixpkgs bump lands.

## Release ritual

1. Bump `plugins/snippets/plugin.json` `version` and cut the matching CHANGELOG section in one commit (numbering continues the SystemNix sequence — see the CHANGELOG header). `nix flake check` must be green on exactly that commit.
2. Annotated tag `vX.Y.Z` on the release-prep commit (not HEAD — later commits may already have landed), push it. The `release` workflow then cuts the GitHub Release automatically from that section (fail-closed without one; dry-run a future tag first via workflow_dispatch if in doubt) — `gh release create` by hand is only the fallback.
3. Release notes = the CHANGELOG section plus the workflow-appended tag-pinned "How to consume" block; verify the workflow went green and the Release renders.
4. Move the SECURITY.md Supported Versions row to the new tag.

## Current work

Open tasks: TODO_LIST.md. Long-term direction and raw ideas: ROADMAP.md. Feature inventory with honest statuses: FEATURES.md. Domain vocabulary: docs/DOMAIN_LANGUAGE.md.
