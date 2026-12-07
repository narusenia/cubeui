# Handoff 2026-12-07: qbed dogfooding started (v0.8)

- Decided: v0.8 = dogfooding with qbed (ADR-0031, REQ-APP-001..005 incl. readable inspector). agy (Antigravity) writes qbed; Claude fixes qbui. Gather qbui fixes in one branch, push once (3-OS CI is slow). Reusable qbed parts go to qbed `src/kit_candidates/`, listed under "Kit candidates" in qbed `docs/qbui-gaps.md`; Claude moves them into the kit.
- qbui: main = a5947ff, pushed, CI green. v0.7.2 released (3 zips). qbed gaps 1-4 fixed: dialogs keep keys/text, `app.request_close()`, right-aligned line numbers, `look_of`/`completion_look_of`.
- qbed: `~/ghq/github.com/narusenia/qbed`, local git only, qbui by path `../qbui/qbui`. Step 1 done (open/edit/save one file). `.agents/` symlinks to qbui's. Its own handoffs in `docs/handoff/` (ignored).
- agy: runs in a Rex split pane (`rex block ls` to find it; last one block:01a24f49-e08e-74c2-b2a7-3adf44914a5c), started with `agy --new-project -i "<prompt>"`, cwd qbed, never `--add-dir ../qbui` (it made qbui the workspace). Now: removing the 4 shortcut workarounds, then roadmap step 2 (folder, file tree, tabs). Queued in its pane: the kit-candidates rule, and a Zed-like custom title bar (macOS TRANSPARENT, Linux/Windows NONE with own buttons). Its ctx was 312k: rotate after step 2.
- Context rule: at a step boundary or past ~300k ctx, `rex send` agy a request to write `docs/handoff/handoff_<date>-stepN.md`, `rex block close` the pane, start a new pane whose prompt reads it. Never answer agy's permission prompts.
- Tools: mise in qbui is not trusted on this Mac; use `PATH=$HOME/.local/share/mise/installs/github-c3lang-c3c/0.8.6:$HOME/.local/share/mise/installs/github-narusenia-c3ro/0.7.2:$PATH` then `c3ro -q test`, `c3ro -q fmt --workspace`.

- Branch `fix/qbed-gaps-splitter-folder-dialog` (pushed, not yet merged to main): f76f07f `@splitter` body with `bool active`; b489097 `FileDialogKind.FOLDER` (Windows: SHBrowseForFolderW); 5e96ecd `qbui::Lucide` (58 icons, `core/src/lucide.c3`, licence in its header; REQ-APP-002 done); 7702e50 Eisu/Kana keys go through `NSApp sendEvent:` so Karabiner's Caps Lock to Eisu/Kana switches input (user confirmed), plus `flagsChanged:` to the input context (unverified); bf1248d `cx.minimize_window()` / `cx.toggle_maximized()`. CI green up to 5e96ecd; bf1248d's run 47772198217 was pending.
- qbed: step 2 done (1adce24); agy rotated, new pane block `9463a9` doing step 3 (palette, fuzzy file search), told about bf1248d.
- Windows code can be type-checked on the Mac by cutting the new functions into a scratch file with `winapi.c3` and `c3c compile-only --target windows-x64` (the backend itself needs HarfBuzz for Windows).

- Kit candidates moved into the kit: 0d87bb4 `kit::confirm_dialog`, 5859e45 `kit::@tab_strip`, 82a05cf `kit::title_bar`, 9ad0a7b `kit::FileTree`; agy (block `9463a9`) told to switch qbed to them after its current step 3 task. All pushed on the branch.

- qbed step 3 done (38ffbde; agy handoff `handoff_2026-12-07-step3.md`). Branch `fix/menu-keys-after-focused-element` (pushed, CI pending): f543f3d menu chords go to the focused element first (Linux/Windows; macOS OS menus still first, noted in limitations), 7632f6e `kit::fuzzy_match`/`fuzzy_rank`, 36339b9 `kit::CommandPalette`. agy told to switch qbed to all six kit parts, delete `src/kit_candidates/`, then write `handoff_2026-12-07-step3b.md` and stop.

- 41972b4: a kit-drawn context menu opens at the pointer wherever the MenuBar sits (`Popup.in_window`); user saw it shifted in qbed. Same branch.
- qbed step 3b done (09092c1): all six kit parts in use, `src/kit_candidates/` gone, no open gaps. agy rotated to block `95e892` for roadmap step 4 (tree-sitter highlighting).

- Branch `feat/highlighter-document-state` (pushed, CI pending): e12be01 REQ-APP-001 — `kit::Highlighter` gets data, theme, row and the line without the composition; `rope::Buffer.on_change` reports every edit/undo/redo/set_text as `rope::Change` (bytes, lines, columns); `examples/editor` colors block comments with per-line state. REQ-APP-001's first criterion (example recolors below on edit) not yet seen in a window. agy (block `95e892`, step 4 tree-sitter) told to drop its workarounds.
- User: inspector (Cmd+Option+J) sometimes did not open in qbed, then "fixed" after a rebuild; cause unknown.

- User: stop after qbed step 5 (LSP) is done. The C3 language server is the user's own `ccu-lsp` (mise tool `github:narusenia/ccu-lsp`, binary `ccu-lsp`, installed under `~/.local/share/mise/installs/github-narusenia-ccu-lsp/latest/`); tell agy to add it to qbed's `mise.toml` and run it over stdio.

- qbed step 5 (LSP with ccu-lsp) committed: d3dc3a2..e7802b9, agy handoff `handoff_2026-12-07-step5.md`, agy block `0c4d19` (was still reading the std::os::process + Handle.spawn hint when stopped). User asked to stop here.
- Open qbui gaps from step 5 (qbed `docs/qbui-gaps.md`): no child process or pipe watcher (REQ-APP-003; std::os::process + one Handle.spawn read per message may already do); kit::Editor gutter markers; TextRun underline color and wavy style; external completion provider for kit::Editor; pointer hover and hover popup in kit::Editor. Kit candidates: JSON-RPC framing and stdio LSP client (bb255c3).

- User asked for hover and completion after step 5: branch `feat/editor-hover-and-app-completion` (pushed, CI pending): 6922324 `kit::Completion`, `app_completes`, `complete_after`, `kit::on_completion_asked`, `show_completions`; 8d6bede `kit::on_hover_asked`, `hover_at`, `show_hover`, `HOVER_DELAY`. agy told to adopt them. Gutter markers, wavy underline and REQ-APP-003 still open.

- 2026-12-08: C3 manual audit (4 agents) → 7414328 skill fixes (ThreadPool not deprecated, lambdas, @format on wrappers incl. self index, @tag member reflection, @init/@finalizer, vectors comp_lt/lerp/clamp, bitstruct ops, lookup_field, std os::macos/darwin bindings, VMEM_TEMP/trap-on-wrap/ASan). The skill is copied from c3ro: sync it there by hand.
- main = d9a45c1: dcdd886 `editor.marker`/`marker_data`/`marker_width` gutter marks; f45c35a `TextRun.wavy`, `underline_color` (wave as segment quads); d9a45c1 entity `stop(&self)` called by App.free before joining tasks. CI green. agy started in block `f9f008` to adopt them, finish step 5, write `handoff_2026-12-08-step5b.md`.
- User decisions: add a method-chain style syntax (a wrapper type, since a method cannot share a field's name; `cx.@div` etc. take either via `$Typeof`), with short method names; needs an ADR. ccu-lsp does not complete `{ .field` inside a `style:` argument (ccu-lsp side).

- qbed steps 1-5 done (agy 6542671..6b572a4, handoff `handoff_2026-12-08-step5b.md`, agy pane `f9f008` idle). The LSP client and JSON-RPC stay in qbed (ADR-0031: the language server client lives in qbed), not the kit.
- Branch `fix/format-checked-wrappers` (CI: all green but the last run): `@format(1)` on `Cx.textf`, VMEM_TEMP in every test target (trap-on-wrap tried: stops at FNV hashing, std's too, dropped), AppKit/Metal constants from std, `defer catch` cleanups, small std rewrites, InspectorTab labels, ADR-0032 + `qbui::sx()` style chains (`Sx { inline Style style; }`, a method per field, `.row/.col/.center`).
- Branch `feat/readable-inspector` on top (pushed, CI pending): MOUSE_POINTER_CLICK icon; inspector with two panes + splitter, element tree (rows two deep open, fold arrows, hover outlines via `App.inspected` in `draw_pick`), pick reveals/selects (`App.picked` is now a key), search field (core-only text input), box model + `qbui::describe_style` (unit test ticks REQ-APP-005's last criterion). Checked by a headless render, not yet in a real window: the other three criteria need a look in examples/editor.

## Next

1. Fast-forward main to `feat/readable-inspector` after CI; user to try Cmd+Option+J in examples/editor or qbed, then tick REQ-APP-005's criteria.
2. Docking by drag (REQ-APP-004, qbed step 6): ADR first (dock tree, drop targets, saved layout).
3. REQ-APP-003 file watching (workspace member without qbui).
4. Later: core/task.c3 pool → std ThreadPool; dlsym loaders via @tag reflection; interfaces for fn ptr + void* hooks (ADRs).
