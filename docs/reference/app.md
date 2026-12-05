# Apps, windows and tools

## The App

`App` holds every entity, the message queue, timers, tasks, fonts, images and the theme.

```c3
App app;
app.init(mem);       // everything the App allocates comes from this allocator
defer app.free();    // waits for background tasks, then frees it all

entity::create{Main}(&app, { });
app.run(&window);    // until the window is closed
```

| Call | What it does |
|---|---|
| `app.init(allocator)` | Sets up an empty App |
| `app.free()` | Waits for running tasks, releases every entity (calling `free` methods) and frees the App |
| `app.run(backend)` | Shows the window's root view until the window is closed. Sleeps while nothing needs drawing |
| `app.set_root(handle)` | Makes this entity the window's root view (else: the first view that no other view places) |
| `app.time` | The frame time: time since the App started, taken at the start of each frame |

## Windows

```c3
Window window;
if (catch cubeui::open_window(&window, { .title = "app", .width = 800, .height = 600 })) return 1;
defer window.close();
```

`open_window` opens a window with the platform's default backend (SDL3 for now). It fails, after logging why, when the platform refuses; call `window.close()` either way.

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

`window.dark()` tells whether the system appearance is dark (see [Themes](themes.md)).

To pick the backend by name instead of the default, add `cubeui_sdl3` as the dependency and open `cubeui_sdl3::Window` with `cubeui_sdl3::open(&window, options)`; the rest of the app is the same.

## Fonts

Text needs a font. Load one before the first frame:

| Call | What it does |
|---|---|
| `app.load_font(path)` | Sets text in a font file (TrueType or OpenType) |
| `app.load_system_font(name)` | Sets text in an installed font, by family ("Hiragino Sans"), full name or PostScript name; `NOT_FOUND` when none has that name. Only macOS looks installed fonts up for now |
| `app.add_fallback_font(path)`, `app.add_system_fallback_font(name)` | Fonts tried in order for characters the main font lacks |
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
	entity::Handle{Counter} h = entity::create(&app, (Counter) { });

	app.frame();                                        // deliver messages and render
	@pool() {
		cubeui::layout(app.root_tree(), 400, 300, tmem); // lay out as a 400 × 300 window would
	};
	// press and release at a point on the button
	app.pointer({ .kind = POINTER_DOWN, .x = 40, .y = 100, .button = cubeui::LEFT_BUTTON });
	app.pointer({ .kind = POINTER_UP, .x = 40, .y = 100, .button = cubeui::LEFT_BUTTON });
	app.frame();                                        // runs the handler

	test::eq(h.get(&app)!!.count, 1);
}
```

| Call | What it does |
|---|---|
| `app.frame()` | One frame without drawing: delivers messages and renders what changed |
| `cubeui::layout(root, w, h, allocator)` | Lays a tree out; needed before pointer events find elements. Lay out again after each `frame` that rendered |
| `app.root_tree()` | The root view's element tree |
| `app.pointer(event)`, `app.key(event)`, `app.text(event)`, `app.scroll(event)` | Feed input as the window would |
| `app.set_time(t)` | Fixes the time that timers and animations see, so a test can look at any moment of an animation |
| `app.needs_frame()` | Whether something is still due: messages, timers, tasks, animations |
| `cubeui::dump(root, allocator)` | The tree as text (see below), for snapshot tests |

## Debugging

These tools are compiled into safe builds (`-O0`, `-O1`) and left out of release builds; `cubeui::DEBUG_TOOLS` tells which.

- **Layout overlay**: Cmd+Option+I in a running app outlines every element's layout rect and shows frame statistics in the corner (frames, renders, quads, frame time). Press it again to turn it off.
- **Tree dump**: `cubeui::dump(root, allocator)` returns one line per element with its rect, the style fields that are set, and the source line that made it, for example:

  ```
  div 0,0 400x300 column gap=16 p=32 bg=#eff1f5ff  @main.c3:14
    text 32,32 336x46.3 "0" color=#4c4f69ff font_size=32  @main.c3:15
  ```

- **Statistics**: `app.stats` counts frames, renders and quads, and the time of the last frame, for spotting views that render more often than they should.
- **Logs**: cubeui logs through `std::core::log` under the `cubeui` and `text` categories: warnings for things that are wrong but survivable (a view placed twice, two transitions sharing a key), errors when a call fails. The `CUBEUI_LOG` environment variable sets the level: `verbose`, `debug`, `info`, `warn` or `error`.
