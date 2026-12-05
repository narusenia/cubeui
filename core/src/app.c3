module cubeui;
import cubeui::entity, cubeui::message, cubeui::logging, std::core::mem::allocators, std::collections::list, std::collections::map, std::time, std::thread, std::math;

<* Page size of each entity's element arena, in bytes. *>
const sz ELEMENT_ARENA_PAGE = 4096;

<* Page size of the arena that holds queued messages, in bytes. *>
const sz MESSAGE_ARENA_PAGE = 4096;

<*
 Most messages delivered in one frame, those sent while delivering included. The rest are dropped, so entities that
 keep sending each other messages cannot hang the app.
*>
const sz MAX_MESSAGES_PER_FRAME = 100_000;

<*
 Whether the debugging tools (the layout overlay and `dump`) are compiled in: in safe builds (-O0, -O1), not in
 release builds.
*>
const bool DEBUG_TOOLS = $feat(SAFE_MODE);

<* Counters for spotting wasted work, kept in `App.stats`. *>
struct Stats {
	ulong frames; // frames drawn
	ulong renders; // calls of entity render methods
	sz quads; // quads drawn in the last frame
	NanoDuration frame_time; // render, layout and draw of the last frame
}

<* The application: its entities, the message queue, pointer state, fonts and the backend it runs on. *>
struct App {
	Allocator allocator;
	entity::Store entities;
	List{Envelope} messages;
	DynamicArenaAllocator message_arena;
	Element* hovered; // topmost element under the pointer, from the last layout
	Cursor cursor; // the cursor the backend shows
	ulong pressed; // key of the element a button went down on, so a render before the release keeps the click
	uint pressed_button; // 0 = none
	ulong press_hit; // key of the innermost element the left button is held down on, for pressed colors; 0 = none
	Drag drag; // a press on a draggable element, or a drag
	List{String} dropped; // paths of files dropped since the last FILE_DROP_END, in `allocator`
	float drop_x, drop_y; // where the last file was dropped
	ulong held_key; // key of the element a press with pointer handlers was on, until its button goes up; 0 = none
	uint held_button;
	List{ulong} hover_keys; // keys of the hovered elements with enter or leave handlers
	float pointer_x, pointer_y;
	ThumbDrag thumb_drag; // a scroll bar thumb held down by the pointer
	Fonts fonts;
	Images images;
	Backend backend; // set by run
	Stats stats;
	uint root_index; // the root view set with set_root; generation 0 = not set
	uint root_generation;
	Theme theme; // LIGHT after init; replace it with set_theme
	Theme theme_from; // set_theme moves `theme` from this one to theme_to
	Theme theme_to;
	Duration theme_start;
	Duration theme_duration;
	bool theme_moving;
	bool follow_system; // follow_system_theme was called
	Theme[2] system_themes; // light, dark
	bool overlay; // draw the layout overlay; toggled with OVERLAY_KEY and OVERLAY_MODS
	bool warned_message_loop; // MAX_MESSAGES_PER_FRAME was hit once; warned only the first time
	uint link_pass; // counts link_views calls; slots are stamped with it
	bool warned_view_twice; // a view was mounted twice once; warned only the first time
	uint focus_index; // the entity of the focused element; focus_generation 0 = none, so the root element gets keys
	uint focus_generation;
	ulong focus_key; // key of the focused element; 0 = the entity's first focusable element, found when needed
	bool text_input; // the backend sends TEXT and COMPOSE events
	float[4] text_caret; // where the backend was told the caret is
	DString clipboard; // the clipboard without a backend, as in tests
	List{Global} globals;
	List{Timer} timers;
	TimerId last_timer;
	Clock started; // timers count from here
	bool time_fixed; // set_time was called: timers see fixed_time
	Duration fixed_time;
	Duration time; // `now` when the current frame started; every animation reads this one time
	HashMap{ulong, Moving} moving; // what elements with a transition showed, by key
	HashMap{ulong, Animated} animated; // the motions of cx.tween and cx.spring calls
	uint transition_pass; // counts run_transitions calls
	bool transitions_running; // an element was still moving in the last run_transitions
	bool warned_same_key; // two elements with a transition shared a key once; warned only the first time
	Mutex task_lock; // guards tasks and their finished order, which worker threads set
	List{Task*} tasks;
	ulong tasks_finished;
	Thread[] task_workers; // the pool; empty when each task starts a thread
	List{Task*} task_queue; // tasks waiting for a pool worker
	ConditionVariable task_ready;
	bool tasks_stopping;
}

<* The one context type: what render and update get. *>
struct Cx {
	App* app;
	uint entity; // slot index of the entity being rendered or updated
	Allocator elements; // the element tree of this render goes here
	Element* root; // first element opened in this render
	Element* parent; // element that new elements go into
	bool skip; // update: skip_render was called
	bool propagating; // a key or text handler: propagate was called
}

<* Set up an empty App whose entities, messages and fonts use `allocator`; free it with `free`. *>
fn App* App.init(&self, Allocator allocator) {
	self.allocator = allocator;
	self.entities.init(allocator);
	self.messages.init(allocator);
	self.hover_keys.init(allocator);
	self.message_arena.init(allocator, MESSAGE_ARENA_PAGE);
	self.timers.init(allocator);
	self.globals.init(allocator);
	self.tasks.init(allocator);
	self.task_queue.init(allocator);
	self.task_lock.init()!!;
	self.task_ready.init()!!;
	self.started = clock::now();
	self.theme = LIGHT;
	return self;
}

<* Wait for running background tasks, then free the entities, the message queue and the loaded font. *>
fn void App.free(&self) {
	self.end_drag();
	foreach (p : self.dropped) p.free(self.allocator);
	self.dropped.free();
	self.end_tasks();
	self.entities.free();
	self.messages.free();
	self.hover_keys.free();
	self.message_arena.free();
	foreach (t : self.timers) alloc::free(self.allocator, t.envelope.msg);
	self.timers.free();
	self.globals.free();
	self.clipboard.free();
	self.free_font();
	self.images.free(self.allocator);
	self.moving.free();
	self.animated.free();
}

<* Deliver queued messages in send order, including those sent while delivering, up to MAX_MESSAGES_PER_FRAME. *>
fn void App.deliver_messages(&self) {
	for (sz i = 0; i < self.messages.len(); i++) {
		if (i == MAX_MESSAGES_PER_FRAME) {
			if (!self.warned_message_loop) {
				logging::warn(
					"dropped %d messages over %d in one frame; do entities keep sending each other messages?",
					self.messages.len() - i,
					MAX_MESSAGES_PER_FRAME
				);
				self.warned_message_loop = true;
			}
			break;
		}
		// a copy: delivering may grow the list; handlers that propagate pass the event to the next in its chain
		Envelope e = self.messages[i];
		while (self.deliver(e) && e.next) e = *e.next;
	}

	self.messages.clear();
	self.message_arena.reset();
}

<*
 Hand one message to its entity, which then renders again unless the handler called `cx.skip_render()`. True when
 the handler called `cx.propagate()`, or the entity was released after the send, so the next in a chain gets it.
*>
fn bool App.deliver(&self, Envelope e) {
	entity::Slot*? slot = self.entities.slot(e.index, e.generation, e.type);
	if (catch slot) return true;
	Cx cx = { .app = self, .entity = e.index };
	e.deliver(slot.value.ptr, &cx, e.msg);
	// the slot list may have grown, so look again
	if (!cx.skip) self.entities.slots[e.index].dirty = true;
	return cx.propagating;
}

<* Render every dirty entity that has a render method; the others keep their last element tree. *>
fn void App.frame(&self) {
	self.time = self.now();
	self.step_theme();
	self.collect_tasks();
	self.fire_timers();
	self.deliver_messages();
	self.spread_changes();

	entity::Store* store = &self.entities;
	foreach (i, &slot : store.slots) {
		if (!slot.live || !slot.dirty || !slot.render) continue;
		if (!slot.arena) {
			slot.arena = alloc::new(store.allocator, DynamicArenaAllocator);
			slot.arena.init(store.allocator, ELEMENT_ARENA_PAGE);
		}
		slot.arena.reset();
		slot.dirty = false; // before render, so a notify during render asks for another frame
		slot.reads.clear(); // render records what it reads again
		slot.renders++;
		Cx cx = { .app = self, .entity = (uint)i, .elements = slot.arena };
		self.hovered = null; // it pointed into a tree that is being rebuilt
		@pool() {
			slot.render(slot.value.ptr, &cx);
		}; // temp strings in render are freed here; elements copy what they keep
		self.stats.renders++;
		slot.tree = cx.root;
	}
	foreach (&slot : store.slots) if (!slot.render) slot.dirty = false; // its readers were marked above
	drop_unread_motions(self);
	self.link_views();
}

<* Whether messages are queued, a timer is due, a task has finished, a transition runs, or a live entity is dirty. *>
fn bool App.needs_frame(&self) {
	if (self.messages.len() || self.timer_due() || self.task_done() || self.transitions_running) return true;
	if (self.theme_moving) return true;
	foreach (&slot : self.entities.slots) if (slot.live && slot.dirty) return true;
	return false;
}

<* Run until the window is closed. Waits for events, or the next timer, while nothing needs drawing. *>
fn void App.run(&self, Backend backend) {
	// task workers wake the backend, so it changes under their lock, and they must not wake a closed window
	self.task_lock.@in_lock() {
		self.backend = backend;
	};
	defer self.task_lock.@in_lock() {
		self.backend = null;
	};
	backend.set_window_area(&app_window_area, self);
	backend.set_redraw(&app_redraw, self);
	apply_system_theme(self, (Duration)0);

	bool redraw = true;
	while (true) {
		Event event;
		long wait_ms = redraw || self.needs_frame() ? 0 : self.wait_ms();
		while (backend.next_event(&event, wait_ms)) {
			switch (event.kind) {
				case QUIT: return;
				case RESIZE:
				case REDRAW: redraw = true;
				case APPEARANCE:
					self.time = self.now(); // the last frame may be long ago; the transition starts now
					apply_system_theme(self, THEME_TRANSITION);
				case POINTER_MOVE:
				case POINTER_DOWN:
				case POINTER_UP: if (self.pointer(event)) redraw = true;
				case SCROLL: if (self.scroll(event)) redraw = true;
				case FILE_DROP:
				case FILE_DROP_END: self.drop_file(event);
				case TEXT:
				case COMPOSE: self.text(event);
				case KEY_DOWN:
				case KEY_UP:
					$if DEBUG_TOOLS:
						if (self.overlay_key(event)) {
							redraw = true;
							break;
						}
					$endif
					self.key(event); // a queued message makes needs_frame true
				default: break;
			}
			wait_ms = 0;
		}

		if (!redraw && !self.needs_frame()) continue;
		self.draw(backend);
		redraw = false;
	}
}

<* Render what changed, lay out at the backend's current size and draw. *>
fn void App.draw(&self, Backend backend) {
	Clock start = clock::now();
	self.frame();

	@pool() {
		List{Quad} quads;
		quads.tinit();
		Element* root = self.root_tree();
		if (root) {
			float[<2>] size = backend.size();
			layout(root, size.x, size.y, tmem, &self.fonts);
			self.run_transitions(root); // sets `hovered` where the elements are shown
			self.update_cursor();
			self.update_text_input(backend, root);
			draw_list(
				root,
				&quads,
				self.hovered,
				&self.fonts,
				backend.scale(),
				pressed: self.pressed_element(),
				drop: self.drop_element(root)
			);
			self.draw_drag(root, &quads, backend.scale());
			$if DEBUG_TOOLS:
				if (self.overlay) {
					draw_outlines(root, &quads);
					self.draw_stats(&quads, backend.scale());
				}
			$endif
		} else {
			// nothing is shown, so nothing moves
			self.transitions_running = false;
			if (self.moving.allocator) self.moving.clear();
		}
		backend.draw(
			root ? clear_color(root) : { },
			quads.array_view(),
			self.fonts.loaded ? &self.fonts.atlas : null,
			self.images.pixels.len ? &self.images : null
		);
		self.stats.quads = quads.len();
	};

	self.stats.frames++;
	self.stats.frame_time = start.to_now();
}

// The window's background: the root's color as drawn, faded with it.
fn Color clear_color(Element* root) @private {
	Color c = root.looked ? root.look.bg : root.style.bg;
	float fade = math::clamp(root.looked ? root.look.fade : root.style.fade, 0f, 1f);
	c.a = (char)math::round(c.a * (1 - fade));
	return c;
}

fn void app_redraw(void* data) @private {
	App* app = data;
	app.draw(app.backend);
}

<* Make the entity of `handle` the window's root view: its element tree fills the window and it gets the keys. *>
macro void App.set_root(&self, handle) {
	self.root_index = handle.index;
	self.root_generation = handle.generation;
}

<*
 Slot index of the window's root view, or -1 when it has no element tree yet or was released. Without `set_root`,
 the first entity with an element tree that no other view places.
*>
fn int App.root_entity(&self) {
	if (self.root_generation) {
		if (self.root_index >= self.entities.slots.len()) return -1;
		entity::Slot* slot = &self.entities.slots[self.root_index];
		return slot.live && slot.generation == self.root_generation && slot.tree ? (int)self.root_index : -1;
	}
	// a view placed by another view is not the window's root
	foreach (i, &slot : self.entities.slots) {
		if (slot.live && slot.tree && (slot.mounted != self.link_pass || !self.link_pass)) return (int)i;
	}
	return -1;
}

<* The element tree of the window's root view, or null when no entity has one. *>
fn Element* App.root_tree(&self) {
	if (self.entities.released) self.link_views(); // mounts may still point into a released view's tree
	int index = self.root_entity();
	return index < 0 ? null : self.entities.slots[index].tree;
}

<* The App of `ctx`, which is the App or a Cx; lets functions take either. *>
macro App* app_of(ctx) {
	$if $defined(ctx.app):
		return ctx.app;
	$else
		return ctx;
	$endif
}

<* In update: this message changed nothing shown, so the entity need not render again (it does by default). *>
fn void Cx.skip_render(&self) => self.skip = true;

<* In a key or text handler: pass the event on to the next handler up the tree, as if this one had none. *>
fn void Cx.propagate(&self) => self.propagating = true;

<* Render the entity of this context again on the next frame. *>
fn void Cx.notify(&self) => self.app.entities.slots[self.entity].dirty = true;
