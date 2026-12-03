# hello

Opens a window with the SDL3 backend and draws three boxes: rounded, bordered, and shadowed. Close the window to quit.

```sh
c3ro run -p hello   # from the repository root
```

The first build clones SDL3 and builds it with CMake (`recipes/sdl3.lua`), so it needs `cmake`, a C compiler and network access.
