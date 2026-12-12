# qbui_vulkan

The Vulkan renderer of qbui, shared by the Linux and Windows backends: it draws quads into a framebuffer, either a window's swapchain image or an offscreen image for tests. Shaders are the SPIR-V that `mise run shaders` writes from `tools/shaders/`. The Vulkan loader (`libvulkan.so.1`, `vulkan-1.dll`) is opened at run time.

```sh
c3ro test -p vulkan   # headless image tests against test/reference
```

On a Mac the tests run on MoltenVK (`brew install molten-vk vulkan-loader`) when asked for: `c3ro test -p vulkan -- -D VULKAN_ON_MACOS`. The images with text keep their own `.macos.ppm` references, as Windows keeps `.windows.ppm` ones; the rest are shared. They also run in a Linux container with lavapipe (`mesa-vulkan-drivers`).

An app that renders with Vulkan itself gives qbui its device through `App.set_external_gpu` with a pointer to an `ExternalGpu`, and its images (a `VkImageView` in `SHADER_READ_ONLY_OPTIMAL` layout, submitted to the same queue before the frame) through `cx.external_texture`.
