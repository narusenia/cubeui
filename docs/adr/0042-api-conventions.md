# ADR-0042: API conventions: notifications on handles, allocators by position, Cx as the app's door, deprecation by forwarding

- Status: Accepted
- Date: 2026-12-08

## Context

An API review of qbui, read against qbed, found the same thing done several ways:

- Components told the app what the user did through free functions with different names and shapes: `kit::on_change(cx, handle, on)`, `kit::on_palette_dismiss`, `kit::on_dock_close`, `kit::on_completion_asked`, `kit::on_hover_asked`, over `Kept` fields named `changed`, `dismissed`, `on_close`, `action_message` and `hover_asked`. The dock had no notification for the active document, so qbed kept a shadow of `dock.active` and synced it in seventeen places.
- `Handle.notify` returned `void?`, so every caller wrote `(void)h.notify(cx)`.
- Handlers and renders reached the App through `cx.app` for the theme, the time, the menus and text layout, and the App had about sixty public methods that only the core called.
- Allocators came first in some functions, last and required in others (`cx.choose_files(dialog, allocator)`, `qbui::dump`, `App.render_offscreen`), and in the middle of `kit::select` and `kit::list_box`.
- Toasts took ten fields as parameters; the text field and the editor had two action enums sharing twenty values; the editor's three hooks took three data pointers that apps set and cleared together.

v0.8 allows breaking changes, but qbed, a separate repository, compiles against qbui by path and should not break with each change.

## Decision

- **Notifications are methods of the component's handle**, called in the render that places the component, with a handler from `cx.handler`: `self.volume.on_change(cx, cx.handler(&Main.volume_changed))`. The names: `on_change` for every value the user changes (slider, select, list box, text field, editor, file tree, command palette, dock), and `on_dismiss`, `on_close`, `on_completion_asked`, `on_hover_asked` for the rest. They read the component with `peek`, so the caller does not render again when it changes. The `Kept` field each fills is named for the event: `changed`, `dismissed`, `close_asked`, `completion_asked`, `hover_asked`, `action_chosen`. Values set from code send nothing
- **`cx.handler(...)`** is `cx.on_click(...)` under a name for handlers that are not clicks: notifications, menu items, a toast's action, `cx.guard_close`. A typed lambda of the method's shape is a handler too
- **`Handle.notify` returns nothing**: a stale handle does nothing. Code that gets an entity, changes it and notifies uses `h.@change(cx; e) { ... }`, whose parameter type may be left out
- **Cx is the app's door**: handlers and renders reach the App through methods of `Cx` (`set_theme`, `follow_system_theme`, `now`, `frame_time`, `layout_text`, `fonts`, `menus`, `choose_menu`, `draw_context_menus`), not `cx.app`. App methods only the core calls are private functions of the core. Those that the macros of `qbui::entity` or the generic `qbui::task` call, or the core's tests call, stay public, because a submodule cannot reach `qbui`'s private functions
- **Allocator position**: a required allocator comes first, as in the standard library (`dock.save(allocator)`, `cx.paste(allocator)`); an optional one comes last, as a named default (`kit::select(options, selected, width, icons, allocator: a)`). A required allocator that came last becomes optional with the temp allocator as its default, so existing calls keep compiling (`cx.choose_files(dialog)`, `qbui::dump(root)`, `app.render_offscreen(w, h, scale)`, `kit::format_chord(text)`). `qbui::layout(root, w, h, fonts)` takes its scratch allocator after the fonts, and took the older order too while the forwards stayed
- **One value for one idea**: the toaster's handle takes a `Toast` literal (`toaster.show(cx, { .title = "Saved", .kind = SUCCESS })`, `toaster.update(cx, id, { ... })`); the text field and the editor take one `TextAction`, which the text field handles in part; the editor's hooks share `hook_data`; `Dock.add` copies its strings as `Dock.open` does
- **Deprecation by forwarding**: an old name stays as a one-line function, macro or alias that forwards to the new one, marked `@deprecated("use ...")` and saying so in its doc comment, so callers compile with a warning. Old fields that still work say so in their comment. The forwards go when qbed no longer needs them
- Rejected: a generic `on_change` in the core for any entity with a `changed` field (the core would name the kit's convention, and the method would appear on entities whose `changed` means something else); moving App internals into a `qbui::internal` module (they need the core's private functions, so the module would have to make those public); new names for functions whose required allocator came last, to put it first (two names for every function, for a rule that a default meets as well)

## Consequences

- A component's notifications are found by completing its handle, and the forms read the same across components
- qbed compiled with deprecation warnings until it moved to the new forms; what could not stay compatible is listed with the change (`TextAction.DELETE_WORD` is `DELETE_WORD_LEFT`, the action enums' ordinals changed, `kit::select` and `kit::list_box` take `icons` before `allocator`, `Handle.notify(...)!!` no longer compiles)
- The forwards, deprecated fields and the older order of `qbui::layout` were removed on 2026-12-08, once qbed built with no deprecation warnings; apps that used them change to the new forms
- `cx.app` stays public, for what Cx does not offer yet, such as a window's focus fields that qbed reads
- About twenty App methods stay public because the entity macros or the core's tests call them; the core's tests would have to move into the core's module to hide them
