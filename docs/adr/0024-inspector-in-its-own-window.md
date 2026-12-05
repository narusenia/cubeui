# ADR-0024: The inspector opens in a window of its own, on public multiple windows

- Status: Accepted
- Date: 2026-12-05

## Context

REQ-DBG-007 asks for an inspector that shows entities, messages and the source lines of elements. An App opens one window. A panel in that window would narrow the application while it is inspected and change its layout.

## Decision

- The inspector is a window of its own, opened and closed with a key in debug builds, and written with cubeui
- Multiple windows become public API for it (REQ-CORE-013, moved from REQ-FUT-004): `app.open_window(options, root)`; each window has its own root view, focus, hovering and frame, and shares the App's entities and globals
- The App ends when its last window closes
- Rejected: a panel in the application's window (it changes the layout being inspected)
- Rejected: a second window for the inspector only (the same work as public windows, with nothing for applications)
- Rejected: an external tool over a socket (another program to ship and keep in step)

## Consequences

- Input, focus, the layout overlay and frame scheduling move from the App to each window
- Backends open, track and close several windows
- The inspector is not in release builds (REQ-DBG-008)
