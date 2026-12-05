# input

Two text fields; the form greets the name typed into the first, because its render reads the field. Click one, or press Tab, to type into it; the field with the focus has a blinking caret. Arrows, Home and End move the caret, Shift selects, and Cmd+A, Cmd+C, Cmd+X and Cmd+V select all, copy, cut and paste (Ctrl on other systems). Click to place the caret, drag or Shift-click to select, double-click for a word and triple-click for everything; Option+arrows move by word and Option+Backspace deletes one (Ctrl off macOS); Cmd+Z undoes and Cmd+Shift+Z redoes. Japanese input methods show their composition inside the field, with the candidates by the caret.

```sh
c3ro run -p input   # from the repository root
```
