# Roadmap

Long-term direction and raw ideas. Unrefined by design — items graduate to
[TODO_LIST.md](TODO_LIST.md) only once they become bounded and actionable.
No status indicators here; this is vision, not inventory.

## Themes

### Upstream convergence

The patch surface (`patch-clipboard.sh`, two legs) and the recents work
around exist because upstream Dux Shell lacked the knobs. Direction: shrink
this repo as Dux Shell grows them. Density (`density`) and modal size
(`clipboardSize`) already moved upstream in v2.0.0 (2026-10-20) and are now
plain module settings; the per-row type caption and the one-line preview
are the two remaining hardcoded shapes.

- Contribute a caption/preview-lines setting upstream so the last two patch
  legs retire too.
- Raw idea: if the snippets plugin stabilizes, propose it for the shell's
  bundled plugin collection — this repo then shrinks to settings + patches.

### Snippet richness

PasteBot-parity is the floor, not the ceiling. Ideas in rough fidelity order:

- Placeholders in snippet bodies (`{clipboard}`, `{date}`, cursor position)
  expanded at paste time.
- Organization: categories via subdirectories or filename conventions,
  rendered as launcher categories.
- Edit-in-place: an action that opens the snippet file in `$EDITOR` and
  rescans on close.
- Multiple snippet directories / profiles (work vs. personal).
- Raw idea: expose the launcher `trigger` (`:s`) as a module option instead
  of a plugin.json constant.

### Verification depth

- A QML-level harness that loads the plugin in a real Quickshell context
  (beyond the current node + parse-level checks) — needs fixture shell
  plumbing that does not exist yet. First targets: the thin `trackRecent`
  wrapper and the `savePluginState`/`loadPluginState` wiring (delegates to
  tested logic, but the calls themselves are untested), then the async
  `itemsChanged` refresh.
  Stepping stone: generate/import Quickshell qmltypes so qmllint can do real
  type checking instead of parse-only.
- Cross-arch (`aarch64-linux`) check runs in CI — deferred while every
  check is an eval/text contract; revisit the moment an
  architecture-dependent check appears. Note the real `patchDms` build over
  `pkgs.dux-shell` is architecture-dependent but stays a manual pre-release
  step (Go toolchain + embedded shell build is too slow for every run).

### Repo infrastructure

- CI binary cache (attic or similar) if run times ever grow past trivial.
- Scheduled flake.lock refresh cadence (monthly?) with a green-check gate —
  the lock now also decides which `dux-shell` release a consumer gets.
- A dependabot/nixpkgs automation for the Dux Shell anchors: a scheduled job
  that diffs `ClipboardEntry.qml` against the fixture and opens an issue
  when it drifts, instead of discovering it at build time.

## Open questions

- Should this repo ever carry more Dux Shell plugins, or is it strictly the
  paste workflow (name says paste)?
- Adopt BuildFlow orchestration (pre-commit/format gates) for this repo, or
  keep the daemon-only auto-commit flow? (`.gitignore` already carries
  buildflow-managed markers; BuildFlow#68 is fixed, so the oxfmt lane is
  usable again.)
- Keep the `dms-paste` name after the upstream rename, or follow it?

## Non-goals

- **No synthetic input tools** — never wtype/ydotool/uinput; paste synthesis
  stays on the shell's clipboard daemon + the compositor's virtual-keyboard
  protocol (hard rule, see AGENTS.md).
- **Not a clipboard manager** — Dux Shell owns history; this repo only wires
  parity settings and the snippets plugin.
- **Nix-only consumption** — the flake + HM module is the single install
  path; no Homebrew, no manual copy instructions.
- **No servers, no cloud** — local files in `snippetsDir` are the storage
  model; no sync, no sharing.
