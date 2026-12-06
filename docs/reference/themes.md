# Themes

A theme is a set of named colors and sizes that styles refer to. Render code that takes its colors from the theme changes its look when the theme changes, with no other change.

```c3
fn void Card.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .p = t.space * 2, .rounded = t.radius, .bg = t.surface, .border = 1, .border_color = t.border }) {
		cx.text(self.title, { .color = t.text });
		cx.text(self.note, { .color = t.muted, .font_size = t.font_size_small });
	};
}
```

## Theme fields

| Field | Meaning |
|---|---|
| `background` | The window |
| `surface` | Panels and cards on the background |
| `popover` | Menus, popups and tooltips above the rest |
| `text` | Body text |
| `muted` | Secondary text |
| `primary` | Accents and primary buttons |
| `on_primary` | Text on `primary` |
| `border` | Borders and dividers |
| `hover` | The background of a row or button under the pointer |
| `selection` | Selected text, translucent over it |
| `focus` | The ring around the focused control |
| `danger` | Errors and destructive actions |
| `on_danger` | Text on `danger` |
| `warning` | Warnings |
| `success` | Success |
| `shadow` | The `Shadow` under menus, popups and tooltips; its color moves with the others |
| `space` | The spacing unit in logical pixels (4); multiply it for larger gaps |
| `radius_small` | Corner radius of small parts: badges, checkboxes, scroll thumbs (2) |
| `radius` | Corner radius of controls (4) |
| `radius_large` | Corner radius of panels, cards and dialogs (8) |
| `font_size_small` | Captions, tooltips and line numbers (11) |
| `font_size` | Body text size (13) |
| `font_size_large` | Headings and titles (17) |
| `dark` | Light text on dark colors; true in `DARK` |

`qbui::LIGHT` (dark text on light surfaces) and `qbui::DARK` (light text on dark surfaces) are built in. A new App shows `LIGHT` or `DARK` as the system appearance asks (see below). A theme of your own is a `Theme` literal, or one of these with changes: `{ ...qbui::DARK, .primary = qbui::rgb(0xf38ba8) }`.

## Switching themes

```c3
cx.app.set_theme(qbui::DARK);                    // colors move over 200 ms
cx.app.set_theme(my_theme, qbui::ms(400));       // over 400 ms
cx.app.set_theme(qbui::LIGHT, qbui::ms(0));    // at once
```

`set_theme` moves the colors from the old theme to the new one over the duration (`THEME_TRANSITION`, 200 ms, by default); sizes change at once. While it moves, every view renders again on each frame. A theme with the same colors applies at once. After `set_theme` the App no longer follows the system appearance.

A light/dark button reads the theme it is in:

```c3
fn void Gallery.toggle_theme(&self, Cx* cx) => cx.app.set_theme(cx.theme().dark ? qbui::LIGHT : qbui::DARK);
```

The window is filled with `background` where the root element has no `.bg` of its own, except in windows opened with `.transparent = true`.

## Following the system appearance

A new App shows `LIGHT` or `DARK` as the operating system's appearance asks, when `run` starts and whenever the appearance changes, until `set_theme` picks a theme. To follow it again, or with a pair of your own:

```c3
app.follow_system_theme();                    // LIGHT or DARK again
app.follow_system_theme(my_light, my_dark);   // your own pair
```
