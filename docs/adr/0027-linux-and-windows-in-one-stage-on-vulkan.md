# ADR-0027: Linux and Windows in one stage, on Vulkan, with own X11 and Win32 window layers

- Status: Accepted
- Date: 2026-12-06

## Context

After v0.5 (ADR-0026), the Linux backend (v0.6) and the Windows backend (v0.7) remain. ADR-0006 planned Vulkan on Linux and Direct3D 11 on Windows, and rejected Vulkan on Windows as several times the work of Direct3D 11; that comparison assumed a Windows renderer written on its own. ADR-0026 left the window layer of both open, pending a look at `std::gfx` (c3c 0.8.6).

`std::gfx` 0.8.6 creates its X11 input context with `XIMPreeditNothing | XIMStatusNothing`, does not handle `WM_IME_*` messages on Win32, and has no text-input protocol on Wayland, so it cannot show or place the text an input method is composing. Japanese input (REQ-TEXT-005, REQ-TEXT-006) needs that on every OS.

## Decision

- Linux and Windows are one stage, v0.6, released together
- Both draw with one Vulkan renderer, shared by the two backends; Slang emits SPIR-V for it
- Linux starts with X11 (with XIM for input methods); it also runs on Wayland desktops through XWayland. A native Wayland layer comes later
- Each OS has its own window layer, X11 and Win32, written in C3; `std::gfx` is read as a reference, as on macOS
- Manual checks run on a Windows machine and on Linux in a VM on the Mac; CI runs the headless tests on Linux and Windows with software Vulkan (lavapipe, SwiftShader)
- Supersedes the Windows renderer of ADR-0006 (Direct3D 11) and the open question of ADR-0026
- Rejected: Direct3D 11 on Windows (a second renderer and shader target for better support of old drivers; reconsidered if Vulkan fails on machines users report); Wayland first (input methods need text-input-v3 and the window decorations are the client's, which is much more work before anything runs); `std::gfx` with IME added (as in ADR-0026, it means replacing parts of an experimental private implementation)

## Consequences

- One renderer and one shader target serve two operating systems; the Metal renderer stays for macOS
- Windows needs a Vulkan driver: GPUs without one (old Intel graphics) cannot run cubeui apps
- HiDPI on Linux follows X11 (`Xft.dpi`), with one scale for the whole screen, until the Wayland layer
- v0.7 is free; whether the editor stage moves up is decided when v0.6 is released
