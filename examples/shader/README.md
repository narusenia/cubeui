# shader

A panel filled by a custom fragment shader, `shaders/gradient.slang`: a diagonal gradient between two colors that sways with time. The shader defines `custom` after including `shaders/cubeui.slang` from the repository root; `mise run shaders` turns it into `src/shaders/gradient.c3`, the `ShaderSource` the App adds with `app.shader`.

```sh
c3ro run -p shader   # from the repository root
```

`test/render_test.c3` draws the panel offscreen 1.5 s into the App's time and compares it with `test/shader.ppm`. After an intended change, run `CUBEUI_UPDATE_REFERENCE=1 mise run test` and look at the new image.
