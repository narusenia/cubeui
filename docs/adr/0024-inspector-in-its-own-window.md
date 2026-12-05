# ADR-0024: The inspector opens in a window of its own, on public multiple windows

- Status: Accepted
- Date: 2026-12-05

## Context

REQ-DBG-007 asks for an inspector that shows entities, messages and the source lines of elements. An App opens one window. A panel in that window would narrow the application while it is inspected and change its layout.

## Decision

- The inspector is a window of its own, opened and closed with a key in debug builds, and written with cubeui
- Multiple windows become public API for it (REQ-CORE-013, moved from REQ-FUT-004): `app.open_window(options, root)`; each window has its own root view, focus, hovering and frame, and shares the App's entities and globals
- The App ends when its last window closes
- The App opens windows, after creating the root entity: `app.open_window(options, root)` then `app.run()`. The `Window` type and `cubeui::open_window` of the entry library are removed. The first `open_window` starts the default backend
- The backend interface splits in two: `Platform` for the application (events of every window, opening windows, clipboard, appearance, waking the loop, closing) and `Surface` for one window (id, size, scale, drawing, cursor, window areas, redraw, text input, closing). `Event.window` names the window an event belongs to
- All windows share one GPU device and one renderer, so the glyph and image atlases are uploaded once
- Rejected: the application opens `Window` values and hands them to `run` (each window would need its own `run` or a list the application keeps)
- Rejected: a panel in the application's window (it changes the layout being inspected)
- Rejected: a second window for the inspector only (the same work as public windows, with nothing for applications)
- Rejected: an external tool over a socket (another program to ship and keep in step)

## Consequences

- Input, focus, hovering and the root view move from the App to each window (`Window` in the core); the layout overlay, drags and frame scheduling stay with the App
- Every application's `main` changes once
- Backends open, track and close several windows
- The inspector is not in release builds (REQ-DBG-008)
