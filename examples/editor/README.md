# editor

A code editor on the kit's `Editor`: a rope buffer with line numbers in a monospace font, several carets, selections and undo. It shows a sample, or the file given as its argument. Click to place the caret, Shift-click to select and Alt-click to add a caret; Cmd+Alt+Up and Down add carets above and below (Ctrl+Alt off macOS) and Escape keeps one. Arrows, Home and End move every caret, Shift selects, Enter, Tab and Backspace edit at each, and Cmd+Z and Cmd+Shift+Z undo and redo what one key did (Ctrl off macOS). The File menu opens and saves files through the system's dialogs (Cmd+O, Cmd+S, Cmd+Shift+S); the title shows the file and its unsaved changes, and closing with unsaved changes asks first. Code is colored as C3, and typing a word, or Ctrl+Space, lists the words of the text that complete it. A sidebar and a bottom panel with an Output tab sit beside and under the text; drag the splitters to resize them, and hide them with their Hide buttons or View > Sidebar (Cmd+B) and View > Panel (Cmd+J).

```sh
c3ro run -p editor   # from the repository root
```
