# Handoff 2026-12-10: API review for v0.10

- Reviews of v0.9 and v0.10 so far (codex and agy) found 29 bugs; all fixed with tests, on main at aebf9cf.
- The user approved the API changes 1 to 6 below. Items not done: copying borrowed slices by default (charts), `qbui::run(...)` and shorter menu items. Not planned: renaming memo/effect, rebuilding headless/skin/look, removing `Sx` (kept as an alternative to `Style` literals for those who prefer a chain).

## Breaking changes for the v0.10 release notes

- `cx.watch` / `cx.unwatch` are now `cx.watch_path` / `cx.unwatch_path` (and `Handle.watch_path`).
- `Handle.get(ctx)` returns `Type*` and stops the app on a stale handle: drop the `!!`. `Handle.try_get(ctx)` gives the optional, for `if (try x = h.try_get(cx))` and `@catch`. `Handle.peek` likewise returns `Type*`.
- `Handle.@change` is gone: `h.edit(ctx)` returns the entity and renders it, and the views that read it, again (`self.editor.edit(cx).wrap = true;`).
- `entity::Handle`, `entity::create`, `entity::current` and `entity::STALE_HANDLE` are now `Handle` (or `qbui::Handle`), `qbui::create`, `qbui::current` and `qbui::STALE_HANDLE`; `import qbui::entity` is no longer needed.
- Core types only the core names are private (`Computed`, `Timer`, `Clip`, `Segment`, `EventHandler` and others).
- Kit renames: `Chart` to `ChartView` (kit and headless), `Track` to `TimelineTrack`, and in `kit::lsp` `Position`, `Range`, `Location` to `LspPosition`, `LspRange`, `LspLocation`.
- Component notifications take a handler's arguments: `self.volume.on_change(cx, &Main.volume_changed)` in place of `self.volume.on_change(cx, cx.handler(&Main.volume_changed))`; an `On` still works.
- `kit::curve_editor`, `kit::timeline_view` and `kit::node_editor` take the App or a Cx and a `PanZoom` value instead of a handle: `kit::curve_editor(app, kit::pan_zoom(120, flip_y: true), frame: 1.0 / 30)`; each has a default view. The editor releases the view with itself.

## Additions

- `cx.own(value)` makes an entity released with the entity of `cx`; `cx.adopt(handle)` does the same for one made before. Components adopt the entities their constructors made (color picker, prompt input, command palette, the editors' views).
- `cx.on_pointer(...)` is `on_pointer_down`, `on_pointer_move` and `on_pointer_up` with one method.

## Next

- qbed (agy) needs the renames above when it moves past `v0.8.5`; the user deferred that.
- v0.10 still to do: `examples/dashboard`, the synx spike and coroutines (REQ-SYNX-001, 002), REQ-CORE-018; e3ct beside it.
