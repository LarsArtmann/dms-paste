# Status 2026-12-03 12:11 — hardening the gates, and upstream 2.2 drifted under us

**Scope: this session only** (the follow-up to [the Dux Shell migration report](2026-12-03_08-59_dux-shell-v2-migration-status.md), which ended "wait for instructions"). The instruction was the generic autonomous-improvement prompt, so the work was chosen from that report's own priority list: the "guard the semantics, not the string" item, the "cheap machine checks for the plugin surface" item, and the outstanding real-package build. Started clean at `d66f069` with 8 checks green; ends with 9 checks green.

## TL;DR

Three gates got stronger, one real product defect was found and fixed, and one upstream reality was discovered that no amount of repo-side cleverness can paper over: **Dux Shell master (2.2-beta, `ae8b899`) changed the preview-line expression, so the patcher now fails loudly against master** — by design, and the trigger for a decision I cannot make alone.

| Gate                           | Before           | Now                                                       |
| ------------------------------ | ---------------- | --------------------------------------------------------- |
| `nix flake check`              | 8 checks green   | 9 checks green                                            |
| `buildflow -s oxfmt`           | green            | green (needed one `--fix` for the new `.mjs`)             |
| Patcher, real embedded layout  | green (2.1.2)    | unchanged                                                 |
| Patcher, real installed layout | **never built**  | green at `v2.1.2`; **fails by design at master 2.2-beta** |
| Launcher item icons            | drew **nothing** | `material:`-scheme, gate-enforced                         |
| Live shell session             | not run          | **still not run** (human-gated)                           |

## a) FULLY DONE

| Item                                                                                                                                                                                | Evidence                                                                                                  |
| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| Golden-file check for the patcher: committed expected output, byte-diffed in `checks.patch-contract`                                                                                | `tests/fixtures/ClipboardEntry.patched.qml`; `flake.nix:233` `patch-contract`                             |
| Golden self-test: the "inserted inside the JS binding block" shape (my own morning bug) must fail the diff                                                                          | verified live — the check builds green only with the leg biting                                           |
| Vendored the canonical upstream manifest schema (the shipped `quickshell/PLUGINS/plugin-schema.json`, not the stale `.agents/skills` copy, which lacks `cardOnly`)                  | `tests/fixtures/plugin-schema-2.1.2.json`, object-identical to the tarball (dprint normalises whitespace) |
| `tests/plugin-manifest-check.py`: draft-07 validation of `plugin.json` with a real library                                                                                          | python + `jsonschema` in the check                                                                        |
| `tests/plugin-contract.mjs`: 24 assertions over the launcher API surface the shell actually calls                                                                                   | `node tests/plugin-contract.mjs plugins/snippets` → 24/24                                                 |
| New `checks.plugin-contract` with four doctored legs (missing `capabilities`, `QtObject` root, bare icon, dropped `itemsChanged`)                                                   | `flake.nix:358`; all four proven to fail the gate                                                         |
| **Defect fixed:** all seven item icons were bare Material names and therefore drew nothing on v2                                                                                    | `SnippetsLauncher.qml:130/138/162/172/189/201/217` (`material:`-prefixed), gate-enforced                  |
| Real build of the **installed layout** at `duxlabs-dev/dux-shell/v2.1.2` (the standing TODO row)                                                                                    | patched QML at `$out/share/quickshell/dms/Modals/Clipboard/ClipboardEntry.qml:192` and `:206`             |
| AGENTS: both real-build commands, the exact 2.2-beta drift, and the reason it fails                                                                                                 | AGENTS "Verifying the patcher against the real package"                                                   |
| Docs synced for every change: README, AGENTS, FEATURES (row 18 + all anchors recomputed), DOMAIN_LANGUAGE (+3 terms), CHANGELOG (Added ×2, Fixed ×1), TODO_LIST (+3 rows, 1 closed) | `nix flake check` green, incl. `anchors` and `features-counts`                                            |

## b) PARTIALLY DONE

| Item                           | What is missing / why it matters                                                                                                                                                                                                                                                                                                             |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2.2-beta support               | Discovered and documented, **not** implemented. The preview anchor matches 2.1.2 only; a real build against master fails. The fix is small (enumerate both exact expressions in `sed -E`) but the decision is not mine.                                                                                                                      |
| Plugin `id` schema conformance | Upstream requires `^[a-zA-Z][a-zA-Z0-9]*$`; our published id is `paste-snippets`. The gate carries one documented `--id-pattern` override so every other field is still validated. Rename = cross-repo migration.                                                                                                                            |
| Icon fix confidence            | Chosen `material:` prefix based on the bundled `LauncherExample` + `LauncherRow.iconValue` returning `item.icon` verbatim for `iconType: "image"`. `AppIconRenderer` lives in `DuxCommon`, which is not in the tarball, so the final handling is inferred (from `LauncherTab.qml:633` stripping `material:`). Not confirmed in a live shell. |
| Live-session verification      | Still zero. Unchanged from the morning report; FEATURES row 5 stays PARTIALLY_FUNCTIONAL on purpose.                                                                                                                                                                                                                                         |
| Consumer-shaped eval           | Still read-verified against v2's `distro/nix/*`, never re-evaluated against the real v2 HM module closure.                                                                                                                                                                                                                                   |
| aarch64 checks                 | `--all-systems` still never run; the warning prints on every single check invocation.                                                                                                                                                                                                                                                        |

## c) NOT STARTED

- 2.2 anchor port: dual-shape `sed -E`, second upstream-shaped fixture, second golden file, drift leg for a _third_ shape.
- `plugin.json` `requires_dms` (`>=2.0.0`) — the field exists and the shell consumes it (`checkPluginCompatibility`), and it would make the "v2 required for persistence" claim machine-visible instead of prose.
- Scheduled upstream-drift detection: fetch the two anchor files from upstream master and `diff` them, so drift arrives as a Monday issue instead of a 10-minute failed build.
- Release v1.3.0 (version bump + CHANGELOG cut + tag + Release + SECURITY row). The Unreleased section keeps growing.
- `settings.density` exposure as a module option (deliberately unset today).
- QML _behaviour_ harness (we only parse QML and assert on text).
- README demo GIF, dependabot end-to-end walk — both still human/PR-gated, unchanged.

## d) TOTALLY FUCKED UP

1. **My first surface gate was satisfied by comments.** The QML header documents `signal itemsChanged()`, `getItems(...)`, `executeItem(...)`, so the assertions passed against documentation text and the "dropped `itemsChanged`" doctored leg _passed the gate it was meant to catch_. Only that leg exposed it. Fixed by stripping comments before asserting (`tests/plugin-contract.mjs:40`). This is the **same failure class** as this morning's guard-that-agreed-with-me: an assertion that can be satisfied without the property holding is not an assertion.
2. **`rm -f` again**, in a throwaway fetch command (tarball cleanup) — blocked by the recursive-deletion guard. Second session running, same reflex. The guard is right; the reflex is the bug.
3. **Wrote over `FEATURES.md` without re-reading it first** — the tool refused (correctly), I re-read, then wrote. Earlier the same hygiene gap cost three round trips because I had read files through `bash sed` instead of the view tool, so `edit` rejected them as "modified since last read".
4. **Corrupted `TODO_LIST.md` myself.** I used a _prefix_ of an existing row as `old_string`, so the replacement swallowed the row's opening and merged its tail into the new row. Caught by reading the file back, fixed — but this is exactly the "approximate match" failure the rules warn about, in the one file where prose is the product.
5. **Left the repo red mid-session.** Inserting a check block into `flake.nix` shifted every FEATURES anchor; `checks.anchors` was red from that edit until the docs pass. The morning report already named "freeze code, then anchor" — I followed it at the end, but the intermediate state was a red tree, which is not something to hand over casually.
6. **Asked a cheap question with an expensive command.** `du -sh /nix/store` in a diagnostic one-liner hung and auto-backgrounded. It told me nothing I needed.
7. **Started a 10-minute real build of master before deciding whether master was in scope.** The failure it produced is correct behaviour, not a finding — the finding came from fetching the source _afterwards_ and reading the diff. Cheaper order: read upstream first, build second.

## e) WHAT WE SHOULD IMPROVE

- **Assertions must be unsatisfiable by prose.** Strip comments (done), and prefer structured parsing over grep wherever the file has a format (JSON: `JSON.parse`; Nix: `nix eval`; markdown: the anchors gate's awk is already a parser of sorts).
- **Diff, don't grep, for exactness.** The golden file is now the model for the patcher. The plugin's behaviour would benefit from the same idea: a committed expected `getItems("")` payload, produced by running the real QML logic under a small stub.
- **Never learn upstream drift through a build.** Two files, one `curl` each, one `diff` — seconds instead of ten minutes, and it can run on a schedule.
- **Whole-block `old_string`, never a prefix.** Docs are the deliverable in this repo; a prefix match is a silent content deleter.
- **Read with the tool you will edit with.** `view` before `edit`; `bash sed` reads do not count and cost round trips.
- **Scope questions before expensive actions.** "Do we support master?" is a 10-second question that decides a 10-minute build.
- **Zero destructive-command attempts per session** should be the target; two sessions in a row is a pattern, not an accident.
- **Say "inferred" where it is inferred.** The icon-scheme fix rests on a renderer I could not read; the doc should keep saying so until a live session confirms it.

## f) Up to 50 things we should get done next

**Decisions that unblock code**

1. Decide 2.2 scope: dual-shape anchor now, or 2.1.2-only until the nixpkgs bump.
2. Decide the plugin-id rename (`paste-snippets` → `pasteSnippets`) and update the SystemNix consumer in the same window.
3. Decide the release (v1.3.0) timing.

**2.2 port (if in scope)**

4. Extend the preview leg to `sed -E` with both exact upstream expressions enumerated.
5. Add `tests/fixtures/ClipboardEntry-2.2.qml` modelling the 2.2 block (caption binding, `&& Theme.densityLevel > -2` preview).
6. Add its golden `tests/fixtures/ClipboardEntry-2.2.patched.qml`.
7. Diff both goldens in `checks.patch-contract` (one loop, two shapes).
8. Add a drift leg proving a _third_ shape (e.g. `maximumLineCount: Theme.previewLines`) still fails.
9. Re-run the real installed-layout build against master to confirm the dual-shape patcher.
10. Review whether the preview leg is still worth patching on 2.2 at all (it already gives two lines for `long_text` at normal density) — the caption may be the only leg left.

**Upstream drift, cheaply**

11. Add a CI job (weekly or on push) that fetches `quickshell/Modals/Clipboard/ClipboardEntry.qml` and `quickshell/PLUGINS/plugin-schema.json` from upstream master and diffs them against the fixtures.
12. Fail that job with a link to the anchor and the exact new line.
13. Record the upstream round-trip in AGENTS ("drift arrives as an issue, not a red build").

**Manifest / schema**

14. Add `requires_dms: ">=2.0.0"` to `plugin.json` and assert it in `plugin-contract`.
15. Assert the manifest `version` against the top CHANGELOG heading (release hygiene).
16. Validate `SnippetsSettings.qml`'s settings keys against the plugin's declared settings surface.
17. Decide the `id` pattern override's fate (remove the flag once renamed).

**Plugin surface / behaviour**

18. Committed expected `getItems("")` / `getItems("> name")` payloads, produced by executing the QML's functions under a node stub of `pluginService`.
19. Assert the item count cap (50) and the `slice(0, 50)` in both delete and search modes.
20. Assert the paste command never interpolates content into the shell script (argv only).
21. Assert `executeItem` handles an unknown action without throwing.
22. Assert every produced item carries `name`, `comment`, `action`, `icon`, `categories`.
23. Assert the save flow's slug is what the mode hint advertises.
24. Test `getItems` with a hostile query (`:s >` with only spaces, a 4 KB query, a query full of regex metacharacters, a lone `-`).
25. Assert `expandedDir()` handles a literal `~/` and an absolute path, and something like `~user/x` unchanged.
26. Add a QML-level harness for `itemsChanged()` ordering (scan landing after a query).
27. Confirm the icon scheme in a live shell and, if it renders, delete the "inferred" caveat from the docs.

**Patcher**

28. Add a store-permission regression note: the real build is the only thing that catches 0555 semantics (already learned once).
29. Consider patching `ClipboardConstants.qml`-free state: confirm nothing else regressed when the fixture was deleted.
30. Add a `--check` (dry-run) mode to `patch-clipboard.sh` so CI can prove "already patched" without writing.
31. Record the patcher's expected diff in the script header (it is documented in prose; a literal snippet would be stronger).

**Release / packaging**

32. Cut v1.3.0 (bump `plugin.json`, CHANGELOG section, green check on exactly that commit).
33. Annotated tag on the release-prep commit; verify the Release workflow goes green.
34. Move the SECURITY.md Supported Versions row.
35. Add a "requires Dux Shell v2.x" line to README/SECURITY and make it real via `requires_dms`.
36. Bump the SystemNix consumer to the new tag and the `dux-shell` input.
37. Retire the `dms-paste` vs `dux-shell` naming inconsistency in the repo description, if any remains.

**Verification depth**

38. Build and eval `checks.aarch64-linux` (`nix flake check --all-systems`, or a CI matrix entry) and either fix or document the omission.
39. Re-run the consumer-shaped eval against the real v2 HM module closure, recording stub-vs-real gaps.
40. Add a `nix build` smoke test of `homeModules.dms-paste` against the real v2 module in CI (impure, nightly).
41. Consider a binary cache for CI (qt6.qtdeclarative is the expensive input).

**Docs / process**

42. Keep one rule above all: code frozen → anchors computed → nothing touched (the anchors gate makes this mechanical; the discipline is the missing part).
43. Add a short "how to add a check" section to AGENTS: script + flake wiring + a doctored leg + FEATURES row + anchor.
44. Record this session's "assertion satisfied by comments" lesson in AGENTS as a gate-design rule.
45. Add a status-report template so (a)–(g) stop being re-derived each time.
46. Annotate/archive the two 2026-12-03 reports once their items are routed (docs-health ritual).
47. Add an "upstream facts" re-verification date to AGENTS that a check can fail on (staleness gate).

**Product**

48. Demo GIF of `:s` save → search → paste (human, needs a live session).
49. Live-session checklist as a script the owner can run (prints each step, waits, records pass/fail) so the human gate is cheap.
50. Consider surfacing `density` as a `programs.dms-paste` option if the compact preset proves useful.

## g) Three questions I cannot answer myself

1. **Is Dux Shell 2.2 (master) in scope for the anchors now?** Master at `ae8b899` rewrote the preview expression to `maximumLineCount: entryType === "long_text" && Theme.densityLevel > -2 ? 2 : 1`, so `lib.patchDms` over master fails by design. Options: (a) accept both exact expressions now, with a second fixture + golden (my recommendation: cheap, and 2.2-beta is dated today); (b) keep 2.1.2-only and port on the nixpkgs bump, accepting that master consumers get a hard build failure. Note that on 2.2 the preview leg may be pointless anyway — it already draws two lines for `long_text` at normal density — which makes the caption the only leg worth keeping.
2. **Rename the plugin id to satisfy the schema?** `paste-snippets` violates `^[a-zA-Z][a-zA-Z0-9]*$`. The id is load-bearing in the HM option path (`plugins."paste-snippets"`), the `plugin_settings.json` key and the state file name, and an unknown `plugins.<key>` in the consumer silently creates a _new_ plugin entry instead of erroring. Worth one coordinated SystemNix change, or keep the deviation and the documented override?
3. **Cut v1.3.0 now?** The Unreleased section carries the v2.1.2 migration, recents persistence, three new gates (golden file, plugin contract, anchor/docs work) and the icon fix. The ritual is owner-gated (version bump + CHANGELOG cut + green check on exactly that commit + annotated tag), so I stopped short of it.

## Session diff

`git diff --stat d66f069` (session start, clean) → **14 files, +846/−61**: 4 new files (`tests/plugin-contract.mjs`, `tests/plugin-manifest-check.py`, `tests/fixtures/ClipboardEntry.patched.qml`, `tests/fixtures/plugin-schema-2.1.2.json`), `flake.nix` (+1 check, +golden/self-test legs), `SnippetsLauncher.qml` (icon scheme + contract comment), and seven docs (AGENTS, README, FEATURES, CHANGELOG, TODO_LIST, DOMAIN_LANGUAGE, this report + index).

Mechanical state at hand-over: `nix flake check` green (9 checks), `buildflow -s oxfmt` green, `node tests/plugin-contract.mjs` 24/24, golden diff exact.
