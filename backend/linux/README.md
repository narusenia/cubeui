# cubeui_linux

The Linux backend of cubeui: X11 windows (also on Wayland desktops through XWayland) drawn by the Vulkan renderer of `backend/vulkan/`, with XIM for input methods and the CLIPBOARD selection. libX11 (`libX11.so.6`) and the Vulkan loader are opened at run time.

```sh
xvfb-run -a c3ro test -p linux   # opens a window, draws and closes it; passes without DISPLAY
```

On a Mac the tests run in a Linux container with Xvfb and lavapipe (`xvfb`, `mesa-vulkan-drivers`).
