# Status Reports

Point-in-time snapshots of project state. The living sources are [TODO_LIST.md](../../TODO_LIST.md) and [ROADMAP.md](../../ROADMAP.md); plans live under [docs/planning/](../planning/).

**Convention:** each new report adds its own row to the index below. Once every item in a report carries an inline resolution marker (`done at` / `Won't implement` / routed), the report moves to [archived/](archived/) and its row follows it there.

## Index (unarchived)

| Date       | Report                                                                                                      | Occasion                                                                                                                                                    |
| ---------- | ----------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 2026-12-03 | [Dux Shell 2.2 port](2026-12-03_13-47_dux-shell-2.2-port-status.md)                                         | Patcher accepts both upstream preview shapes (2.1.2, 2.2-beta); 2.2 fixture + golden + drift leg; real build green against master `80cfeba`; 9 checks green |
| 2026-12-03 | [Gate hardening + 2.2 drift](2026-12-03_12-11_gate-hardening-and-2.2-drift-status.md)                       | Golden-file patch check; plugin manifest/surface gate; icon defect fixed; master 2.2-beta anchor drift found; 9 checks green                                |
| 2026-12-03 | [Dux Shell v2 migration](2026-12-03_08-59_dux-shell-v2-migration-status.md)                                 | Repo migrated to Dux Shell v2.1.2; dual-layout patcher; recents persistence restored; 8 checks green                                                        |
| 2026-10-17 | [Cycle 2 self-review](2026-10-17_10-40_cycle2-self-review-status.md)                                        | v1.2.0 + gates shipped; 8 honest fuckups; human handoffs listed                                                                                             |
| 2026-10-17 | [Pareto Cycle 2 execution sweep](2026-10-17_10-35_pareto-cycle2-execution-sweep.md)                         | v1.2.0 released; anchors/sentence/fixtures gates; fuzz+JSDoc; zero-gap consumer eval; release automation live                                               |
| 2026-10-17 | [Docs-health audit #3 — annotation + archive sweep](2026-10-17_09-29_docs-health-annotate-archive-sweep.md) | 198 inline verdicts; all 4 snapshots archived; dependabot documented; docs truth-fixed                                                                      |
| 2026-10-17 | [oxfmt .pragma fix + BuildFlow cache gap](2026-10-17_09-50_oxfmt-pragma-fix-buildflow-cache-gap.md)         | Session report: .oxfmtrc.json ignore shipped, oxfmt/buildflow green, BuildFlow#68 filed                                                                     |

## Archived

| Date       | Report                                                                                                          | Occasion                                                                             |
| ---------- | --------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| 2026-10-17 | [Hardening, preflight, release, M19 re-audit](archived/2026-10-17_06-31_hardening-release-docs-audit-status.md) | Sweep #2: CI hardened, qml-preflight shipped, v1.1.0 released, audit as-found 6.5/10 |
| 2026-10-17 | [Execution sweep + self-review](archived/2026-10-17_06-05_execution-sweep-self-review.md)                       | Pareto plan P1–P4 executed                                                           |
| 2026-10-17 | [docs-health audit + self-critical status](archived/2026-10-17_02-05_docs-health-audit.md)                      | First docs audit (baseline 7.0/5.5)                                                  |

The [Pareto master plan](../planning/archived/2026-10-17_02-09_pareto-master-plan.md) is archived alongside its reports.

## Docs-health scores history

| Audit | Date       | Occasion                               | Accuracy (as-found) | Fitness (as-found) |
| ----- | ---------- | -------------------------------------- | ------------------- | ------------------ |
| 1     | 2026-10-17 | Initial docs-health audit              | 7.0                 | 5.5                |
| 2     | 2026-10-17 | M19 re-audit (hardening session)       | 6.5                 | 10.0               |
| 3     | 2026-10-17 | Annotation + archive sweep (this pass) | 8.25                | 9.25               |

Re-audit convention: after each feature ship, run the docs-health pass again and compare Accuracy/Fitness against the history above.
