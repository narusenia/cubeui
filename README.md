# cubeui

A GPU-accelerated UI library for [C3](https://c3-lang.org), in the spirit of [gpui](https://github.com/zed-industries/zed/tree/main/crates/gpui).

- **Easy to write**: Tailwind-like styles as struct literals, element trees as macros
- **Easy to maintain**: state in entities reached through handles, one-way dependencies between modules
- **Easy to debug**: the element tree, layout, entity state and messages can be observed
- **Light and fast**: a small binary, few dependencies, GPU drawing
- **Cross-platform**: macOS first, then Linux and Windows with native backends

Status: v0.5.0 ([release notes](https://github.com/NaruseNia/cubeui/releases/tag/v0.5.0)), macOS only, on a native Cocoa and Metal backend with CoreText (SDL3 remains as an alternative backend): windows (framed, frameless, transparent title bar), styled boxes, text in any script the system has a font for, PNG images, scrolling, pointer and keyboard input, text fields with Japanese input methods, background tasks, timers, global state, nested views, animation (tweens, springs, timelines, style transitions), light and dark themes that follow the system, drag and drop (with files from the system), several windows, vector paths, SVG icons and canvases, custom shader elements written in Slang, debugging overlays and an inspector. See [docs/requirements/overview.md](docs/requirements/overview.md) and [docs/implementation/roadmap.md](docs/implementation/roadmap.md).

To build an app, start with the [reference](docs/reference/README.md).

## The shape of the API

A shortened `examples/counter`:

```c3
struct Counter { int count; }

// handlers are methods; the counter renders again after each
fn void Counter.inc(&self, Cx* cx) => self.count++;
fn void Counter.dec(&self, Cx* cx) => self.count--;

const Style BUTTON = { .w = 48, .h = 48, .rounded = 12, .align = CENTER, .justify = CENTER, .bg = ..., .hover = { .bg = ... } };

fn void Counter.render(&self, Cx* cx) {
	cx.@div({ .gap = 12, .p = 40 }) {
		cx.@div(BUTTON, cx.on_click(&Counter.dec)) {
			cx.text("−");
		};
		cx.textf("%d", self.count, style: { .font_size = 32 });
		cx.@div({ ...BUTTON, .w = 64 }, cx.on_click(&Counter.inc)) { // a constant style, splatted and changed
			cx.text("+");
		};
		// moves to its new width over 200 ms whenever the count changes
		cx.box({ .w = cx.tween(8 + self.count * 24f, cubeui::ms(200)), .h = 24, .bg = ... });
	};
}
```

- State lives in entities; events run methods or arrive as messages (`update`), not closures
- One context type, `Cx`
- The element tree is rebuilt on each render in a per-frame arena, so there is nothing to free

## Layout

The repository is a [c3ro](https://github.com/NaruseNia/c3ro) workspace:

| Member | Content |
|---|---|
| `cubeui/` | The library applications add: the core and the platform's default backend, with `app.open_window` |
| `core/` | The core (`cubeui_core`): App, entities, element tree, styles, input, animation, debugging |
| `flex/` | The flex layout engine; does not import cubeui, so it can be split out |
| `text/` | Fonts, shaping and the glyph atlas; does not import cubeui, so it can be split out |
| `backend/macos/` | The macOS backend (Cocoa windows and events, Metal); the default on macOS |
| `backend/sdl3/` | The SDL3 backend (window, events, GPU), the default up to v0.4 |
| `examples/hello/` | Opens a window with text and rounded, bordered and shadowed boxes: `c3ro run -p hello` |
| `examples/counter/` | Buttons that send messages to an entity, under a transparent title bar: `c3ro run -p counter` |
| `examples/frameless/` | A window without a frame, moved by its top bar: `c3ro run -p frameless` |
| `examples/shader/` | A panel filled by a custom Slang shader that changes over time: `c3ro run -p shader` |
| `examples/text_demo/` | English and Japanese paragraphs that wrap to the window, scripts drawn with installed fonts, and an ellipsis: `c3ro run -p text_demo` |
| `examples/scroll/` | A long list in a scroll region that clips its rows, with the wheel, the scroll bar and the keyboard: `c3ro run -p scroll` |
| `examples/style/` | Every style property (overlays, ellipsis, fade and transitions included), light and dark themes, and the layout overlay on Cmd+Option+I: `c3ro run -p style` |
| `examples/image/` | A PNG drawn at its own size and scaled: `c3ro run -p image` |
| `examples/views/` | A board that places three counter views, each rendering on its own, and a global they all read: `c3ro run -p views` |
| `examples/input/` | Text fields with focus, Tab, pointer and word selection, undo, the clipboard and Japanese input: `c3ro run -p input` |
| `examples/tasks/` | Heavy work on worker threads or a pool, with a timer, while the window keeps answering: `c3ro run -p tasks` |
| `examples/anim/` | Tweens, a spring, a timeline, rows that grow in, shrink out and slide when shuffled, hover transitions and theme colors that move: `c3ro run -p anim` |
| `examples/dnd/` | Cards dragged between columns that light up when they can take them, and files dropped from Finder: `c3ro run -p dnd` |
| `examples/chart/` | A line chart drawn by a canvas element, with a reference image test: `c3ro run -p chart` |

The first build clones SDL3 and HarfBuzz and builds them with CMake (`recipes/`), and the first `mise run test` downloads the Noto Sans JP font (SIL OFL) into `assets/fonts/`, so they need `cmake`, a C compiler and network access.

## Using cubeui in another project

Add cubeui as a c3ro git dependency (c3ro 0.5.0 or later). The core, flex, text and the default backend come from the same commit, and HarfBuzz is built with the recipe in this repository:

```sh
c3ro new myapp && cd myapp
c3ro add "github:NaruseNia/cubeui@v0.5.0"
```

c3ro 0.6.0 and later run a dependency's recipe only once it is trusted: in a terminal c3ro asks about the HarfBuzz recipe, and without one (CI) it fails and prints the `"recipes"` entry to add to `c3ro.json`.

Then write `src/main.c3` as in `examples/hello/` (`import cubeui;`, `app.open_window({ ... }, (Hello) { })`, `app.run()`). Text is set in the system's interface font, or load one with `app.load_font(path)` or `app.load_system_font("Hiragino Sans")`. Characters the font lacks are drawn with fonts installed on the system. The first build needs `cmake`, a C compiler and network access, as above.

To choose the backend yourself, add it by name instead of `cubeui`; the core comes with it, and the code names the backend:

```sh
c3ro add "github:NaruseNia/cubeui@v0.5.0" --name cubeui_sdl3
```

```c3
import cubeui, cubeui_sdl3;
app.set_platform(cubeui_sdl3::start(mem)!!);
app.add_window(app.platform.open_window({ .title = "app" })!!, root.index, root.generation);
```

The App runs on any backend that implements the core's `Platform` and `Surface` interfaces, so the rest of the application is the same. The default backend on macOS is the native one, `cubeui_macos` (Cocoa and Metal), and on Linux `cubeui_linux` (X11 and Vulkan); `cubeui_sdl3` needs the SDL3 recipe as well. Windows follows in v0.6, on Vulkan.

Without c3ro, take `cubeui-<version>-macos-aarch64.zip` from a [release](https://github.com/NaruseNia/cubeui/releases) (from v0.2.0). Its `lib/cubeui.c3l` holds every cubeui library with HarfBuzz built in, so it is the only dependency:

```json
{
  "dependency-search-paths": [ "lib" ],
  "dependencies": [ "cubeui" ]
}
```

`mise run package:release` writes the same zip from a checkout.

## Development

```sh
mise install          # c3c 0.8.6 and c3ro 0.7.0
mise run build        # build every member
mise run fonts        # download the bundled font (also run by `mise run test`)
mise run test         # unit tests, then the format, boundary, shader and release checks
mise run test:examples  # run every example as its README says; each draws a frame and exits
mise run bench        # binary size, start-up time, peak memory and frame time
mise run fmt          # format the C3 sources
```

cubeui logs through `std::core::log` under the categories `cubeui`, `text` and `sdl3`. Set `CUBEUI_LOG` to `verbose`, `debug`, `info`, `warn` (the default) or `error`:

```sh
CUBEUI_LOG=info c3ro run counter   # window, GPU driver and font loading
CUBEUI_LOG=debug c3ro run counter  # also resizes and buffer growth
```

Agents and contributors start at [AGENTS.md](AGENTS.md).

## License

Dual-licensed under MIT ([LICENSE-MIT](LICENSE-MIT)) or Apache-2.0 ([LICENSE-APACHE](LICENSE-APACHE)).
