# text_demo

English and Japanese paragraphs that wrap to the window; resize it to move the wrap points. Japanese breaks between characters and keeps closing punctuation off the start of a line. A line in a narrow box ends with an ellipsis. Korean, Thai and Hebrew are not in the bundled font, so they come from fonts installed on the system (macOS only for now).

```sh
mise run fonts           # once, for the bundled font
c3ro run -p text_demo    # from the repository root
```
