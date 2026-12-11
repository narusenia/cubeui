# Styles and layout

A style is a `Style` struct literal with named fields, in the spirit of Tailwind classes:

```c3
cx.@div({ .flex = COLUMN, .gap = 8, .p = 16, .rounded = 12, .bg = qbui::rgb(0x313244) }) { ... };
```

Fields you leave out are zero, and zero always means "not set": no padding, no color, a size that comes from the content. Lengths are in **logical pixels**; on a Retina display one logical pixel is two physical ones.

## Method chains

`qbui::sx()` starts the same style as a chain of methods, one per field and named as it, which a language server completes from the type before each dot:

```c3
cx.@div(qbui::sx().col().center().grow(1).p(16).rounded(4).bg(qbui::rgb(0x1a1a1a)).hover({ .bg = qbui::rgb(0x2a2a2a) })) { ... };
```

- A bool field's method sets it to true without an argument: `.nowrap()`, `.focusable()`.
- `.row()` and `.col()` set `flex`; `.center()` sets `align` and `justify` to `CENTER`.
- The chain is an `Sx`, which converts to `Style`: it goes wherever a style does, and a `Style` variable can be assigned one. A constant style stays a struct literal, since a chain is a call.

## Every field

### Layout

| Field | Type | Meaning |
|---|---|---|
| `flex` | `Direction` | How children are placed: `ROW` (default) or `COLUMN` |
| `wrap` | `bool` | A row puts the children that do not fit on further lines, `gap` apart; each line justifies, grows and aligns its children on its own |
| `align` | `Align` | Where children sit across the main axis: `STRETCH` (default: they fill it), `START`, `CENTER`, `END` |
| `self_align` | `SelfAlign` | Where this element sits across its parent's main axis, over the parent's `align`: `PARENT` (default), `STRETCH`, `START`, `CENTER`, `END` |
| `justify` | `Justify` | Where children sit along the main axis: `START` (default), `CENTER`, `END`, `SPACE_BETWEEN`. Ignored while a child grows |
| `gap` | `float` | Space between children |
| `p`, `px`, `py` | `float` | Padding on all sides; `px` (left and right) and `py` (top and bottom) override `p` |
| `pt`, `pr`, `pb`, `pl` | `float` | Padding of one side (top, right, bottom, left); overrides `px`, `py` and `p` |
| `m`, `mx`, `my`, `mt`, `mr`, `mb`, `ml` | `float` | Margin, the same way |
| `w`, `h` | `float` | Width and height. A set width never shrinks |
| `min_w`, `max_w`, `min_h`, `max_h` | `float` | Limits on the size from content, growing, shrinking and stretching; 0 = no limit |
| `grow` | `float` | Share of the room left along the parent's main axis; `.grow = 1` fills it |
| `basis` | `float` | The size along the parent's main axis to start from before growing and shrinking, over `w` / `h` and the content; 0 = not set, `qbui::ZERO` = start from 0, so children with `.basis = qbui::ZERO, .grow = 1` share the room equally, as CSS `flex: 1` |
| `overlay` | `bool` | Takes no room along the parent's main axis: the next sibling starts where it does, under it. For badges and layers |
| `z` | `short` | Drawn over siblings of a lower `z` and pressed before them; siblings of one `z` keep tree order, later on top. Only among siblings, not across the tree |
| `pointer_events` | `PointerEvents` | Hit-testing behavior: `AUTO` (default), `NONE` (this element and its children let clicks, hovers, scrolls and drops pass through), or `BOX_NONE` (this element's empty area passes through while its children remain interactive — ideal for floating HUD bars) |
| `x`, `y` | `float` | Moves the element and its children after layout, without moving anything else |
| `rotate` | `float` | Turns the element and its children clockwise around its center, in degrees, after layout: they draw and take presses where they turned to, and nothing else moves |
| `scale` | `float` | Grows or shrinks the element and its children around its center after layout, as `rotate` does; 0 = 1 |

### Paint

| Field | Type | Meaning |
|---|---|---|
| `bg` | `Color` | Background color |
| `bg_gradient` | `Gradient` | Background drawn instead of `bg`: `qbui::linear_gradient(angle, stops)` (degrees, 0 = bottom to top, 90 = left to right, as in CSS) or `qbui::radial_gradient(stops)` (center outward to the edges); `stops` is a slice of `GradientStop { color, at }` with `at` from 0 to 1, at most `GRADIENT_STOPS` (8). Rounded corners and the border clip it, and transitions move its angle and stops when both gradients have the same kind and number of stops |
| `rounded` | `float` | Corner radius |
| `border` | `float` | Border width, drawn inside the element; the children are laid out inside it, as if it were added to the padding |
| `border_top`, `border_right`, `border_bottom`, `border_left` | `float` | The width of one side, over `border`; `.border_bottom = 1` alone draws a line under the element |
| `border_at` | `BorderAt` | Where the border lies: `INSIDE` the box (the default), taking room from the content; `CENTER`, across the box's edge, taking room for its inner half; `OUTSIDE`, around the box, taking no room, so changing its width never moves the content. The background stays within the box |
| `dash` | `float` | Draws the border and the outline in dashes this long, with gaps as long, measured along each edge; 0 = solid |
| `outline`, `outline_color`, `outline_offset` | `float`, `Color`, `float` | A line `outline` wide around the element, `outline_offset` outside its box, rounded with it; it takes no room and is not cut by the element's own `clip` |
| `border_color` | `Color` | Border color |
| `shadow` | `Shadow` | Drop shadow: `{ .x, .y, .blur, .color }` |
| `fade` | `float` | 0 = opaque, 1 = invisible: how far the element and its children fade, on top of their ancestors' fade |
| `hover` | `Hover` | Colors while the pointer is over the element: `{ .bg, .border_color }` |
| `pressed` | `Hover` | Colors while the left button holds the element down to click it |
| `drop_over` | `Hover` | Colors while a dragged value its `on_drop` takes is over it (see [Input](input.md#drag-and-drop)) |
| `measure` | `Measure*` | Where layout writes the element's size (`w`, `h`) and its top-left corner in the window (`x`, `y`, after moves and scrolling), for a component that sizes its parts by the room it got or draws between them; the entity renders again when the size changes, not the place. The entity keeps it, like a `Scroll` |
| `focused` | `Hover` | Colors while the element has the keyboard focus, over the hover and pressed ones; with a `border`, a focus ring |
| `clip` | `bool` | Cuts the children to the element's rounded rect |
| `transition` | `Transition` | Moves colors, fade and (with `.layout`) position and size to new values over time (see [Animation](animation.md#style-transitions)) |

### Text

These apply to `cx.text` and `cx.textf`. `color`, `font`, `font_size` and `line_height` are inherited: a text that does not set them takes them from the nearest ancestor that does.

| Field | Type | Meaning |
|---|---|---|
| `color` | `Color` | Text color; default the theme's `text` |
| `font_size` | `float` | Font size; default the theme's `font_size` |
| `font` | `FontId` | A font from `app.add_font`; default 0, the font `load_font` sets |
| `line_height` | `float` | Distance between lines, as a multiple of the font size; default: the font's own |
| `nowrap` | `bool` | One line that never wraps; spaces count in its width |
| `ellipsis` | `bool` | One line, no wider than the parent allows, cut with "…" |
| `max_lines` | `ushort` | Wrapped text: at most this many lines, the last cut with "…" when more text follows; 0 = all |

### Behavior

| Field | Type | Meaning |
|---|---|---|
| `scroll` | `Scroll*` | Makes the element a scroll region (see [Scrolling](#scrolling)) |
| `scroll_bar` | `ScrollBar` | Thumb `width`, `color` and `mode` (when the thumbs show) of a scroll region |
| `cursor` | `Cursor` | The pointer's shape over the element: `POINTER` (a hand), `TEXT`, `MOVE`, ...; `DEFAULT` = the parent's |
| `drag` | `bool` | Dragging here moves the window (for custom title bars); clickable children still get clicks |
| `focusable` | `bool` | Pressing the element, or Tab, gives it the focus |
| `takes_tab` | `bool` | While it has the focus, Tab and Shift+Tab go to its key handlers, and Ctrl+Tab and Ctrl+Shift+Tab move the focus |
| `text_caret` | `bool` | While the focused element is one of its entity's: text input is on, and input method candidates appear here |
| `key` | `ulong` | Names the element across renders wherever it is among its siblings: give list rows their item id, so transitions follow the row when the list is reordered |

## Colors

`Color` is 8-bit RGBA with straight alpha: `{ r, g, b, a }`.

```c3
Color a = qbui::rgb(0x1e66f5);        // opaque, from 0xRRGGBB
Color b = { 0x1e, 0x66, 0xf5, 128 };    // half transparent
Color c = cx.theme().primary;           // from the theme (see themes.md)
Color d = cx.theme().primary.alpha(48); // the same color, mostly transparent
```

A color with alpha 0 is "not set": the element draws no background, and a `hover` color with alpha 0 keeps the base color.

## Layout

qbui lays elements out with its own flex layout, a subset of CSS flexbox.

- A `@div` places its children in a row (`ROW`, the default) or a column (`COLUMN`), with `gap` between them and its padding around them.
- An element's size along the main axis comes from `w` / `h`, else its content. `grow` hands out the room left: two children with `.grow = 1` share it equally. They share the room left after their content, so a child with more content ends wider; give them `.basis = qbui::ZERO` too to make them the same size whatever their content. A plain 0 in `w`, `h` or `basis` means "not set"; `qbui::ZERO` writes an explicit 0.
- Across the main axis, children fill the parent (`align = STRETCH`, the default), or sit at its start, center or end at their own size.
- In a row whose children do not fit, the children without a set width shrink, and their text wraps at the narrower width; with `.wrap = true` they go on to the next line instead.
- The window's root element fills the window.

```c3
// a toolbar: a title on the left, buttons on the right
cx.@div({ .align = CENTER, .gap = 8, .px = 16, .h = 48 }) {
	cx.text("Inbox", { .grow = 1 });
	cx.@div(BUTTON) { ... };
	cx.@div(BUTTON) { ... };
};
```

Margins add space outside an element, padding inside. One side (`pl`) wins over its axis (`px`), which wins over all sides (`p`).

### Offsets and clipping

`x` and `y` move an element after layout, the way CSS `position: relative` does: it is drawn, hovered and clicked where it moved, also outside its parent, and its siblings stay where they were.

`clip` cuts the children to the element's rect, rounded corners included, without making it scroll; the parts cut off do not take clicks.

```c3
cx.@div({ .w = 64, .h = 64, .rounded = 8, .clip = true }) {
	cx.box({ .w = 64, .h = 64, .x = 24, .y = 24, .bg = GREEN }); // only the top-left part shows
};
```

## Hover and pressed

```c3
const Style BUTTON = {
	.px = 16, .h = 40, .rounded = 8, .align = CENTER,
	.bg = { 0x45, 0x47, 0x5a, 255 },
	.hover = { .bg = { 0x58, 0x5b, 0x70, 255 } },
	.pressed = { .bg = { 0x31, 0x32, 0x44, 255 } },
	.cursor = POINTER,
};
```

- `hover` applies while the pointer is over the element or any of its children.
- `pressed` applies while the left button is held down on the element or one of its children, and the pointer is still over it. It needs no click handler.
- With a `transition`, both move in and out smoothly instead of jumping.

## Scrolling

A scroll region keeps its position in a `Scroll` field of the entity that renders it:

```c3
struct List {
	Scroll scroll;
}

fn void List.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .grow = 1, .scroll = &self.scroll }) {
		for (int i = 0; i < 100; i++) cx.textf("Row %d", i, style: { .p = 8 });
	};
}
```

- The region clips its children (rounded corners included) and scrolls with the wheel or trackpad, by dragging its scroll bar, and with the keyboard (see [Input](input.md#scrolling)).
- `scroll.x` and `scroll.y` are how far it is scrolled; set them to scroll from code. `max_x` and `max_y` are set by layout, so `render` sees the values of the last frame.
- Scroll bars show only along an axis whose content does not fit. `.scroll_bar = { .width = 8, .color = ... }` changes their look.
- `.scroll_bar = { .mode = AUTO_HIDE }` shows the thumbs only while the region scrolls (by any means, code included) or the pointer is over it, and fades them out `SCROLL_BAR_FADE` (300 ms) after `SCROLL_BAR_REST` (800 ms) at rest. `.mode = HIDDEN` never shows them and leaves no track to press or thumb to drag; the wheel and keys still scroll. The default, `ALWAYS`, keeps them. The kit's tab strip and the dock's document strips take theirs from `TabStripLook.tabs` and `DockLook.document_strip`, so a look can set `.scroll_bar.mode` there.

## Shared styles

A style that several elements share is a constant. To change a few fields for one element, **splat** the constant into a new literal; later fields override it, `0` included:

```c3
const Style CARD = { .p = 16, .rounded = 12, .bg = { 0x31, 0x32, 0x44, 255 } };

cx.@div(CARD) { ... };
cx.@div({ ...CARD, .w = 240 }) { ... };               // CARD, 240 wide
cx.@div({ ...CARD, .rounded = 0, .border = 1 }) { ... }; // square corners
```

The splat must come first in the literal. It works with any value, not only constants: `{ ...self.base_style, .bg = color }`.

A function can build a style from the theme:

```c3
fn Style chip(Cx* cx) => { .px = 8, .py = 4, .rounded = 99, .bg = cx.theme().surface };

cx.@div({ ...chip(cx), .bg = cx.theme().primary }) { ... };
```
