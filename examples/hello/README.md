# hello

Opens a window with the default backend and draws a line of text and three boxes: rounded, bordered, and shadowed. Close the window to quit; the exit status is 0, or 1 when the window cannot be opened. Text is set in the system's interface font, as no font is loaded.

```sh
c3ro run -p hello   # from the repository root
```

The first build clones HarfBuzz and builds it with CMake (`tools/recipes/`), so it needs `cmake`, a C compiler and network access.
