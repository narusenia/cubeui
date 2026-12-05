# chart

A line chart of twelve monthly values, drawn by a canvas element: the render places the canvas, and after layout a method of the chart draws the grid, the labels, the shaded area under the line, the line and its points into it at whatever size the window gives it. The colors come from the theme, which the render passes to the drawing method as its argument.

```sh
mise run fonts      # once, downloads the font
c3ro run -p chart   # from the repository root
```

`test/render_test.c3` draws the chart offscreen and compares it with `test/chart.ppm`. After an intended change, run `CUBEUI_UPDATE_REFERENCE=1 mise run test` and look at the new image.
