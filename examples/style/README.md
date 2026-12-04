# style

Shows every style property, one section each, in a page that scrolls. The button in the header switches between the light and dark themes. Press Cmd+Option+I to draw the layout overlay: an outline around every element and the frame statistics in the top-left corner.

```sh
mise run fonts      # once, downloads the font
c3ro run -p style   # from the repository root
```

`test/layout_test.c3` compares the laid-out tree with `test/layout.txt`. After an intended change, run `CUBEUI_UPDATE_REFERENCE=1 mise run test` and review the new snapshot.
