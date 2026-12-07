# qbui_vulkan

The Vulkan renderer of qbui, shared by the Linux and Windows backends: it draws quads into a framebuffer, either a window's swapchain image or an offscreen image for tests. Shaders are the SPIR-V that `mise run shaders` writes from `tools/shaders/`. The Vulkan loader (`libvulkan.so.1`, `vulkan-1.dll`) is opened at run time.

```sh
c3ro test -p vulkan   # headless image tests against test/reference; Linux and Windows only
```

On a Mac the tests run in a Linux container with lavapipe (`mesa-vulkan-drivers`).
