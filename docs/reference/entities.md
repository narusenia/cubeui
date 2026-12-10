# Entities and events

State in qbui lives in **entities**: structs that the App owns and that code reaches through **handles**. Events do not run closures; they run a method of an entity, or send it a message.

## Entities and handles

Any struct can be an entity. `qbui::create` copies the value into the App and returns a handle:

```c3
struct Counter {
	int count;
}

Handle{Counter} h = qbui::create(&app, (Counter) { .count = 5 });
// or, when the type is not inferred from the variable:
qbui::create{Counter}(&app, { });
```

A handle is a small value (a slot index and a generation). It never dangles: once the entity is released, the handle is **stale**, and a call through it stops the app (or, with `try_get`, gives `qbui::STALE_HANDLE`) instead of reaching freed memory.

| Call | What it does |
|---|---|
| `qbui::create(ctx, value)` | Stores a copy of `value` as a new entity. A type with `render` renders on the next frame |
| `cx.own(value)` | As `create`, but the new entity is released with the entity of `cx`, as its signals are: `self.diff = cx.own(kit::diff_view(...));`. For entities made in a handler, which `create` would keep until the App ends |
| `cx.adopt(handle)` | Releases an entity made before with the entity of `cx` from now on, as `own` would have; a component calls it in render for the entities its constructor made |
| `h.get(ctx)` | The entity as `Type*`; a stale handle stops the app. The pointer stays valid until the entity is released. Read in `render`, it also makes the reader render again whenever this entity changes |
| `h.try_get(ctx)` | As `get`, but `Type*?`: `STALE_HANDLE` when the entity may be gone, as in `if (try pane = h.try_get(cx))` |
| `h.edit(ctx)` | The entity to change, as `Type*`: it and the views that read it render again on the next frame, so no `notify` is needed: `self.editor.edit(cx).wrap = true;`. For handlers and setup, not `render`. A stale handle stops the app |
| `h.peek(ctx)` | As `get`, but a `render` that peeks does not render again when the entity changes: for reaching a field that does not change what the view shows, such as the `Kept` that a component's `handle.on_change` fills |
| `h.release(ctx)` | Frees the entity (calling its `free` method first, if it has one). `STALE_HANDLE` when it is already gone |
| `h.notify(ctx)` | Renders the entity again on the next frame; a stale handle does nothing |
| `h.@update(ctx; Cx* cx, T* value) { ... };` | Runs the body on the entity with a `Cx` for it, as a handler gets it, for methods that take one, then renders it again; `cx.skip_render()` in the body skips the render |
| `h.send(ctx, msg)` | Queues `msg` for the entity's `update` (see [Messages](#messages)) |
| `qbui::current{Type}(cx)` | The handle of the entity being rendered or updated |

`ctx` is either the `App*` or a `Cx*`, so the same calls work in `main`, in `render` and in handlers.

### Methods an entity can have

qbui looks for these methods by name when the entity is created. All are optional.

| Method | Called when |
|---|---|
| `fn void T.render(&self, Cx* cx)` | The entity must show itself: on the first frame, and after it changed. Builds its element tree |
| `fn void T.update(&self, Cx* cx, Msg msg)` | A message of type `Msg` arrives (one message type per entity) |
| `fn void T.free(&self)` | The entity is released, or the App is freed: free what the entity owns (lists, strings) |
| `fn void T.stop(&self)` | The App is freed, before it waits for background tasks: stop what the entity's tasks wait on (a child process, a socket), so they return |

Keys, text and pointer events reach an entity through the handlers of its elements (see [Input](input.md)); a `key`, `text` or `pointer` method that takes those events is a compile error, as they were how entities got input before.

An entity without `render` is plain state, for example a model that several views read.

## Rendering

`render` builds the entity's element tree from scratch with the element macros (see [Elements](elements.md)). The tree lives in an arena of the entity that is reset when it renders again, so there is nothing to free, and nothing to keep between renders.

An entity renders again on the next frame when:

- it handled a message or ran a handler (unless it called `cx.skip_render()`),
- something called `cx.notify()` in its context, or `h.notify(ctx)`,
- its last `render` read another entity with `h.get(cx)`, or a global with `cx.global(T)`, and that one changed,
- an animation it reads is still moving, or the theme is changing.

Other views keep their last tree and cost nothing. Temporary strings made in `render` with the `t` functions (`string::tformat`) are freed after `render` returns; elements copy the text they keep.

## Handlers

Elements take handlers as arguments after their style, made with `cx.on_click` and its siblings (see [Elements](elements.md#event-handlers)). A handler is one of three things, and a method may belong to another entity.

**A method of the entity rendering the element.** This is the usual case: no message type is needed.

```c3
fn void Panel.toggle(&self, Cx* cx) => self.open = !self.open;
fn void Panel.select(&self, Cx* cx, int row) => self.selected = row;

fn void Panel.render(&self, Cx* cx) {
	cx.@div(BUTTON, cx.on_click(&Panel.toggle)) {
		cx.text("Open");
	};
	for (int i = 0; i < self.rows; i++) {
		cx.@div(ROW, cx.on_click(&Panel.select, i)) { // one argument, of the method's third parameter type
			cx.textf("Row %d", i);
		};
	}
}
```

The method must belong to the type of the entity whose `render` places the element; a method of another type stops the app with an assertion. It takes at most one argument after `cx`; its value is copied when the element is made. A method of another entity goes after its handle: `cx.on_click(self.list, &List.remove, i)`. A typed lambda of the method's shape is a method too, for a one-line handler: `cx.on_click(fn void(Gallery* g, Cx* c) => g.checked = !g.checked)`; a lambda captures nothing, so it reaches the entity only through its first parameter.

A handler that is not a click, such as a component's notification, a menu item's `.on`, a toast's `on_action` or `cx.guard_close`, is made with `cx.handler(...)`, which takes the same arguments as `cx.on_click`: `self.volume.on_change(cx, &Main.volume_changed);`.

**A message to the entity rendering the element**, for entities that handle their events in one `update`:

```c3
cx.on_click(CounterMsg.INC);
```

**A message to another entity**, through its handle:

```c3
cx.on_click(board, BoardMsg.RESET_ALL);
```

Handlers run at the start of the next frame, in the order the events happened, never in the middle of a render.

## Messages

A message is any value of the type that the entity's `update` takes. It is copied when it is sent and delivered on the next frame, in send order.

```c3
enum CounterMsg {
	RESET,
}

fn void Counter.update(&self, Cx* cx, CounterMsg msg) {
	switch (msg) {
		case RESET: self.count = 0;
	}
}

// anywhere with a handle:
counter.send(cx, CounterMsg.RESET);
```

Use messages where a method handler does not fit: to reach another entity, for the results of timers and background tasks, and when one entity handles many kinds of events in one place. A struct makes a message with data (`struct PrimesMsg { Kind kind; int primes; }`).

- After `update` or a method handler returns, the entity renders again. If nothing it shows changed, call `cx.skip_render()` in it.
- A message sent while messages are delivered is delivered in the same frame, after the ones already queued. At most `MAX_MESSAGES_PER_FRAME` (100,000) are delivered per frame, so two entities that answer each other forever cannot hang the app.
- A message to an entity that was released after the send is dropped.

### `cx.notify()` and `cx.skip_render()`

| Call | Use it when |
|---|---|
| `cx.skip_render()` | In `update` or a handler: this message changed nothing the entity shows. For example, it only forwarded messages to other entities |
| `cx.notify()` | The entity changed outside a handler or `update` |
| `cx.repaint()` | In `update` or a handler: render this entity again, but not the views that read it with `h.get(cx)`. For a change only it shows, such as a caret blink or a hover; the kit's text field and editor blink this way |

## Timers

A timer sends a message to an entity later, once or again and again. Times are `Duration` values (microseconds); write them with `qbui::ms(250)`.

```c3
TimerId blink = me.send_every(cx, qbui::ms(500), Msg.BLINK);
me.send_after(cx, qbui::ms(2000), Msg.HIDE_TOAST);
cx.cancel_timer(blink);
```

| Call | What it does |
|---|---|
| `h.send_after(ctx, delay, msg)` | Sends `msg` once, after `delay` |
| `h.send_every(ctx, interval, msg)` | Sends `msg` every `interval`, the first time one interval from now |
| `cx.send_after(delay, msg)`, `cx.send_every(interval, msg)` | The same, to the entity being rendered or updated, without its handle: `self.blink = cx.send_every(qbui::ms(500), Msg.BLINK);`. `msg` must be the type its `update` takes |
| `cx.cancel_timer(id)`, `app.cancel_timer(id)` | Stops a timer; one that already ended is ignored |

A repeating timer that falls behind (the app was busy) does not send the missed messages. Timers of a released entity end.

## Background tasks

`spawn` runs a function on a worker thread and sends its result to the entity as a message. The window keeps answering while it runs.

```c3
// runs on a worker thread: it must not touch the App or any entity
fn PrimesMsg count_primes(int limit) {
	...
	return { .kind = COUNTED, .primes = primes };
}

fn void Primes.count(&self, Cx* cx) {
	Handle{Primes} me = qbui::current(cx);
	if (catch me.spawn(cx, &count_primes, 3_000_000)) return; // logged already
	self.running++;
}

fn void Primes.update(&self, Cx* cx, PrimesMsg msg) {
	self.running--;
	self.last = msg;
}
```

- `cx.spawn(work, input)` does the same for the entity being rendered or updated, without its handle: `if (catch cx.spawn(&count_primes, 3_000_000)) return;`. The result must be the type its `update` takes.
- The work function gets a copy of the input and returns the message; both are copied by value, so pass and return plain data. It runs with a temp allocator of its own, so it can use `tmem` and `@pool` as the UI thread does; that memory goes when it returns, so the message must not point into it.
- Results arrive in the order the tasks finish.
- Without a pool, each task starts a thread of its own. `app.start_task_pool(n)` starts `n` workers instead, which take tasks in the order they were spawned.
- `app.free()` waits for running tasks. A task that waits on something outside, such as a child process's output, returns only when that closes: close it in the entity's `stop` method, which `app.free()` calls first.

## Watching files

`watch_path` runs a method of the entity with a `FileChange` each time a file or folder under a watched path is created, modified, removed or renamed. Between changes nothing runs on the UI thread, so an app that only waits for its settings files stays idle.

```c3
fn void Workspace.settings_changed(&self, Cx* cx, FileChange change) {
	if (change.path.ends_with("themes.json") || change.path.ends_with("keymap.json")) self.reload_settings(cx);
}

self.settings_watch = cx.watch_path(config_dir, &Workspace.settings_changed) ?? (WatchId)0; // 0: failed, logged already
...
cx.unwatch_path(self.settings_watch);
```

| Call | What it does |
|------|--------------|
| `h.watch_path(ctx, path, &T.method)` | Watches `path`, a file or a folder, and returns its `WatchId` |
| `h.watch_path(ctx, path, &T.method, recursive: true)` | Watches the folders below a watched folder too |
| `h.watch_path(ctx, path, &T.method, debounce: qbui::ms(300))` | Waits for 300 ms without changes before reporting; the default is `WATCH_DEBOUNCE`, 100 ms |
| `cx.watch_path(path, &T.method)` | The same for the entity of the handler or render, with the same `recursive` and `debounce` |
| `cx.unwatch_path(id)`, `app.unwatch_path(id)` | Stops the watch and drops what it reported that was not delivered yet |

- A `FileChange` has a `kind` (`CREATED`, `MODIFIED`, `REMOVED`, `RENAMED`), the `path` that changed (the watched folder joined with the entry's path below it, or the watched file), `old_path` for a rename, and `is_dir`. Its strings live until the method returns: copy what you keep.
- A burst of changes, such as a build writing many files, is reported once none came for the debounce, one message per change, in one frame.
- A watched file need not exist yet: creating it reports `CREATED`. Its folder must exist, or `watch` fails. Saving it the way editors do, by writing another file and renaming it over the watched one, reports `MODIFIED`.
- A rename is reported as `RENAMED` with `old_path` when both names are under the watch, on macOS and Linux; on Windows, and when one side is outside, it is a `REMOVED` and a `CREATED`.
- Folders are reported created, removed and renamed, not modified: the files in them report their own changes. Links are reported but not followed into.
- The watch stops when the entity is released, and `app.free()` stops every watch.
- macOS uses FSEvents, Linux inotify and Windows change notifications to learn that something changed; each watch then compares a new listing of the folder with the last one, on a thread of its own. Elsewhere, or when the system refuses, it lists the folder again every `POLL_INTERVAL` (500 ms) and logs a warning.

## Running programs

`run_process` starts a program and runs a method of the entity with a `ProcessOutput` for each line it writes, as it writes it, then once when it exits. Nothing runs on the UI thread while the program is silent.

```c3
fn void Workspace.build(&self, Cx* cx) {
	self.build = cx.run_process({ .args = { "c3ro", "build" }, .cwd = self.root }, &Workspace.build_output) ?? (ProcessId)0;
}

fn void Workspace.build_output(&self, Cx* cx, ProcessOutput output) {
	switch (output.kind) {
		case STDOUT:
		case STDERR: self.output.add_line(output.text); // copy it: it lives until the method returns
		case EXITED: self.build_failed = output.exit_code != 0;
	}
}
```

| Call | What it does |
|------|--------------|
| `h.run_process(ctx, command, &T.method)` | Starts `command` and returns its `ProcessId`; fails, after logging why, when it cannot start |
| `cx.run_process(command, &T.method)` | The same for the entity of the handler or render |
| `cx.write_process(id, bytes)`, `app.write_process(id, bytes)` | Writes to the program's standard input |
| `cx.close_process_input(id)`, `app.close_process_input(id)` | Closes its standard input, so it reads its end |
| `cx.end_process(id)`, `app.end_process(id)` | Kills it and delivers nothing more |
| `cx.end_process(id, grace: qbui::ms(300))` | Closes its input and kills it only if it has not exited after 300 ms; returns at once |

- A `Command` has `args` (the program, looked up on the `PATH` unless it is a path, then its arguments), `cwd` (the folder it runs in; the app's when empty), `env` (entries such as `"NAME=value"` that add to the app's environment or replace a variable) and `raw_stdout`.
- A `ProcessOutput` has the program's `id`, a `kind` (`STDOUT`, `STDERR`, `EXITED`), the `text` of a line without its line break, and for `EXITED` the `exit_code`, which is `PROCESS_KILLED` (-1) when a signal ended it.
- Lines of both streams come in the order they were read, and `EXITED` comes last. With `raw_stdout`, standard output comes in chunks as read, for a protocol such as a language server's; standard error is always lines.
- Ending a program ends the programs it started too, on macOS and Linux, where each program has a process group of its own.
- The program is killed when the entity is released, and `app.free()` kills every program before it joins their threads.
- A write to standard input runs on the UI thread and waits while the program does not read and its pipe is full.

## Globals

A global is one value of a type, shared by the whole app, such as settings or the signed-in user. It is held by an entity, so it has the same rules.

```c3
struct Settings {
	int step;
}

qbui::set_global(&app, (Settings) { .step = 1 });

// in render: reading it makes this view render again when it changes
int step = cx.global(Settings)!!.step;

// anywhere: replace it; every view that read it renders again
qbui::set_global(cx, (Settings) { .step = 10 });
```

| Call | What it does |
|---|---|
| `qbui::set_global(ctx, value)` | Sets the global of `value`'s type, replacing (and freeing) the old one; returns its handle |
| `cx.global(Type)` | The global as `Type*?`, or `NO_GLOBAL` |
| `qbui::global_handle(ctx, Type)` | Its handle, to send it messages, or `NO_GLOBAL` |

## Signals

A signal holds one value that views read like an entity: a render that reads it renders again when it is set to a different value. It suits values smaller than an entity of their own, such as a count, a filter or a selection.

```c3
struct Counter {
	Signal{int} count;
}

// made with the App, it lives as long as the App; made in a Cx, as long as that entity
Handle{Counter} h = qbui::create(&app, (Counter) { .count = qbui::signal(&app, 0) });

fn void Counter.render(&self, Cx* cx) {
	cx.textf("%d", self.count.get(cx)); // renders again when count is set to another value
	kit::button(cx, "Add", cx.on_click(&Counter.add));
}

fn void Counter.add(&self, Cx* cx) => self.count.set(cx, self.count.peek(cx) + 1);
```

| Call | What it does |
|---|---|
| `qbui::signal(ctx, value)` | A `Signal` of `value`'s type (`0` makes a `Signal{int}`, `0.5f` a `Signal{float}`). Made in a Cx, it is released with that entity; made with the App, with the App |
| `signal.get(ctx)` | The value; read in a render, the view renders again when the signal is set to another value. Reading a released signal stops the program |
| `signal.peek(ctx)` | The value, without following it |
| `signal.set(ctx, value)` | Sets the value; its readers render once on the next frame however many times it is set. The same value (by `==`, by contents for slices such as `String`, else byte for byte) does nothing |
| `signal.notify(ctx)` | Renders its readers again after what the value points to changed in place, such as the numbers of a slice it holds, which `set` would find the same |

A signal holds its value by copy: a `String` in it is not copied or freed by the signal, so keep the text alive while the signal holds it.

### Memos and effects

A memo is a value computed by a method of the entity from what it reads; an effect is a method that runs when what it read changes, for work that is not drawing. Both are methods, given as `&Type.method`, since C3 functions capture nothing: the entity is what they work on.

```c3
struct Cart {
	Signal{int} price;
	Signal{int} count;
}

fn int Cart.total(&self, Cx* cx) => self.price.get(cx) * self.count.get(cx);

fn void Cart.save(&self, Cx* cx) => io::printfn("saving %d", cx.memo(&Cart.total));

fn void Cart.render(&self, Cx* cx) {
	cx.effect(&Cart.save);
	cx.textf("%d", cx.memo(&Cart.total));
}
```

| Call | What it does |
|---|---|
| `cx.memo(&Type.method)` | The value of `fn Value Type.method(&self, Cx* cx)` for the entity of the Cx. It is computed the first time and kept; it is computed again only when a signal, memo or entity it read changed, and its readers render again only when the value differs (compared as `signal.set` compares) |
| `cx.effect(&Type.method)` | Runs `fn void Type.method(&self, Cx* cx)` in the next frame, then after each frame in which something it read changed, once a frame. Calling it again, as each render does, changes nothing |

- What a memo or effect reads is recorded while it runs, as a render's reads are; nothing is listed by hand, and what it stops reading stops running it.
- Memos and effects belong to the entity of the Cx and go with it. They are found again by their method, so call `cx.memo` with the same method from a render, a handler, another memo or an effect. Read in a handler after a signal it reads was set, a memo computes again then.
- A memo's value is kept between frames: one that points at memory, such as a `String`, must point at memory that lives as long, not at `tmem`, which goes when the computation ends.
- A memo's method must not draw; an effect that sets a signal makes its readers render in the same frame.
- Memos that read each other compute at most 16 times a frame: the cycle is reported once on standard error and the memo keeps its last value.

### Regions

A region is part of a view drawn by a method of the entity, as a view of its own: when only what it reads changed, such as a signal that ticks, only the region renders again.

```c3
fn void Clock.time(&self, Cx* cx) => cx.text(string::tformat("%d s", self.seconds.get(cx)));

fn void Clock.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN }) {
		cx.text("A long panel that does not render every second");
		cx.region(&Clock.time, { .p = 4 }); // renders alone when seconds is set
	};
}
```

- `cx.region(&Type.method, style)` draws `fn void Type.method(&self, Cx* cx)` in a box of `style`. It is made the first time and kept with the entity, found again by its method, so one method gives one region per entity.
- It renders whenever its entity renders, and alone when only what the method read changed. Handlers in it, such as `cx.on_click(&Clock.reset)`, reach the entity; `cx.notify()` and animations in it (`cx.tween`, `kit::spinner`) render only the region.

### Resources

A resource is a value loaded on a worker thread, or a coroutine, read like a signal. A method of the entity gives its input; when what that method read changes, the resource loads again.

```c3
// runs on a worker thread: it must not touch the App or any entity
fn Text? read_text(String path) => ...;

fn String Doc.path(&self, Cx* cx) => self.file.get(cx);

fn void Doc.render(&self, Cx* cx) {
	Text? text = cx.resource(&Doc.path, &read_text);
	if (catch err = text) {
		if (err == qbui::LOADING) kit::spinner(cx); else cx.text("Cannot read the file");
		return;
	}
	cx.text(text.body);
}
```

- `cx.resource(&Type.input, &work)` takes `fn Input Type.input(&self, Cx* cx)` and `fn Value? work(Input)`. It returns the value, `qbui::LOADING` while a load runs, or the fault `work` returned; read in a render, the view renders again when that changes.
- It loads the first time and again when the input method gives another value (compared as `signal.set` compares) because something it read changed. A result that comes back after a newer load started is dropped, so the value always matches the latest input.
- `work` runs as `spawn`'s work does: it gets a copy of the input and must not touch the App; a `String` input points at text the entity keeps, so keep it unchanged, and the entity alive, while it loads; an input in `tmem` goes before the load ends.
- An entity can have several resources of one input method, one for each `work`.
- The resource belongs to the entity and is found again by its input method.
- The resource keeps the value `work` returned as it is and frees nothing in it: a value that points at memory, such as a `String`, must not point into temp memory, and memory it owns is not freed when a newer value replaces it or the entity goes.
- `cx.resource(&Type.input, &work, on: COROUTINE)` runs `work` as a coroutine of the App on the main thread instead (see Coroutines): it may wait with `synx::sleep` and `qbui::work`, and a newer load cancels the older one.

### Coroutines

A method of an entity can run as a coroutine on the main thread: it waits for a worker or a timer and goes on in a later frame, without blocking the window. Coroutines come from synx and are polled each frame with the App's time.

```c3
fn int count_lines(String path) => ...; // on a worker thread: it must not touch the App

fn void? Doc.load(&self, Cx* cx) {
	self.lines.set(cx, qbui::work(&count_lines, self.path)!); // waits for the worker
	synx::sleep(2 * time::SEC)!; // waits on the App's time
	self.status.set(cx, "checked");
}

// in a handler or a render
(void)cx.go(&Doc.load);
```

- `cx.go(&Type.method)` takes `fn void? Type.method(&self, Cx* cx)` of the entity of the Cx and starts it from the next frame. It returns a `synx::Task{void}`, to cancel it.
- `qbui::work(&f, input)` runs `fn Value f(Input)` on a thread of its own, with a temp allocator of its own, and waits for its result. A child process's output is waited for the same way: run the program in `f` and return what it wrote. The App waits for these threads when it is freed. The result of work whose coroutine was cancelled is dropped without being freed.
- Temp memory (`tmem`, `@pool`) taken in a coroutine is good until its next wait: the frame's pool ends meanwhile. Do not wait inside a `@pool`.
- A coroutine must not release its own entity, nor an entity that owns it.
- The other waits of synx work too: `synx::@timeout`, futures, channels and child coroutines started with `synx::go`.
- When the entity is released, the coroutine's waits return `synx::CANCELLED` and it runs to its end before the entity is freed; return the fault so its defers run. A worker it waited for finishes on its own, and its result is dropped.

## Nested views

A view can place another view in its tree with `cx.view(handle)`. The placed view renders on its own: when only it changes, only it renders again.

```c3
struct Board {
	Handle{Counter}[3] counters;
}

fn void Board.render(&self, Cx* cx) {
	cx.@div({ .gap = 16 }) {
		foreach (counter : self.counters) cx.view(counter);
	};
}
```

The board owns the handles and releases the counters when it is done with them (for example in `Board.free`). A view should be placed in one place at a time; placing it twice logs a warning.

### The root view

The window shows one root view. Without `app.set_root(handle)`, it is the first entity with an element tree that no other view places. Key events start at the focused element, else at the root view's root element.
