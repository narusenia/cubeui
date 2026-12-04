# hello

Opens a window with the SDL3 backend and draws a line of text and three boxes: rounded, bordered, and shadowed. Close the window to quit; the exit status is 0, or 1 when the window or the font cannot be opened.

Run `mise run fonts` once first to download the font.

```sh
c3ro run -p hello   # from the repository root
```

The first build clones SDL3 and builds it with CMake (`recipes/sdl3.lua`), so it needs `cmake`, a C compiler and network access.

The `hello_release` target is the same program built with `-O2`; `mise run check:release` uses it to check that release builds leave out the debugging tools.
