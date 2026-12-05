# ADR-0026: Own Cocoa window layer on macOS; std::gfx re-evaluated for Linux and Windows

- Status: Accepted
- Date: 2026-12-06

## Context

v0.5 replaces SDL3 on macOS with Cocoa and Metal (ADR-0006). c3c 0.8.6 ships `std::gfx`, a port of RGFW 2.0, which could serve as the window layer on every OS without a new dependency. Compared with what the SDL3 backend uses today, `std::gfx` 0.8.6 on macOS covers window creation, size and pixel density, minimum size, waiting for events with a timeout, waking the loop from another thread, redraws during live resize, system cursors, the clipboard, drag and drop, transparent windows and a Metal layer. It lacks IME (its view does not implement NSTextInputClient and key events do not go through `interpretKeyEvents`), window hit testing (the NSEvent is not exposed), title bar control and the system theme. Its source calls it experimental until 0.8.6. The evaluation read the source; no prototype was run.

## Decision

- The macOS backend has its own Cocoa window layer, written in C3 over the Objective-C runtime; `std::gfx`'s macOS code is read as a reference
- The Metal renderer is cubeui's own, as it would be with either window layer
- `std::gfx` is evaluated again when v0.6 starts, for X11, Wayland and Win32, where it saves more work
- Rejected for macOS: `std::gfx` with IME and hit testing added on top (it means replacing methods of its private view class, which is experimental and may change with each c3c release, while it saves only the simpler parts of Cocoa: windows, the event loop and cursors)

## Consequences

- IME, hit testing, the title bar and the system theme are written once, in cubeui's own view and window classes
- The existing title bar code of the SDL3 backend can move to the Cocoa layer
- Linux and Windows may still use `std::gfx`; this ADR does not decide them
