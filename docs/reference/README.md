# qbui reference

This reference is for people who build applications with qbui. It explains every part of the public API with examples. For how the library is built and why, see `docs/requirements/` and `docs/adr/`.

| Page | What it covers |
|---|---|
| [Getting started](#getting-started) (this page) | A first app, and how an app runs |
| [Entities and events](entities.md) | State, rendering, handlers, messages, timers, background tasks, globals, signals, nested views |
| [Elements](elements.md) | `div`, `box`, `text`, `textf`, `image`, `view`, text fields, and event handlers on elements |
| [Styles and layout](style.md) | Every `Style` field, colors, flex layout, scrolling, shared styles |
| [Animation](animation.md) | `cx.tween`, `cx.spring`, tweens and springs in fields, timelines, easing, style transitions |
| [Icons and canvases](drawing.md) | `cx.icon` with SVG icons and icon enums, `cx.canvas` with paths, fills and strokes |
| [Components](components.md) | The kit: buttons, checkboxes, radio groups, switches, tabs, sliders, knobs, scrubbers, color pickers, selects, list boxes, tooltips, dialogs, toasts; chat transcripts, prompt input, tool calls, Markdown and diffs for agents; curves, timelines, meters, node editors and property inspectors for media; split panes, docks, a file tree, a command palette, a language server client; and `kit::headless`, to draw them your own way |
| [Themes](themes.md) | Theme tokens, light and dark themes, following the system appearance |
| [Input](input.md) | Pointer, keyboard, focus, key bindings, pointer capture, scrolling, cursors, the clipboard |
| [Apps, windows and tools](app.md) | `App`, windows, fonts, images, testing without a window, debugging tools |

The code in this reference is C3 for c3c 0.8. Names without a module prefix are in the `qbui` module (`import qbui;` brings in its submodules too, such as `qbui::entity` and `qbui::ease`).

## Getting started

### Add qbui to a project

With [c3ro](https://github.com/narusenia/c3ro) 0.7.0 or later:

```sh
c3ro new myapp && cd myapp
c3ro add "github:narusenia/qbui@v0.9.0"
```

The first build clones and builds HarfBuzz, so it needs `cmake`, a C compiler and network access. c3ro 0.6.0 and later ask before running that build recipe. Without c3ro, use the `qbui.c3l` library from a release zip (see the repository README).

### A first app

```c3
module myapp;
import qbui;

struct Counter {
	int count;
}

// A handler: the button below runs it, and the counter renders again afterwards.
fn void Counter.inc(&self, Cx* cx) => self.count++;

// Builds what the counter shows. It runs again whenever the counter changed.
fn void Counter.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = 16, .p = 32, .align = START }) {
		cx.textf("%d", self.count, style: { .font_size = 32 });
		cx.@div({ .px = 16, .py = 8, .rounded = t.radius.md, .bg = t.primary, .cursor = POINTER }, cx.on_click(&Counter.inc)) {
			cx.text("Add one", { .color = t.on_primary });
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "counter", .width = 400, .height = 240 }, (Counter) { })) return 1;
	app.run();
	return 0;
}
```

What happens here:

1. `App` holds everything: entities, the message queue, fonts, the theme and the windows. `init` takes the allocator it uses; `free` releases it all.
2. `app.open_window` stores the `Counter` in the App as an entity and opens a window with the default backend (Cocoa and Metal on macOS) that shows it. Because `Counter` has a `render` method, it is a view. `entity::create` stores an entity without a window, for views that others place.
3. The theme follows the system's light or dark appearance, and the window is filled with its background. Text is set in the system's interface font until the app loads one (see [Fonts](app.md#fonts)).
4. `app.run` runs the windows until the last one is closed. It draws only when something changed.

### How an app runs

qbui keeps all state in **entities**: plain structs that the App owns. An entity with a `render` method is a **view**. `render` builds an **element tree** with the element macros (`cx.@div`, `cx.text`, ...) each time it runs; nothing from the last tree needs to be kept or freed.

Each frame, the App does this in order:

1. Delivers finished background tasks, due timers and queued messages (`update` calls and method handlers).
2. Renders again every entity that changed: one that handled a message, was notified with `cx.notify()`, or whose render read an entity or global that changed. Other views keep their tree.
3. Lays the window's tree out with flex layout, moves elements with style transitions, and draws.

Between frames it sleeps until an event, a timer or a task wakes it. While an animation runs, it draws a frame every display refresh.

There is one context type, `Cx`. `render`, `update` and handlers get a `Cx*`; through it they reach the theme (`cx.theme()`, `cx.set_theme`), the time, globals, focus, the clipboard, menus and animations. Methods of `Cx` are the way to the App from a handler or a render; `cx.app` is still there for what they do not cover.

### Conventions of the API

- A component tells the app what the user did through a method of its handle, given a handler from `cx.handler`: `self.volume.on_change(cx, cx.handler(&Main.volume_changed));`. `on_change` is the name wherever a value changes.
- `cx.handler(...)` makes a handler for anything that is not a click; it takes the same arguments as `cx.on_click`.
- A required allocator comes first (`dock.save(mem)`, `cx.paste(tmem)`); an optional one comes last, as a named default (`kit::select(options, allocator: a)`).
- When a name changes, the old one may forward to the new one for a while, marked deprecated: the compiler warns where it is used, and its doc comment names the replacement. The forwards go once the apps that use qbui have moved.

### Where to go next

- Build screens: [Elements](elements.md) and [Styles and layout](style.md).
- React to the user: [Entities and events](entities.md) and [Input](input.md).
- Move things: [Animation](animation.md).
- The examples in `examples/` each show one area; run one with `c3ro run -p <name>` from the repository root.
