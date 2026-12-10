# qbui

A GPU-accelerated UI library for [C3](https://c3-lang.org), in the spirit of [gpui](https://github.com/zed-industries/zed/tree/main/crates/gpui).

- **Easy to write**: Tailwind-like styles as struct literals, element trees as macros
- **Easy to maintain**: state in entities reached through handles, one-way dependencies between modules
- **Easy to debug**: the element tree, layout, entity state and messages can be observed
- **Light and fast**: a small binary, few dependencies, GPU drawing
- **Cross-platform**: native backends on macOS, Linux and Windows

Status: v0.10.0 ([release notes](https://github.com/narusenia/qbui/releases/tag/v0.10.0)), on native backends for macOS (Cocoa and Metal, text by CoreText), Linux (X11 and Vulkan, text by FreeType and fontconfig) and Windows (Win32 and Vulkan, text by DirectWrite): windows (framed, frameless, transparent title bar), styled boxes, text in any script the system has a font for, PNG images, scrolling, pointer and keyboard input, text fields with Japanese input methods, background tasks, timers, global state, nested views, animation (tweens, springs, timelines, style transitions), light and dark themes that follow the system, drag and drop (with files from the system on macOS and Linux), several windows, vector paths, SVG icons and canvases, custom shader elements written in Slang, debugging overlays and an inspector; for editors, a rope text buffer, styled text runs, popups, menu bars and context menus, file dialogs, file watching, and a kit of components (a multi-caret code editor with a language server client, a dock, a command palette, a file tree, toasts, text fields, buttons, selects, sliders, split panes and more) whose behavior `kit::headless` also gives to controls of an app's own look. See [docs/requirements/overview.md](docs/requirements/overview.md) and [docs/implementation/roadmap.md](docs/implementation/roadmap.md).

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
		cx.box({ .w = cx.tween(8 + self.count * 24f, qbui::ms(200)), .h = 24, .bg = ... });
	};
}
```

- State lives in entities; events run methods or arrive as messages (`update`), not closures
- One context type, `Cx`
- The element tree is rebuilt on each render in a per-frame arena, so there is nothing to free

## Layout

The repository is a [c3ro](https://github.com/narusenia/c3ro) workspace:

| Member | Content |
|---|---|
| `libs/qbui/` | The library applications add: the core, the kit and the platform's default backend, with `app.open_window` |
| `libs/core/` | The core (`qbui_core`): App, entities, element tree, styles, input, animation, debugging |
| `libs/kit/` | Components (`qbui_kit`, module `qbui::kit`): buttons, choices, sliders, selects, lists, tabs, tooltips, dialogs, the text field, the code editor and the menu bar, built on the core's public API |
| `libs/flex/` | The flex layout engine; does not import qbui, so it can be split out |
| `libs/text/` | Fonts, shaping and the glyph atlas; does not import qbui, so it can be split out |
| `libs/lucide/` | The Lucide icons (`qbui_lucide`, module `qbui::lucide`, so `import qbui;` reaches `Lucide.X`), under their ISC and MIT licences; no dependencies, so it can be used without the rest of qbui |
| `libs/rope/` | The text buffer of the editor: a rope with undo and redo; does not import qbui, so it can be split out |
| `libs/synx/` | Stackful coroutines with a scheduler per thread, structured children, cancelling, timers, futures and channels, on stacks with a guard page switched by assembly on arm64 and x64; does not import qbui, so it can be split out |
| `libs/e3ct/` | Failure, ownership and temporary lifetimes made visible, with checks in builds with safety checks; does not import qbui, so it can be split out |
| `libs/backend/macos/` | The macOS backend (Cocoa windows and events, Metal); the default on macOS |
| `libs/backend/vulkan/` | The Vulkan renderer that the Linux and Windows backends share |
| `libs/backend/linux/` | The Linux backend (X11 windows and events, XIM, on the Vulkan renderer); the default on Linux |
| `libs/backend/windows/` | The Windows backend (Win32 windows and events, IMM, on the Vulkan renderer); the default on Windows |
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
| `examples/dnd/` | Cards dragged between columns that light up when they can take them, and files dropped from the file manager: `c3ro run -p dnd` |
| `examples/chart/` | A line chart drawn by a canvas element, with a reference image test: `c3ro run -p chart` |
| `examples/dashboard/` | Charts that follow signals, filtered by a memo and fed by a resource that loads on a worker: `c3ro run -p dashboard` |
| `examples/editor/` | A code editor with several carets, menus, a context menu, file dialogs and a question before closing with unsaved changes: `c3ro run -p editor` |
| `examples/components/` | Every component of the kit, from buttons to the editor, one page for each kind, in light and dark themes: `c3ro run -p components` |
| `examples/agent_chat/` | A chat with a scripted agent: a transcript that follows the reply, a prompt, reasoning, a tool call and streamed text: `c3ro run -p agent_chat` |
| `examples/motion/` | Balls on a timeline that bounce along curves to edit in a curve editor, with an inspector, a color picker, a gradient backdrop and an audio track on a level meter: `c3ro run -p motion` |

The first build clones HarfBuzz and builds it with CMake (`tools/recipes/`), and the first `mise run test` downloads the Noto Sans JP font (SIL OFL) into `test/fonts/` (used by the tests and some examples), so they need `cmake`, a C compiler (MSVC on Windows) and network access. On Linux the backend opens libX11, the Vulkan loader, fontconfig and FreeType at run time; on Windows it needs the Vulkan runtime (`vulkan-1.dll`), which GPU drivers install.

## Using qbui in another project

Add qbui as a c3ro git dependency (c3ro 0.7.4 or later, which picks the backend per platform and packs qbui for it on Linux and Windows). The core, flex, text and the default backend come from the same commit, and HarfBuzz is built with the recipe in this repository:

```sh
c3ro new myapp && cd myapp
c3ro add "github:narusenia/qbui@v0.10.0"
```

c3ro 0.6.0 and later run a dependency's recipe only once it is trusted: in a terminal c3ro asks about the HarfBuzz recipe, and without one (CI) it fails and prints the `"recipes"` entry to add to `c3ro.json`.

Then write `src/main.c3` as in `examples/hello/` (`import qbui;`, `app.open_window({ ... }, (Hello) { })`, `app.run()`). Text is set in the system's interface font, or load one with `app.load_font(path)` or `app.load_system_font("Hiragino Sans")`. Characters the font lacks are drawn with fonts installed on the system. The first build needs `cmake`, a C compiler and network access, as above.

To choose the backend yourself, add it by name instead of `qbui`; the core comes with it, and the code names the backend:

```sh
c3ro add "github:narusenia/qbui@v0.10.0" --name qbui_macos
```

```c3
import qbui, qbui_macos;
app.set_platform(qbui_macos::start(mem)!!);
app.add_window(app.platform.open_window({ .title = "app" })!!, root.index, root.generation);
```

The App runs on any backend that implements the core's `Platform` and `Surface` interfaces, so the rest of the application is the same. The default backend on macOS is `qbui_macos` (Cocoa and Metal), on Linux `qbui_linux` (X11 and Vulkan) and on Windows `qbui_windows` (Win32 and Vulkan).

Without c3ro, take `qbui-<version>-<target>.zip` from a [release](https://github.com/narusenia/qbui/releases): `macos-aarch64` (from v0.2.0), `linux-x86_64` and `windows-x86_64` (from v0.7.0). Its `lib/qbui.c3l` holds every qbui library with HarfBuzz built in, so it is the only dependency:

```json
{
  "dependency-search-paths": [ "lib" ],
  "dependencies": [ "qbui" ]
}
```

`mise run package:release` writes the same zip from a checkout.

## Development

```sh
mise install          # c3c 0.8.6 and c3ro 0.7.4
mise run build        # build every member
mise run fonts        # download the bundled font (also run by `mise run test`)
mise run test         # unit tests, then the format, boundary, shader and release checks
mise run test:examples  # run every example as its README says; each draws a frame and exits
mise run bench        # binary size, start-up time, peak memory and frame time
mise run fmt          # format the C3 sources
```

qbui logs through `std::core::log` under the categories `qbui`, `text`, `macos`, `linux`, `windows` and `vulkan`. Set `QBUI_LOG` to `verbose`, `debug`, `info`, `warn` (the default) or `error`:

```sh
QBUI_LOG=info c3ro run counter   # window, GPU driver and font loading
QBUI_LOG=debug c3ro run counter  # also resizes and buffer growth
```

Agents and contributors start at [AGENTS.md](AGENTS.md).

## License

Dual-licensed under MIT ([LICENSE-MIT](LICENSE-MIT)) or Apache-2.0 ([LICENSE-APACHE](LICENSE-APACHE)).
