# Icons and canvases

Icons are small vector images from SVG that draw like text, in one color. Canvases are elements a method draws into with paths, rectangles and text, for charts and other shapes that come from data.

## Icons

```c3
cx.icon(IconName.CHECK, { .color = cx.theme().primary });   // as large as the text around it
cx.icon(IconName.CHEVRON_RIGHT, { .w = 16 });                // 16 x 16, in the text color
```

An icon element is a square the size of its text unless the style sets `w` or `h`; with one of them, the other follows the icon's view box. It draws in the style's `color`, else its ancestors' text color, so a button's label color reaches the icon in it.

| Value | What it is |
|---|---|
| `IconName.CHECK`, `CLOSE`, `PLUS`, `MINUS`, `CHEVRON_UP`, `CHEVRON_DOWN`, `CHEVRON_LEFT`, `CHEVRON_RIGHT` | The icons qbui ships, 24 x 24 strokes 2 units wide |
| `Lucide.FOLDER`, `FILE`, `PANEL_LEFT`, `SEARCH`, … | Icons from Lucide for application chrome (file trees, tabs, palettes), each named as its Lucide icon; `examples/components` shows them all. They live in the member `libs/lucide/` (library `qbui_lucide`, module `qbui::lucide`), which `import qbui;` reaches; their licence text is at the top of `libs/lucide/src/lucide.c3` |
| A value of your own icon enum | See below |
| `Icon` from `app.icon(svg)` or `app.load_icon(path)` | One icon read at run time; fails with `ICON_UNREADABLE` when the SVG has no path qbui reads |

### Icon sets as enums

An enum whose values hold SVG text in a field named `svg` is a set of icons. `$embed` puts each file into the program when it is built:

```c3
enum AppIcon : (String svg) {
	INBOX { $embed("icons/inbox.svg") },
	SEND { $embed("icons/send.svg") },
}

cx.icon(AppIcon.INBOX, { .w = 20 });
```

Each icon is read the first time it is drawn and kept until the App is freed.

### Icons as values

Components and their items take an `Icon` (a button's `icon`, a tab's, a palette item's). `qbui::icon(value)` makes one from a value of any icon enum, and returns an `Icon` as it is:

```c3
kit::icon_button(cx, qbui::icon(Lucide.PANEL_LEFT), cx.on_click(&Main.toggle_sidebar));
TabItem tab = { .id = 1, .label = "main.c3", .icon = qbui::icon(Lucide.FILE_CODE) };
```

The zero `Icon` is no icon and draws nothing; `icon.is_empty()` tells. An `Icon` made from an enum value holds its SVG text and is read the first time it is drawn, so the text must live as long as the App, as enum constants and `$embed`ded files do.

### What SVG is read

The `viewBox` of `<svg>`, and every `<path>` with its `d` (all path commands, arcs included), `<circle>`, `<ellipse>`, `<rect>` (with `rx` and `ry`), `<line>`, `<polyline>` and `<polygon>`, each with `fill` (`none` or anything else), `fill-rule` (`nonzero`, `evenodd`), `stroke` and `stroke-width`. These attributes on `<svg>` or a `<g>` apply to every shape inside, as icon sets such as Lucide write them. Transforms, `<use>`, CSS and colors are not read. Strokes have round joins and ends.

Icons are rasterized on the CPU at the size they are drawn, once per size, into the same atlas as glyphs.

## Canvases

`cx.canvas(style, &T.draw)` places an element; after layout, `draw` of the rendering entity draws into it with a `Canvas` the element's size. Coordinates are logical pixels from the element's top-left corner, and everything is cut to the element.

```c3
struct Sparkline {
	float[] values;
}

fn void Sparkline.render(&self, Cx* cx) {
	cx.canvas({ .w = 120, .h = 32 }, &Sparkline.draw);
}

fn void Sparkline.draw(&self, Canvas* c) {
	float step = c.width / (self.values.len - 1);
	foreach (i, v : self.values) c.line_to(i * step, c.height * (1 - v)); // the first one starts the path
	c.stroke(c.theme.primary, 1.5f);
}
```

The method takes `(&self, Canvas* c)`, or `(&self, Canvas* c, Arg arg)` with the argument given to `cx.canvas`. A function of no entity draws too, taking the canvas first and one argument: `cx.canvas({ .w = 20, .h = 20 }, &draw_ring, ring)` with `fn void draw_ring(Canvas* c, Ring ring)`, as components without state, such as the kit's spinner, do. A canvas has no `Cx`; `c.theme` is the App's theme, and anything else it needs from render comes as the argument.

| Call | What it does |
|---|---|
| `c.width`, `c.height` | The element's size |
| `c.theme` | The App's theme |
| `c.move_to(x, y)`, `c.line_to(x, y)` | Start a contour; a straight line, or the start of the path when it is empty |
| `c.quad_to(cx, cy, x, y)`, `c.curve_to(c1x, c1y, c2x, c2y, x, y)` | Quadratic and cubic Beziers |
| `c.arc(cx, cy, r, start, end)` | A circular arc; angles in radians grow clockwise |
| `c.circle(cx, cy, r)` | A closed circle, as a contour of its own |
| `c.close()` | A line back to the contour's start |
| `c.fill(color, rule = NONZERO)` | Fill the path; `EVEN_ODD` leaves holes where contours nest |
| `c.stroke(color, width = 1)` | Stroke the path, with round joins and ends |
| `c.begin_path()` | Forget the path, to build the next one; `fill` and `stroke` keep it, so one path can be filled and then stroked |
| `c.rect(x, y, w, h, color, radius = 0)` | A rectangle |
| `c.text(s, x, y, color, size = 0)` | One line of text with its top-left corner at (x, y); size 0 is the theme's body size |
| `c.text_width(s, size = 0)` | The width of that line |

A canvas draws again every frame the window draws, at no rasterizing cost: fills become triangles and strokes line segments on the GPU. `examples/chart` draws a line chart this way.

## Paths

`Path` holds the same contours outside a canvas (`init(allocator)`, `move_to`, `line_to`, `quad_to`, `curve_to`, `arc`, `circle`, `arc_to` for SVG arcs, `close`, `free`). `path.flatten(&polyline, scale, offset, flatness)` turns it into straight lines, which `stroke_outline`, `triangles` and `rasterize` build on.
