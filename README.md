# dms-paste

[![check](https://github.com/LarsArtmann/dms-paste/actions/workflows/check.yml/badge.svg)](https://github.com/LarsArtmann/dms-paste/actions/workflows/check.yml)

PasteBot-style paste workflow for [Dux Shell](https://github.com/duxlabs-dev/dux-shell) — the Quickshell desktop shell formerly shipped as DankMaterialShell — on NixOS: clipboard history that pastes directly into the focused window, a cleaner clipboard modal, and a snippets launcher. All declarative, all composable.

Extracted from [SystemNix](https://github.com/LarsArtmann/SystemNix) (2026-10-16) where it was built as a [PasteBot](https://pastebot.com) (macOS) replacement to unblock a full NixOS switch.

## What you get

1. **Snippets launcher plugin** (`:s` trigger) — one `.txt` file per snippet in `~/.local/share/snippets`:
   - `:s query` — fuzzy-search snippets, Enter pastes into the focused window, Shift+Enter copies without pasting
   - `:s > name` — save the live clipboard as a new snippet (owner-only perms, 0600)
   - `:s -name` — list matches, Enter moves one to the desktop trash (never `rm`)
   - Files >64 KB are listed as inert "too large" hints, never loaded into QML
   - Last-used snippets sort first, and the order survives restarts (plugin state, Dux Shell v2.x)
2. **Clipboard-history parity settings** — Enter/click on a history entry pastes it directly (the shell synthesizes Ctrl+V over the compositor's `zwp_virtual_keyboard_manager_v1`; verified against source 2026-12-03, link pinned to commit: [Dux Shell `core/internal/clipboard/pastekey.go`](https://github.com/duxlabs-dev/dux-shell/blob/43255a46ea01e9d0de1fe8ce9897c0d71566b2a8/core/internal/clipboard/pastekey.go#L20-L64) + [niri `VirtualKeyboardManagerState`](https://github.com/YaLTeR/niri/blob/45739bc072f9875a674d335ae724f10d3b35c665/src/niri.rs#L2577) — re-verify on shell/niri major releases), `maxHistory` raised to 100k, the `large` `clipboardSize` preset, minimal per-row chrome
3. **Clipboard-modal patches** (`lib.patchDms`) — no per-row "Text" captions, two preview lines; build-time grep guards fail the build when upstream QML drifts, and the patcher handles both upstream packaging layouts (the installed QML tree and the embedded-shell source tree nixpkgs builds)

## Requirements

- Dux Shell's home-manager module imported in the same closure (this flake only assigns into `programs.dank-material-shell.*` and fails eval loudly without it; the option namespace kept its pre-rename name)
- Dux Shell v2.x for plugin-state persistence (v1.6.x still works, but snippet recency then stays session-scoped)
- A compositor exposing `zwp_virtual_keyboard_manager_v1` (niri does — see the source links above)
- `trash` on `$PATH` (delete mode)

## Usage

```nix
{
  inputs = {
    dms-paste.url = "github:LarsArtmann/dms-paste";
    dux-shell.url = "github:duxlabs-dev/dux-shell"; # or your pinned fork/ref
  };

  # in your home-manager config:
  imports = [ inputs.dms-paste.homeModules.dms-paste ];
  programs.dms-paste.enable = true;

  # optional: patch the clipboard modal (compose with your own overrides).
  # Both the shell's own flake package and nixpkgs' `dux-shell` work.
  programs.dank-material-shell.package =
    inputs.dms-paste.lib.patchDms pkgs
      inputs.dux-shell.packages.${pkgs.system}.default;
}
```

All settings the module wires are `mkDefault` — override any of them (`clipboardEnterToPaste`, `settings.clipboardSize`, `clipboardSettings.maxHistory`, …) without fighting merge priority. The one option this repo owns is `programs.dms-paste.snippetsDir` (default `~/.local/share/snippets`).

Wire the pickers to your compositor's binds:

| Bind (SystemNix) | Action                                                |
| ---------------- | ----------------------------------------------------- |
| `Mod+Shift+V`    | `dms ipc call clipboard toggle` — clipboard history   |
| `Mod+Shift+C`    | `dms ipc call spotlight toggleQuery ":s"` — snippets  |
| `Mod+Ctrl+C`     | `dms ipc call spotlight toggleQuery "="` — calculator |

An honest feature-by-feature status lives in [FEATURES.md](FEATURES.md); direction and raw ideas in [ROADMAP.md](ROADMAP.md).

## Development

```bash
nix develop      # pinned dprint + nodejs + qmllint on PATH (what the checks use)
nix flake check  # module-contract + patch-contract (real builds of both patch layouts, drift self-tests, golden diff) + formatting + dprint + features-counts + plugin-logic + plugin-contract (manifest schema + launcher API) + qml-preflight + anchors
nix fmt          # nix files (treefmt)
dprint fmt       # json/yaml/markdown/dockerfile (from the devShell)
node tests/plugin-logic/run-tests.mjs plugins/snippets/SnippetsLogic.js  # plugin logic harness
node tests/plugin-contract.mjs plugins/snippets                                # manifest + launcher-API surface
tests/qml-preflight.sh plugins/snippets                                        # QML parse preflight
sh patch-clipboard.sh /path/to/Modals/Clipboard                                # run the modal patcher alone
```

CI runs `nix flake check` on every push and pull request (SHA-pinned actions, superseded runs cancelled, runner pinned to `ubuntu-24.04`); Dependabot opens weekly grouped PRs bumping those pins.
