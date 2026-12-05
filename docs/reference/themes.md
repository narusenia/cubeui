# Themes

A theme is a set of named colors and sizes that styles refer to. Render code that takes its colors from the theme changes its look when the theme changes, with no other change.

```c3
fn void Card.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .p = t.space * 2, .rounded = t.radius, .bg = t.surface, .border = 1, .border_color = t.border }) {
		cx.text(self.title, { .color = t.text });
		cx.text(self.note, { .color = t.muted, .font_size = t.font_size * 0.875f });
	};
}
```

## Theme fields

| Field | Meaning |
|---|---|
| `background` | The window |
| `surface` | Panels and cards on the background |
| `text` | Body text |
| `muted` | Secondary text |
| `primary` | Accents and primary buttons |
| `on_primary` | Text on `primary` |
| `border` | Borders and dividers |
| `space` | The spacing unit in logical pixels (4); multiply it for larger gaps |
| `radius` | Corner radius of controls (2) |
| `font_size` | Body text size (13) |

`cubeui::LIGHT` (dark text on light surfaces) and `cubeui::DARK` (light text on dark surfaces) are built in. A new App starts with `LIGHT`. A theme of your own is a `Theme` literal, or one of these with changes: `{ ...cubeui::DARK, .primary = cubeui::rgb(0xf38ba8) }`.

## Switching themes

```c3
cx.app.set_theme(cubeui::DARK);                    // colors move over 200 ms
cx.app.set_theme(my_theme, cubeui::ms(400));       // over 400 ms
cx.app.set_theme(cubeui::LIGHT, cubeui::ms(0));    // at once
```

`set_theme` moves the colors from the old theme to the new one over the duration (`THEME_TRANSITION`, 200 ms, by default); sizes change at once. While it moves, every view renders again on each frame. A theme with the same colors applies at once.

## Following the system appearance

```c3
app.follow_system_theme();                    // LIGHT or DARK, as the system asks
app.follow_system_theme(my_light, my_dark);   // your own pair
```

The App shows the light or the dark theme as the operating system's appearance asks, when `run` starts and whenever the appearance changes. A later `set_theme` lasts until the appearance changes again.

To show a "dark mode" button in the right state, ask the window: `app.platform.dark()` is true when the system appearance is dark.
