// Entities live on the heap in one store and are reached through generational handles, not pointers.
module qbui::entity;
import std::collections::list, std::core::mem::allocators, qbui, qbui::message;

<* Renders the entity at `entity` into `cx`. *>
alias RenderFn = fn void(void* entity, Cx* cx);

<* Frees what the entity at `entity` owns, before its own memory is freed. *>
alias FreeFn = fn void(void* entity);

<*
 Computes the memo at `entity` again, or runs the effect at `entity`, with `cx` recording what it reads; returns
 whether a memo's value changed.
*>
alias ComputeFn = fn bool(void* entity, Cx* cx);

<* One entity in the store, live or free. *>
struct Slot {
	any value; // heap copy; its address never moves
	uint generation; // 0 is never live, so a zero Handle is always stale
	bool live;
	bool dirty; // render again on the next frame
	bool repaint; // render again on the next frame, without marking the views that read it
	uint renders; // how many times it rendered
	RenderFn render; // null when the type has no render method
	DeliverFn update; // hands a message to the type's update method; null when it has none
	typeid message; // the type update takes
	FreeFn dispose; // the type's free method; null when it has none
	FreeFn stop; // the type's stop method, called before the App waits for its tasks; null when it has none
	DynamicArenaAllocator* arena; // the element tree of the last render; reset only when rendering again
	Element* tree; // root of that tree, in `arena`
	uint mounted; // App.link_pass when another view's tree places this one
	uint linked; // App.link_pass when its tree was linked into the window's tree
	List{ulong} reads; // entities its last render read, as index << 32 | generation
	ulong owner; // the entity it is released with, as index << 32 | generation; 0 = none
	ComputeFn compute; // a memo or an effect: computes it again when what it read changed; null for other entities
	bool effect; // `compute` runs an effect, after the changes are spread, not while they are
	bool pending; // an effect whose reads changed, to run in this frame or the next
	ushort computed; // times computed in this frame, to stop a cycle between memos
	bool busy; // computing now, so a memo that reads itself through another gets the value it had
	uint stamp; // when it changed in this frame, in the order of changes; 0 = it did not
	uint seen; // the last stamp when it was computed in this frame, so it computes again only after a newer change
	String name; // the type's name
	DescribeFn describe; // writes the fields; null in release builds
}

<* Told the slot index of an entity about to be freed, with the data set beside it. *>
alias RemoveHook = fn void(void* data, uint index);

<* Every entity of an App, indexed by slot; released slots are reused. *>
struct Store {
	Allocator allocator;
	List{Slot} slots;
	List{uint} free_slots;
	bool released; // an entity was released since the views were last linked
	RemoveHook removing; // called before an entity is freed, while it is still live; null = none
	void* removing_data;
}

<* Set up an empty store whose entities live in `allocator`. *>
fn Store* Store.init(&self, Allocator allocator) {
	self.allocator = allocator;
	self.slots.init(allocator);
	self.free_slots.init(allocator);
	return self;
}

<* Free every live entity, its element arena and the store's lists. *>
fn void Store.free(&self) {
	foreach (&slot : self.slots) if (slot.live) self.drop(slot);
	self.slots.free();
	self.free_slots.free();
}

<*
 Add `value` as a dirty live entity in a free slot or a new one, and return the slot index.
 The store takes ownership of `value`, which must be allocated with the store's allocator.
*>
fn uint Store.insert(&self, any value, RenderFn render) {
	Slot fresh = { .value = value, .generation = 1, .live = true, .dirty = true, .render = render };

	if (try index = self.free_slots.pop()) {
		fresh.generation = self.slots[index].generation;
		self.slots[index] = fresh;
		return index;
	}
	self.slots.push(fresh);
	return (uint)self.slots.len() - 1;
}

<* The live slot at `index` when its generation and type match; STALE_HANDLE otherwise. *>
fn Slot*? Store.slot(&self, uint index, uint generation, typeid type) {
	if (index >= self.slots.len()) return qbui::STALE_HANDLE~;
	Slot* slot = &self.slots[index];
	if (!slot.live || slot.generation != generation || slot.value.type != type) return qbui::STALE_HANDLE~;
	return slot;
}

<* Free the entity at `index` and its element arena, and mark the slot free for reuse. *>
fn void Store.remove(&self, uint index) {
	if (self.removing) {
		uint generation = self.slots[index].generation;
		self.removing(self.removing_data, index);
		// what the hook ran, such as a coroutine's defers, may have released this entity already
		if (!self.slots[index].live || self.slots[index].generation != generation) return;
	}
	Slot* slot = &self.slots[index];
	ulong key = (ulong)index << 32 | slot.generation;
	self.drop(slot);
	slot.live = false;
	slot.generation++; // handles to the old entity no longer match
	self.released = true;
	self.free_slots.push(index);
	// what it owns goes with it, such as its signals
	foreach (i, &owned : self.slots) if (owned.live && owned.owner == key) self.remove((uint)i);
}

<* Release the entity at `index` with the live entity at `owner` (its generation now). *>
fn void Store.own(&self, uint index, uint owner) {
	self.slots[index].owner = (ulong)owner << 32 | self.slots[owner].generation;
}

<* Call the stop method of every live entity that has one. *>
fn void Store.stop_all(&self) {
	foreach (&slot : self.slots) if (slot.live && slot.stop) slot.stop(slot.value.ptr);
}

<* Record that the render, memo or effect at `reader` read the entity at `index` with `generation`. *>
fn void note_read(Store* store, uint reader, uint index, uint generation) {
	if (reader == index) return;
	Slot* slot = &store.slots[reader];
	ulong key = (ulong)index << 32 | generation;
	if (!slot.reads.is_initialized()) slot.reads.init(store.allocator, 4);
	if (!slot.reads.contains(key)) slot.reads.push(key);
}

<* Free the entity value of `slot` and its element arena; the slot stays live. *>
fn void Store.drop(&self, Slot* slot) {
	if (slot.dispose) slot.dispose(slot.value.ptr);
	slot.reads.free();
	alloc::free(self.allocator, slot.value.ptr);
	if (slot.arena) {
		slot.arena.free();
		alloc::free(self.allocator, slot.arena);
		slot.arena = null;
		slot.tree = null;
	}
}

module qbui;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* The handle's entity was released, or the handle never pointed at a live entity of its type. *>
excuse STALE_HANDLE;
// c3fmt on

<*
 Copy `value` into the App as a new entity owned by the entity of this context, as `create` does, and return its
 handle: it is released with that entity, as its signals are: `self.slider = cx.own(kit::slider(40, 0, 100, 1));`.
 For entities made in a handler, which would otherwise live until the App ends.
*>
macro Cx.own(&self, value) {
	Handle{$Typeof(value)} h = qbui::create{$Typeof(value)}(self, value);
	self.adopt(h);
	return h;
}

<*
 Release the entity of `handle` with the entity of this context from now on, as if `own` had made it; a stale handle
 does nothing. For a component that takes an entity made before it, such as the pan and zoom view of an editor.
*>
macro void Cx.adopt(&self, handle) {
	entity::Store* store = &self.app.entities;
	if (handle.index >= store.slots.len() || handle.index == self.entity) return;
	entity::Slot* slot = &store.slots[handle.index];
	if (slot.live && slot.generation == handle.generation) store.own(handle.index, self.entity);
}

module qbui <Type>;
import qbui::message, qbui::event_handler, std::time, std::thread, std::io;

<* A generational reference to an entity of type `Type`; it goes stale when the entity is released. *>
struct Handle {
	uint index;
	uint generation;
}

<*
 Copy `value` into the App's store as a new entity, which renders on the next frame when `Type` has a render
 method. Keys, text and pointer events reach it through the handlers of its elements (`cx.on_key_down`,
 `cx.on_text`, `cx.on_pointer_down`). A `free(&self)` method is called when the entity is released, or with the App,
 to free what it owns. A `stop(&self)` method is called when the App ends, before it waits for background tasks, to
 stop what they wait on: a child process, a socket. `ctx` is the App or a Cx.
*>
macro Handle create(ctx, Type value) => add(&qbui::app_of(ctx).entities, value);

<*
 The entity; a stale handle stops the app. The pointer stays valid until the entity is released. `ctx` is the App or
 a Cx; inside render, the view is rendered again whenever the entity is notified. Use `try_get` when the entity may
 be gone, and `edit` to change it.
*>
macro Type* Handle.get(self, ctx) => self.try_get(ctx)!!;

<*
 The entity, or STALE_HANDLE when it was released or the handle never pointed at a live entity of its type, as `get`
 reads it. `ctx` is the App or a Cx.
*>
macro Type*? Handle.try_get(self, ctx) {
	$if $defined(ctx.rendering):
		if (ctx.rendering) entity::note_read(&ctx.app.entities, ctx.reader(), self.index, self.generation);
	$endif
	return get_in(self, &qbui::app_of(ctx).entities);
}

<*
 The entity to change: it and the views that read it render again on the next frame, as after `notify`. For handlers
 and setup, not for render, which would render again every frame. A stale handle stops the app. `ctx` is the App or a
 Cx.
*>
macro Type* Handle.edit(self, ctx) {
	Store* store = &qbui::app_of(ctx).entities;
	Type* value = get_in(self, store)!!;
	store.slots[self.index].dirty = true;
	return value;
}

<*
 The entity as `get` gives it, but a render that peeks does not render again when the entity is notified: for
 reading what does not change what the view shows, such as a field to keep a handler in. A stale handle stops the
 app. `ctx` is the App or a Cx.
*>
macro Type* Handle.peek(self, ctx) => get_in(self, &qbui::app_of(ctx).entities)!!;

<*
 Give the focus to the entity: to its first focusable element, or the first one it shows later. `ctx` is the App or a
 Cx.
*>
macro void Handle.focus(self, ctx) => qbui::app_of(ctx).set_focus(self.index, self.generation);

<* Whether an element of the entity has the focus in any window. `ctx` is the App or a Cx. *>
macro bool Handle.focused(self, ctx) => qbui::app_of(ctx).has_focus_at(self.index, self.generation);

<* Free the entity; STALE_HANDLE when it is already gone. `ctx` is the App or a Cx. *>
macro void? Handle.release(self, ctx) => release_in(self, &qbui::app_of(ctx).entities);

<* Render the entity again on the next frame; a stale handle does nothing. `ctx` is the App or a Cx. *>
macro void Handle.notify(self, ctx) => (void)notify_in(self, &qbui::app_of(ctx).entities);

<*
 Run the body on the entity as a handler runs, with a Cx for it, then render it again unless the body called
 `cx.skip_render()`; for tests and code outside a handler that call methods taking a Cx:
 `h.@update(&app ; Cx* cx, kit::Editor* e) { e.act(cx, UNDO); };`. A stale handle stops the app. `ctx` is the App or
 a Cx.
*>
macro void Handle.@update(self, ctx; @body(Cx* cx, Type* value)) {
	App* app = qbui::app_of(ctx);
	Type* value = get_in(self, &app.entities)!!;
	Cx cx = { .app = app, .entity = self.index, .elements = &app.message_arena };
	@body(&cx, value);
	if (!cx.skip) app.entities.slots[self.index].dirty = true;
}

fn Handle add(Store* store, Type value) @private {
	Type* copy = alloc::new(store.allocator, Type, value);
	RenderFn render = null;
	$if $defined(Type.render):
		render = &render_of;
	$endif
	// entities got input through these methods before element handlers; stop them at compile time, not silently
	$if $defined(Type.key) &&& $Typeof(&Type.key)::params.len == 3
		&&& $Typeof(&Type.key)::params[2].type == KeyEvent::typeid:
		$error "entities no longer get keys through a key method: use cx.on_key_down on an element";
	$endif
	$if $defined(Type.text) &&& $Typeof(&Type.text)::params.len == 3
		&&& $Typeof(&Type.text)::params[2].type == TextEvent::typeid:
		$error "entities no longer get text through a text method: use cx.on_text on an element";
	$endif
	$if $defined(Type.pointer) &&& $Typeof(&Type.pointer)::params.len == 3
		&&& $Typeof(&Type.pointer)::params[2].type == PointerEvent::typeid:
		$error "entities no longer get pointer events through a pointer method: use cx.on_pointer_down on an element";
	$endif

	uint index = store.insert(copy, render);
	store.slots[index].name = Type::name;
	$if qbui::DEBUG_TOOLS:
		store.slots[index].describe = &describe_of;
	$endif
	// a method named update that is not `update(&self, Cx* cx, Msg msg)` is not a message handler
	$if $defined(Type.update) &&& $Typeof(&Type.update)::params.len == 3
		&&& $Typeof(&Type.update)::params[1].type == Cx*::typeid:
		// the message type: update's third parameter, after self and the Cx
		store.slots[index].update = &message::deliver{Type, $Typefrom($Typeof(&Type.update)::params[2].type)};
		store.slots[index].message = $Typefrom($Typeof(&Type.update)::params[2].type)::typeid;
	$endif
	$if $defined(Type.free):
		store.slots[index].dispose = &free_of;
	$endif
	$if HAS_STOP:
		store.slots[index].stop = &stop_of;
	$endif
	return { index, store.slots[index].generation };
}

fn Type*? get_in(Handle handle, Store* store) @private {
	return (Type*)store.slot(handle.index, handle.generation, Type::typeid)!.value.ptr;
}

fn void? release_in(Handle handle, Store* store) @private {
	store.slot(handle.index, handle.generation, Type::typeid)!;
	store.remove(handle.index);
}

fn void? notify_in(Handle handle, Store* store) @private {
	Slot* slot = store.slot(handle.index, handle.generation, Type::typeid)!;
	slot.dirty = true;
}

<* Write the handle as `#index`, as the debugging tools show entities. *>
fn sz? Handle.to_format(&self, Formatter* f) @dynamic => f.printf("#%d", self.index);

<*
 Write each field of the entity at `entity` as `name = value` lines; the fields of a struct field without its own
 format one level down. The DescribeFn stored for entities of `Type` in debug builds.
*>
fn void describe_of(DString* out, void* entity) {
	Type* value = entity;
	$foreach $m : Type::members:
		$if $Typeof(value.$m)::kind == STRUCT &&& !$defined(value.$m.to_format):
			$foreach $s : $Typeof(value.$m)::members:
				out.appendf("%s.%s = %s\n", $m.name, $s.name, value.$m.$s);
			$endforeach
		$else
			out.appendf("%s = %s\n", $m.name, value.$m);
		$endif
	$endforeach
}

<* Calls `Type.free`; the FreeFn stored for entities of `Type`. *>
fn void free_of(void* entity) {
	$if $defined(Type.free):
		((Type*)entity).free();
	$endif
}

// a stop method that takes more than self, such as a timer's, is something else
const bool HAS_STOP @private = $defined(Type.stop) &&& $Typeof(&Type.stop)::params.len == 1;

<* Calls `Type.stop`; the FreeFn stored for entities of `Type` that have one. *>
fn void stop_of(void* entity) {
	$if HAS_STOP:
		((Type*)entity).stop();
	$endif
}

<* Calls `Type.render`; the RenderFn stored for entities of `Type`. *>
fn void render_of(void* entity, Cx* cx) {
	$if $defined(Type.render):
		((Type*)entity).render(cx);
	$endif
}

<* The handle of the entity being updated or rendered. *>
fn Handle current(Cx* cx) => { cx.entity, cx.app.entities.slots[cx.entity].generation };

<* Queue `msg` for this entity's update. `ctx` is the App or a Cx. *>
macro void Handle.send(self, ctx, msg) {
	App* app = qbui::app_of(ctx);
	app.messages.push(self.envelope(&app.message_arena, msg));
}

<*
 Send `msg` to this entity once `delay` has passed (std::time Duration, microseconds). `ctx` is the App or a Cx.
 Returns the timer, for `cancel_timer`.
 @require (long)delay >= 0
*>
macro TimerId Handle.send_after(self, ctx, Duration delay, msg) {
	App* app = qbui::app_of(ctx);
	return app.add_timer(self.envelope(app.allocator, msg), $Typeof(msg)::size, delay, (Duration)0);
}

<*
 Send `msg` to this entity every `interval` (std::time Duration, microseconds), first when one interval has passed.
 `ctx` is the App or a Cx. Returns the timer, for `cancel_timer`.
 @require (long)interval > 0
*>
macro TimerId Handle.send_every(self, ctx, Duration interval, msg) {
	App* app = qbui::app_of(ctx);
	return app.add_timer(self.envelope(app.allocator, msg), $Typeof(msg)::size, interval, interval);
}

<*
 Run `work(input)` on a worker thread and send its result to this entity as a message, as `send` does; results
 arrive in the order the tasks finish. `work` gets a copy of `input` and must not touch the App or its entities;
 it may use `tmem` and `@pool`, but its result must not point into temp memory.
 Fails, after logging why, when no thread can be started. `ctx` is the App or a Cx.
*>
macro void? Handle.spawn(self, ctx, work, input) {
	var $Msg = $Typeof(work(input));
	Envelope e = {
		.index = self.index,
		.generation = self.generation,
		.type = Type::typeid,
		.deliver = &message::deliver{Type, $Msg},
		.label = $Msg::name,
		.describe = &message::describe{Type, $Msg},
	};
	return qbui::app_of(ctx).spawn_work(e, work, input);
}

<*
 Watch `path`, a file or a folder, and run `method` of this entity with a `FileChange` for each file created,
 modified, removed or renamed there: `h.watch_path(app, dir, &Editor.files_changed)!`, with
 `fn void Editor.files_changed(&self, Cx* cx, FileChange change)`. Changes are reported once none came for `debounce`
 (std::time Duration). A watched file need not exist yet, and replacing it, as editors save, reports it modified.
 `recursive` watches the folders below a watched folder too. Returns the watch, for `unwatch_path`; it stops when the
 entity is released. Fails, after logging why, when neither the path nor its folder exists. `ctx` is the App or a Cx.
 @require (long)debounce >= 0
*>
macro WatchId? Handle.watch_path(
	self,
	ctx,
	String path,
	method,
	bool recursive = false,
	Duration debounce = qbui::WATCH_DEBOUNCE
) {
	App* app = qbui::app_of(ctx);
	// assigning to the handler's own type makes a method of another shape a compile error
	event_handler::Method{Type, FileChange} m = method;
	EventHandler handler = {
		.index = self.index,
		.generation = self.generation,
		.type = Type::typeid,
		.deliver = &event_handler::call{Type, FileChange},
		.bind = &event_handler::bind{Type, FileChange},
		.method = alloc::clone(app.allocator, m),
		.event_type = FileChange::typeid,
		.label = $stringify(method),
	};
	return app.add_watch(path, handler, recursive, debounce);
}

<*
 Run `command` and run `method` of this entity with a `ProcessOutput` for each line the program writes to its
 standard output or error, then once when it exits: `h.run_process(app, { .args = { "c3ro", "build" } },
 &Workspace.build_output)!`, with `fn void Workspace.build_output(&self, Cx* cx, ProcessOutput output)`. Returns the
 program's id, for `write_process` and `end_process`; the program is killed when the entity is released. Fails, after
 logging why, when the program cannot be started. `ctx` is the App or a Cx.
*>
macro ProcessId? Handle.run_process(self, ctx, Command command, method) {
	App* app = qbui::app_of(ctx);
	// assigning to the handler's own type makes a method of another shape a compile error
	event_handler::Method{Type, ProcessOutput} m = method;
	EventHandler handler = {
		.index = self.index,
		.generation = self.generation,
		.type = Type::typeid,
		.deliver = &event_handler::call{Type, ProcessOutput},
		.bind = &event_handler::bind{Type, ProcessOutput},
		.method = alloc::clone(app.allocator, m),
		.event_type = ProcessOutput::typeid,
		.label = $stringify(method),
	};
	return app.add_process(command, handler);
}

<* `msg` for this entity, copied into `allocator`, ready to queue. *>
macro Envelope Handle.envelope(self, Allocator allocator, msg) {
	return {
		.index = self.index,
		.generation = self.generation,
		.type = Type::typeid,
		.deliver = &message::deliver{Type, $Typeof(msg)},
		.msg = alloc::clone(allocator, msg),
		.size = $Typeof(msg)::size,
		.label = $Typeof(msg)::name,
		.describe = &message::describe{Type, $Typeof(msg)},
	};
}
