# Apps, windows and tools

## The App

`App` holds every entity, the message queue, timers, tasks, fonts, images and the theme.

```c3
App app;
app.init(mem);       // everything the App allocates comes from this allocator
defer app.free();    // waits for background tasks, then frees it all

if (catch app.open_window({ .title = "app" }, (Main) { })) return 1;
app.run();           // until the last window is closed
```

| Call | What it does |
|---|---|
| `qbui::run(options, view, allocator)` | All of the above for an app of one window whose root needs nothing from the App: returns 0, or 1 when the window cannot open (`fn int main() => qbui::run({ .title = "app" }, (Main) { });`) |
| `app.init(allocator)` | Sets up an empty App |
| `app.free()` | Calls the entities' `stop` methods, waits for running tasks, releases every entity (calling `free` methods) and frees the App |
| `app.open_window(options, view)` | Opens a window that shows the view of an entity: a handle, or a value that becomes a new entity (see [Windows](#windows)) |
| `app.run()` | Runs every open window until the last one is closed. Sleeps while nothing needs drawing |
| `app.set_root(handle)` | Makes this entity the current window's root view; for tests without a window (else: the first view that no other view places) |
| `app.time` | The frame time: time since the App started, taken at the start of each frame |

Handlers and renders reach the App through their `Cx`, not through `cx.app`: the App is set up and run from `main`, the rest of the app goes through the `Cx` it is given.

| Call on `Cx` | What it does |
|---|---|
| `cx.set_theme(theme, duration)` | Moves to another theme, as `app.set_theme` does (see [Themes](themes.md)) |
| `cx.follow_system_theme(light, dark)` | Follows the system appearance again |
| `cx.theme()` | The theme in use |
| `cx.now()` | Time since the App started, as timers see it |
| `cx.frame_time()` | The frame time, `app.time`, which every animation of the frame reads |
| `cx.layout_text(s, width, style, allocator)` | Lays text out as a text element would, for carets and hit tests |
| `cx.fonts()` | The App's fonts, for measuring |
| `cx.menus()` | The menu bar and the open context menu, for a skin that draws them |
| `cx.choose_menu(id)` | Sends the message of a menu item and closes the kit's menus |
| `cx.draw_context_menus(drawn)` | Draws context menus in the app's own look, also where the OS has them |

## Windows

```c3
Handle{Main} main = qbui::create(&app, (Main) { });
if (catch app.open_window({ .title = "app", .width = 800, .height = 600 }, main)) return 1;
Handle{Tools} tools = qbui::create(&app, (Tools) { });
if (catch app.open_window({ .title = "tools", .width = 240, .height = 400 }, tools)) return 1;
app.run();
```

`app.open_window` opens a window with the platform's default backend (Cocoa and Metal on macOS) that shows the entity's view. It fails, after logging why, when the platform refuses. The first call starts the backend; `app.free` closes it with the windows.

Every window has its own root view, focus, hovering and pointer state; the entities, globals, fonts and images are the App's, so a view may read an entity that another window shows and changes with it. Closing a window releases nothing but the window; `app.run` returns when the last one is closed. All windows run on the main thread.

| `WindowOptions` field | Meaning |
|---|---|
| `title` | The window title |
| `width`, `height` | Size in logical pixels; 0 = 800 × 600 |
| `min_width`, `min_height` | The smallest size the user can make it; 0 = no minimum |
| `fixed_size` | The user cannot resize the window |
| `transparent` | What the app leaves transparent shows the desktop |
| `always_on_top` | Stays above other windows |
| `titlebar` | `STANDARD` (the system's), `TRANSPARENT` (macOS: the content extends under a transparent title bar; the traffic lights stay), `NONE` (no frame) |
| `traffic_lights` | With a `TRANSPARENT` title bar: where the close button's top-left sits, from the window's top-left; 0 = where macOS puts it |

A window without a frame, or with a transparent title bar, is moved by elements with `.drag = true`, and a frameless one is resized at its edges:

```c3
cx.box({ .h = 36, .drag = true, .bg = t.surface }); // a title bar of your own
```

Its buttons call `cx.minimize_window()`, `cx.toggle_maximized()` (zoom on macOS) and `cx.request_close()` (through the guard) or `cx.close_window()`.

### Title, unsaved changes and closing

The root view of a window sets its title and its mark for unsaved changes, and may refuse to close while there are some:

```c3
fn void Main.render(&self, Cx* cx) {
	bool modified = self.editor.get(cx).modified();
	cx.set_title(self.name);
	cx.set_edited(modified); // a dot in the close button on macOS, `*` before the title elsewhere
	cx.guard_close(cx.handler(&Main.ask_close), when: modified);
	...
}

fn void Main.close_anyway(&self, Cx* cx) => cx.close_window();
```

- While a guard is set, the close button and quitting the app (Cmd+Q, the Dock) send its message instead of closing. `when: false`, or an `on` without a message, lets the window close again. The handler asks the user, then calls `cx.close_window()` or leaves the window open.
- Quitting closes the windows without a guard at once, and asks the others. SIGINT and SIGTERM quit the same way, once per signal: a guarded window stays open until the user answers.
- `cx.window()` is the window of the view: the one it is the root of, or the window of the event being handled.
- `cx.request_close()` asks to close the window as its close button does, through its guard, from a handler such as a title bar's close button; `app.request_close()` does the same for tests and code outside a handler.

### File dialogs

`cx.choose_files` shows the system's dialog over the window and waits until it closes. It returns the chosen paths, empty when cancelled, in the allocator given last (the temp allocator when none is):

```c3
@pool() {
	String[] paths = cx.choose_files({ .title = "Open", .extensions = { "txt", "md" } });
	if (paths.len) open_file(paths[0]);
	String[] target = cx.choose_files({ .kind = SAVE, .name = "untitled.txt" });
	String[] project = cx.choose_files({ .kind = FOLDER });
};
```

| `FileDialog` field | Meaning |
|---|---|
| `kind` | `OPEN` (files to open, the default), `SAVE` (a path to save to; the dialog asks before replacing a file) or `FOLDER` (folders, such as a project to open) |
| `title` | The dialog's title; empty = the system's |
| `directory` | Where it starts; empty = where the system chooses |
| `name` | With `SAVE`: the file name it suggests |
| `extensions` | The files it offers, without dots; empty = any |
| `multiple` | With `OPEN` or `FOLDER`: more than one (Windows picks one folder) |

The dialogs are NSOpenPanel and NSSavePanel on macOS, the common dialogs and the shell's folder dialog on Windows, and the desktop portal's FileChooser on Linux (GNOME's or KDE's own dialog).

`app.platform.dark()` tells, once a window is open, whether the system appearance is dark; the theme follows it by default (see [Themes](themes.md)).

To pick the backend by name instead of the default (`qbui_macos`, `qbui_linux` or `qbui_windows`, or one of your own), add it as the dependency, start it and hand its windows to the App; the rest of the app is the same:

```c3
app.set_platform(qbui_macos::start(mem)!!);
app.add_window(app.platform.open_window({ .title = "app" })!!, root.index, root.generation);
```

A backend implements two interfaces of the core: `Platform` for the application (events, opening windows, clipboard, appearance, waking the loop) and `Surface` for each window (size, drawing, cursor, text input, title, file dialogs). Events name their window with `Event.window`.

To share a native GPU device and command queue with an external renderer (such as a 3D viewport rendered into an `ExternalTexture`), call `app.set_external_gpu(device, queue)` before opening the first window (`id<MTLDevice>` and `id<MTLCommandQueue>` on macOS Metal).

## Fonts

Without a font loaded, `run` sets text in the font the system shows its own interface in (San Francisco on macOS). To use another, load it before `run`:

| Call | What it does |
|---|---|
| `app.load_font(path)` | Sets text in a font file (TrueType or OpenType) |
| `app.load_system_font(name)` | Sets text in an installed font, by family ("Hiragino Sans"), full name or PostScript name; `NOT_FOUND` when none has that name. macOS (CoreText), Linux (fontconfig) and Windows (DirectWrite) look them up; Windows matches family names only |
| `app.add_fallback_font(path)`, `app.add_system_fallback_font(name)` | Fonts tried in order for characters the main font lacks |
| `app.add_font(path, weight)`, `app.add_system_font(name, weight)` (also `cx.add_system_font` from a handler) | Another font, such as a monospace font for code or a bold weight of the main font, for text whose style sets the returned `FontId` as its `font` |
| `app.set_font_features(id, features)` | OpenType features for the text in a font id (0 for the loaded font), such as `{ qbui::font_feature("liga", 0) }` to turn ligatures off or `{ qbui::font_feature("tnum") }` for digits of one width; add the same file twice for two settings |
| `app.set_system_fallback(on)` | Whether a character no loaded font has is drawn with an installed font that has it, found through the system; on by default |

Text is shaped with HarfBuzz, so ligatures, combining marks and complex scripts come out right, and drawn from a glyph atlas at the display's pixel density.

## Images

`app.load_image(path)` decodes a PNG into the image atlas and returns an `Image` for `cx.image` (see [Elements](elements.md#image)).

## Testing without a window

Everything except drawing works without a window, so views can be tested with `c3c test` / `c3ro test`:

```c3
fn void the_button_adds_one() @test {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("test/fonts/NotoSansJP.ttf")!!;      // text has no size without a font
	Handle{Counter} h = qbui::create(&app, (Counter) { });
	app.set_root(h);

	app.step(400, 300);                                 // render and lay out as a 400 × 300 window would
	app.click_element(qbui::find_text(app.root_tree(), "Add")); // press and release on the button, then step
	test::eq(h.get(&app).count, 1);

	app.press("primary+z");                             // a chord down and up, then step
	app.type_text("42");                                // typed into the focused element, then step
}
```

| Call | What it does |
|---|---|
| `app.step(w, h)` | One frame as a window draws it: delivers messages, renders what changed and lays the root view out at `w` × `h` with the App's fonts. Views whose scroll regions or measured boxes the layout resized render again at their size. Without a size, the last one (at first `STEP_WIDTH` × `STEP_HEIGHT`, 800 × 600) |
| `app.press("primary+shift+f")` | Presses and releases a chord, as `chord` reads it, then steps |
| `app.type_text("abc")` | Types text into the focused element, then steps |
| `app.click(x, y[, button])`, `app.click_element(e[, button])` | Presses and releases a button at a point, or over the middle of an element, then steps |
| `qbui::find_text(root, text)` | The first element whose text is `text`, popups included; null when there is none |
| `app.focus(handle)` | Gives the entity the focus, as `cx.focus` does |
| `h.@update(&app ; Cx* cx, T* value) { ... };` | Runs the body on the entity as a handler runs, with a real `Cx`, and renders it again (unless the body calls `cx.skip_render()`); for methods that take a `Cx`, such as `Editor.act` |
| `app.frame()` | One frame without drawing or layout: delivers messages and renders what changed |
| `qbui::layout(root, w, h, &app.fonts)` | Lays a tree out, with scratch memory from the temp allocator or the `scratch:` given; needed before pointer events find elements. Without `&app.fonts`, text has no size. `step` does it for you |
| `app.root_tree()` | The root view's element tree |
| `app.pointer(event)`, `app.key(event)`, `app.text(event)`, `app.scroll(event)` | Feed input as the window would, without a step |
| `app.set_time(t)` | Fixes the time that timers and animations see, so a test can look at any moment of an animation |
| `app.needs_frame()` | Whether something is still due: messages, timers, tasks, animations |
| `qbui::dump(root)` | The tree as text, in the temp allocator or the one given last (see below), for snapshot tests |
| `app.render_offscreen(w, h, scale)` | Renders what changed, then draws the root view offscreen with the default backend and returns its RGBA pixels, in the temp allocator or the one given last, for comparing with reference images (`examples/chart/test` does) |

## Debugging

These tools are compiled into safe builds (`-O0`, `-O1`) and left out of release builds; `qbui::DEBUG_TOOLS` tells which.

- **Layout overlay**: Cmd+Option+I in a running app outlines every element's layout rect and shows frame statistics in the corner (frames, renders, quads, frame time). Press it again to turn it off.
- **Inspector**: Cmd+Option+J opens a window with three tabs over two panes, the tab's rows on the left and the details of the selected one on the right, with a splitter between them; press it again, or close the window, to close it. Closing the app's last other window closes it too. The search field narrows the rows of each tab to those that contain its text, ignoring case; Escape clears it.
  - *Entities*: every live entity with its type and how often it rendered; the selected one's fields (`name = value`, the fields of a struct field one level down).
  - *Messages*: the messages and handlers delivered since the inspector opened, newest first, with the entity they went to and their value (`#1 Counter &Counter.inc`, `#2 Board Tick TWICE`); it keeps the last 200.
  - *Elements*: the element tree of the app's first other window, rows two deep open, each with its kind (`div`, `text "…"`, `view MenuBar`) and source line; the arrow folds a row or opens it. The pointer over a row outlines its element in the window. "Pick an element", then a click on an element in the window (it is tinted and outlined under the pointer until then), selects its row instead of clicking. The selected element shows its source line, its box as laid out (size and place, margin, border and padding, each top, right, bottom, left) and the style fields that differ from the defaults (`qbui::describe_style`).
- **Tree dump**: `qbui::dump(root)` returns one line per element with its rect, the style fields that are set, and the source line that made it, for example:

  ```
  div 0,0 400x300 column gap=16 p=32 bg=#eff1f5ff  @main.c3:14
    text 32,32 336x46.3 "0" color=#4c4f69ff font_size=32  @main.c3:15
  ```

- **Statistics**: `app.stats` counts frames, renders and quads, and the time of the last frame, for spotting views that render more often than they should.
- **Logs**: qbui logs through `std::core::log` under the `qbui` and `text` categories: warnings for things that are wrong but survivable (a view placed twice, two transitions sharing a key), errors when a call fails. The `QBUI_LOG` environment variable sets the level: `verbose`, `debug`, `info`, `warn` or `error`.
