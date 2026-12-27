# SDD ledger — plan: docs/superpowers/plans/2026-12-26-agent-island.md
Preflight 1→2→3: Provider and Record shared by CLI parsers, persistence and UI. No conflict.
Ruling: no parent git repository — keep isolated files and manual ledger, no git commits.
Task 1: complete ./test.sh exit 0. Switch to multiple agents per user.
Task 1 review fixed missing cache price, validated cached count.
Task 2 complete · provider parser, subprocess, quota tests, independent safety review and retest.
Task 3 UI · real native app opened. Overview, actual Codex quota, composer, settings, collapse/restore passed. Test selection inside composer remains on composer by design. Cross-review fixed stale quota, settings auto-collapse, history changing the destination of a draft, navigation and shutdown cancellation.
Task 3 complete. ./test.sh, ./layout-test.sh, ./check-app.sh, ./build.sh passed. Bundle codesign verification and plutil lint passed, final application launched. Read-only live Codex quota checked. All dispatch tests used fixtures.
