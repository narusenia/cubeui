# ADR-0029: Components in their own member, kit

- Status: Accepted
- Date: 2026-12-07

## Context

The editor stage (v0.7) adds many components: the basic component library (REQ-EDIT-015), split panes and docked panels (REQ-EDIT-017), tooltips and in-app context menus on the popup layer. Until now the only component, `TextField`, lived in the core next to the elements, the layout and the input handling. Kept there, every component would grow the core, could reach into its internals, and would not show whether an application can build the same components from the public API, which REQ-EDIT-002 asks for.

## Decision

- Components go into the workspace member `kit/`: the library `qbui_kit`, module `qbui::kit` (`qbui::kit::TextField`)
- `kit/` depends on `qbui_core` and its libraries only, and uses only what an application can use: no backend, no `qbui::internal::*`; what a component lacks is added to the core's public API
- The core keeps the building blocks: elements and styles, styled text, text layout queries, scroll control, uniform lists, the popup layer, native menus and dialogs
- `qbui`, the library applications add, depends on `qbui_kit`, so applications get the components without adding another library
- `TextField` moves from the core to `kit/`
- Rejected: keeping components in the core (it grows with every component, and components could depend on internals that applications cannot use)
- Rejected: the names `ui` (`qbui_ui` repeats "ui"), `component` and `widget` (longer in every qualified name)

## Consequences

- Dependencies go examples → `qbui` → `qbui_kit`, `backend/*` → `qbui_core` → `flex`, `text`; `mise run check:deps` checks that `kit/` imports no backend
- Applications that wrote `qbui::text_field` and `TextField` write `kit::text_field` and `kit::TextField` (with `import qbui::kit`)
- The core's tests no longer cover the text field; its tests move with it
