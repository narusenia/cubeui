# editor

A code editor on the kit's `Editor`: a rope buffer with line numbers in a monospace font, several carets, selections and undo. It shows a sample, or the file given as its argument. Click to place the caret, Shift-click to select and Alt-click to add a caret; Cmd+Alt+Up and Down add carets above and below (Ctrl+Alt off macOS) and Escape keeps one. Arrows, Home and End move every caret, Shift selects, Enter, Tab and Backspace edit at each, and Cmd+Z and Cmd+Shift+Z undo and redo what one key did (Ctrl off macOS). The File menu opens and saves files through the system's dialogs (Cmd+O, Cmd+S, Cmd+Shift+S); the title shows the file and its unsaved changes, and closing with unsaved changes asks first. Code is colored as C3, and typing a word, or Ctrl+Space, lists the words of the text that complete it. The Explorer sits in a dock beside the text, with a toggle button in the stripe on the left; Problems and Output are sheets toggled from the stripes on the right and the bottom, which float over the text until their pin button pins them beside or under it. Drag the lines between them to resize them, and the tabs to rearrange the dock; the layout is kept for the next launch.

```sh
c3ro run -p editor   # from the repository root
```
