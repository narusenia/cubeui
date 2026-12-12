module qbui;
import qbui::entity, qbui::message, qbui::logging, synx, std::core::mem::allocators, std::collections::list, std::collections::map, std::time, std::thread, std::math;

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

<*
 A window of the App: the backend's surface, the view that fills it, and the pointer and focus state inside it.
*>
struct Window {
	App* app;
	Surface surface; // null until a window opens on the backend, as in tests
	uint root_index; // the root view; root_generation 0 = not set
	uint root_generation;
	Element* hovered; // topmost element under the pointer, from the last layout
	Cursor cursor; // the cursor the backend shows
	ulong pressed; // key of the element a button went down on, so a render before the release keeps the click
	uint pressed_button; // 0 = none
	ulong press_hit; // key of the innermost element the left button is held down on, for pressed colors; 0 = none
	ulong held_key; // key of the element a press with pointer handlers was on, until its button goes up; 0 = none
	uint held_button;
	List{ulong} hover_keys; // keys of the hovered elements with enter or leave handlers
	List{Envelope} hover_leaves; // their `on_leave`, owned, for elements that leave the tree; no deliver = none
	float pointer_x, pointer_y;
	bool relative; // the pointer is hidden and reports how far it moves, until the held button goes up
	ThumbDrag thumb_drag; // a scroll bar thumb held down by the pointer
	ThumbDrag thumb_hover; // the thumb under the pointer; only `scroll`, `entity`, `generation` and `vertical` are set
	TrackHold track_hold; // a press held on a scroll bar's track, which pages again until the release
	uint focus_index; // the entity of the focused element; focus_generation 0 = none, so the root element gets keys
	uint focus_generation;
	ulong focus_key; // key of the focused element; 0 = the entity's first focusable element, found when needed
	bool text_input; // the backend sends TEXT and COMPOSE events
	float[4] text_caret; // where the backend was told the caret is
	bool redraw; // the backend asked for a frame, as after a resize
	bool transparent; // the window shows the desktop where the app draws nothing
	bool owns_root; // the root view was made for this window, so closing the window releases it
	HashMap{ulong, Moving} moving; // what elements with a transition showed, by key
	uint transition_pass; // counts run_transitions calls
	bool transitions_running; // an element was still moving in the last run_transitions
	Envelope close_guard; // sent in place of closing when the user asks to close; its message is owned; no deliver = none
	bool close_asked; // Cx.close_window: closes once the frame is drawn
	String title; // what the surface was last told to show, owned; null = the title it opened with
	bool edited;
	float[<2>] step_size; // what App.step lays the window out at; 0 = STEP_WIDTH by STEP_HEIGHT
}

<* The application: its entities, the message queue, its windows, fonts and the platform it runs on. *>
struct App {
	Allocator allocator;
	entity::Store entities;
	List{Envelope} messages;
	DynamicArenaAllocator message_arena;
	Drag drag; // a press on a draggable element, or a drag
	List{String} dropped; // paths of files dropped since the last FILE_DROP_END, in `allocator`
	float drop_x, drop_y; // where the last file was dropped
	Fonts fonts;
	Images images;
	List{ShaderSource} shaders; // from `shader`; elements name them by place
	List{IconData*} icons; // every icon read, by id - 1; the List is set up with the first
	HashMap{ulong, IconData*} icon_sets; // icons read from the SVG text of an Icon, by the text's address
	Platform platform; // set when the first window opens
	void* external_device; // optional native GPU device injected before the first window opens
	void* external_queue; // optional native GPU queue injected before the first window opens
	Menus menus; // the menu bar and the open context menu
	List{Window*} windows; // in `allocator`; the first one stays after its surface closes
	Window* window; // the window the current event, draw or layout is for
	Stats stats;
	Theme theme; // LIGHT or DARK as the system appearance asks; replace it with set_theme
	Theme theme_from; // set_theme moves `theme` from this one to theme_to
	Theme theme_to;
	Duration theme_start;
	Duration theme_duration;
	bool theme_moving;
	bool follow_system; // the theme follows the system appearance: from init until set_theme
	Theme[2] system_themes; // light, dark
	bool overlay; // draw the layout overlay; toggled with OVERLAY_KEY and OVERLAY_MODS
	List{LogEntry} log; // messages delivered while logging, a ring of at most MESSAGE_LOG_SIZE
	sz log_next; // where the next entry goes once the ring is full
	bool logging; // log delivered messages; set by log_messages
	bool log_changed; // a message was logged since the last frame
	bool picking; // the next press in a window picks the element under it for the inspector
	ulong picked; // Element.key of the last element picked
	ulong inspected; // Element.key of the element whose inspector row the pointer is over; outlined in its window
	uint inspector_index; // the inspector's entity; inspector_generation 0 = not open
	uint inspector_generation;
	bool warned_message_loop; // MAX_MESSAGES_PER_FRAME was hit once; warned only the first time
	uint link_pass; // counts link_views calls; slots are stamped with it
	bool warned_view_twice; // a view was mounted twice once; warned only the first time
	DString clipboard; // the clipboard without a backend, as in tests
	List{Global} globals;
	List{Computed} computed; // memos and effects, found by their entity and method
	bool respread; // a memo changed while another computed, so its readers need another pass
	uint stamp; // the last change stamped in this frame
	List{Timer} timers;
	TimerId last_timer;
	Clock started; // timers count from here
	bool time_fixed; // set_time was called: timers see fixed_time
	Duration fixed_time;
	Duration time; // `now` when the current frame started; every animation reads this one time
	HashMap{ulong, Animated} animated; // the motions of cx.tween and cx.spring calls
	bool warned_same_key; // two elements with a transition shared a key once; warned only the first time
	Mutex task_lock; // guards tasks and their finished order, which worker threads set
	List{Task*} tasks;
	ulong tasks_finished;
	Thread[] task_workers; // the pool; empty when each task starts a thread
	List{Task*} task_queue; // tasks waiting for a pool worker
	ConditionVariable task_ready;
	bool tasks_stopping;
	List{Watch*} watches; // files and folders watched for an entity; their threads report under task_lock
	WatchId last_watch;
	List{ChildProcess*} processes; // programs run for an entity; their threads report under task_lock
	ProcessId last_process;
	Scheduler coroutines; // the entities' coroutines, polled each frame with the App's time
	Duration coroutines_due; // when the next of their timers is due
	List{EntityCoroutine} entity_coroutines; // which entity each coroutine belongs to
	List{WorkThread*} work_threads; // started by `qbui::work`, joined once done
}

<* A delivered message, as the inspector's message log keeps it. *>
struct LogEntry @private {
	uint entity; // the slot index of the entity it went to
	String type; // that entity's type
	String label; // the message's type, or the handler as written
	String value; // the message as text, in the App's allocator; empty for a handler without an argument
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
	bool rendering; // in render, where reading an entity makes the view render again when it changes
	bool computing; // in a memo or effect of `entity`, whose reads are recorded in the slot at `computed`
	uint computed;
}

<* The slot that records what this Cx reads: the memo or effect being computed, else the entity. *>
fn uint Cx.reader(&self) @inline => self.computing ? self.computed : self.entity;

<* Set up an empty App whose entities, messages and fonts use `allocator`; free it with `free`. *>
fn App* App.init(&self, Allocator allocator) {
	self.allocator = allocator;
	self.entities.init(allocator);
	self.messages.init(allocator);
	self.windows.init(allocator);
	self.window = new_window(self);
	self.message_arena.init(allocator, MESSAGE_ARENA_PAGE);
	self.timers.init(allocator);
	self.globals.init(allocator);
	self.computed.init(allocator);
	self.tasks.init(allocator);
	self.task_queue.init(allocator);
	self.watches.init(allocator);
	self.processes.init(allocator);
	self.coroutines.init(&wake_for_coroutines, self, allocator);
	self.coroutines_due = synx::NEVER;
	self.entity_coroutines.init(allocator);
	self.work_threads.init(allocator);
	self.entities.removing = &end_entity_coroutines;
	self.entities.removing_data = self;
	self.task_lock.init()!!;
	self.task_ready.init()!!;
	self.started = clock::now();
	self.theme = LIGHT;
	self.follow_system = true;
	self.system_themes = { LIGHT, DARK };
	self.fonts.atlas.init(allocator); // glyphs and icons
	self.fonts.images = &self.images; // color glyphs
	self.fonts.colors.init(allocator);
	self.fonts.size = LIGHT.font_size.md;
	self.fonts.color = LIGHT.text;
	return self;
}

<*
 Supply an externally created native GPU device (`id<MTLDevice>` on macOS; on Windows and Linux a pointer to a
 `qbui_vulkan::ExternalGpu`, whose comment lists what the device needs) and optional command queue
 (`id<MTLCommandQueue>` on macOS; unused with Vulkan, whose queue is in the ExternalGpu) to adopt when the default
 backend starts. Call before opening the first window.
*>
fn void App.set_external_gpu(&self, void* device, void* queue = null) {
	self.external_device = device;
	self.external_queue = queue;
}

<*
 Stop the entities that have a `stop` method, every watch and every program, wait for running background tasks, then
 free the entities,
 the message queue and the loaded font.
*>
fn void App.free(&self) {
	end_drag(self);
	$if DEBUG_TOOLS:
		free_log(self);
	$endif
	foreach (p : self.dropped) p.free(self.allocator);
	self.dropped.free();
	join_work_threads(self, true); // they complete promises of the scheduler, so it goes after them
	self.work_threads.free();
	self.coroutines.free(); // cancelled while their entities live
	self.entity_coroutines.free();
	self.entities.removing = null;
	self.entities.stop_all(); // what tasks wait on, such as a child's pipe, closes before they are joined
	end_watches(self);
	end_processes(self);
	end_tasks(self);
	self.entities.free();
	self.messages.free();
	foreach (w : self.windows) free_window(w);
	self.windows.free();
	if (self.platform) self.platform.close();
	self.message_arena.free();
	free_menus(self);
	foreach (t : self.timers) alloc::free(self.allocator, t.envelope.msg);
	self.timers.free();
	self.globals.free();
	self.computed.free();
	self.clipboard.free();
	self.free_font();
	self.fonts.atlas.free();
	self.fonts.colors.free();
	self.images.free(self.allocator);
	self.shaders.free();
	free_icons(self);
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
		while (deliver_envelope(self, e) && e.next) e = *e.next;
	}

	self.messages.clear();
	self.message_arena.reset();
}

<*
 Queue `e`, copying a message that an element holds into the message arena: the element's arena is reset when its
 entity renders again and freed when it is released, either of which may happen before the message is delivered.
*>
fn void queue(App* self, Envelope e) @private => self.messages.push(owned(e, &self.message_arena));

// `e` with its element's message copied into `arena`.
fn Envelope owned(Envelope e, Allocator arena) @private {
	if (!e.size) return e;
	void* copy = alloc::malloc(arena, e.size);
	mem::copy(copy, e.msg, e.size);
	e.msg = copy;
	e.size = 0;
	return e;
}

<*
 Hand one message to its entity, which then renders again unless the handler called `cx.skip_render()`. True when
 the handler called `cx.propagate()`, or the entity was released after the send, so the next in a chain gets it.
*>
fn bool deliver_envelope(App* self, Envelope e) @private {
	entity::Slot*? slot = self.entities.slot(e.index, e.generation, e.type);
	if (catch slot) return true;
	$if DEBUG_TOOLS:
		if (self.logging) log_message(self, &e, slot);
	$endif
	// handlers that make messages, such as the items of a context menu, make them in the message arena
	Cx cx = { .app = self, .entity = e.index, .elements = &self.message_arena };
	e.deliver(slot.value.ptr, &cx, e.msg);
	// the slot list may have grown, so look again
	if (!cx.skip) self.entities.slots[e.index].dirty = true;
	return cx.propagating;
}

<* Render every dirty entity that has a render method; the others keep their last element tree. *>
fn void App.frame(&self) {
	self.time = self.now();
	step_theme(self);
	collect_tasks(self);
	collect_watches(self);
	collect_processes(self);
	fire_timers(self);
	step_drag_scroll(self);
	foreach (w : self.windows) step_track_hold(self, w);
	poll_coroutines(self);
	self.deliver_messages();
	reset_computes(self);
	spread_changes(self);
	run_effects(self);

	entity::Store* store = &self.entities;
	bool others_rendered = self.log_changed; // for the inspector
	self.log_changed = false;
	// by index, so a view made during a render, such as a region, renders in the same frame
	for (sz i = 0; i < store.slots.len(); i++) {
		if (render_slot(self, i)) others_rendered = true;
	}
	// a view made during a render in a slot freed earlier, below the pass, has not rendered yet
	for (bool made = true; made;) {
		made = false;
		for (sz i = 0; i < store.slots.len(); i++) {
			if (store.slots[i].renders || !store.slots[i].live || !store.slots[i].render) continue;
			if (render_slot(self, i)) others_rendered = true;
			made = made || store.slots[i].renders;
		}
	}
	foreach (&slot : store.slots) {
		if (slot.render) continue;
		slot.dirty = false; // its readers were marked above
		slot.stamp = 0;
		slot.repaint = false;
	}
	drop_unread_motions(self);
	$if DEBUG_TOOLS:
		refresh_inspector(self, others_rendered);
	$endif
	link_views(self);
}

<*
 Whether messages are queued, a timer is due, a task has finished, a watch saw changes, a program wrote or exited, a
 coroutine can go on, a drag scrolls, a transition runs, or a live entity is dirty.
*>
fn bool App.needs_frame(&self) {
	if (self.messages.len() || timer_due(self) || task_done(self) || watch_pending(self) || process_pending(self)) {
		return true;
	}
	if (self.coroutines.pending() || self.coroutines_due <= self.now()) return true;
	if (self.drag.scrolling) return true;
	foreach (w : self.windows) if (w.track_hold.held && w.track_hold.next <= self.now()) return true;
	foreach (w : self.windows) if (w.transitions_running) return true;
	if (self.theme_moving) return true;
	foreach (&slot : self.entities.slots) if (slot.live && (slot.dirty || slot.repaint || slot.pending)) return true;
	return false;
}

<*
 Run until the last window closes, or the platform quits. Waits for events, or the next timer, while nothing needs
 drawing. Returns at once when no window is open.
*>
fn void App.run(&self) {
	Platform platform = self.platform;
	if (!platform) return;
	load_default_font(self);
	apply_system_theme(self, (Duration)0);
	foreach (w : self.windows) w.redraw = true;

	while (self.has_windows()) {
		Event event;
		long wait_ms = redraw_asked(self) || self.needs_frame() ? 0 : self.wait_ms();
		while (platform.next_event(&event, wait_ms)) {
			if (event.kind == QUIT && !guard_quit(self)) return;
			@pool() {
				handle_event(self, event);
			};
			wait_ms = 0;
		}
		if (redraw_asked(self) || self.needs_frame()) self.draw();
		close_asked_windows(self);
	}
}

// One event, for the window it names.
fn void handle_event(App* self, Event event) @private {
	Window* w = self.window_of(event.window);
	if (!w) return; // the window closed meanwhile
	self.window = w;
	switch (event.kind) {
		case CLOSE: ask_close(self, w);
		case RESIZE:
		case REDRAW: w.redraw = true;
		case APPEARANCE:
			self.time = self.now(); // the last frame may be long ago; the transition starts now
			apply_system_theme(self, THEME_TRANSITION);
		case POINTER_MOVE:
		case POINTER_DOWN:
		case POINTER_UP: if (self.pointer(event)) w.redraw = true;
		case SCROLL: if (self.scroll(event)) w.redraw = true;
		case FILE_DROP:
		case FILE_DROP_END: self.drop_file(event);
		case MENU:
			self.choose_menu(event.menu);
			w.redraw = true;
		case TEXT:
		case COMPOSE: self.text(event);
		case KEY_DOWN:
		case KEY_UP:
			$if DEBUG_TOOLS:
				// every window: the overlay is the App's, and closing the inspector may have freed `w`
				if (self.overlay_key(event) || self.inspector_key(event)) {
					foreach (open : self.windows) open.redraw = true;
					break;
				}
			$endif
			self.key(event); // a queued message makes needs_frame true
		default: break;
	}
}

// Whether a window asked for a frame of its own.
fn bool redraw_asked(App* self) @private {
	foreach (w : self.windows) if (w.redraw) return true;
	return false;
}

<*
 Render what changed, then lay out and draw at its current size each open window that shows a view that rendered,
 asked for a frame, or still moves.
*>
fn void App.draw(&self) {
	Clock start = clock::now();
	@pool() {
		uint[] before = mem::temp_array(uint, self.entities.slots.len());
		foreach (i, &slot : self.entities.slots) before[i] = slot.renders;
		self.frame();
		// the theme and the overlay change every window
		bool all = self.theme_moving || self.overlay || self.windows.len() == 1;
		foreach (w : self.windows) {
			if (!w.surface) continue;
			if (all || w.redraw || w.transitions_running || shows_rendered(self, w, before)) draw_window(self, w);
		}
	};
	self.stats.frames++;
	self.stats.frame_time = start.to_now();
}

// Render the view at `i` if it is live and marked; true when it rendered a view other than the inspector.
fn bool render_slot(App* self, sz i) @private {
	entity::Store* store = &self.entities;
	entity::Slot* slot = &store.slots[i];
	if (!slot.live || !(slot.dirty || slot.repaint) || !slot.render) return false;
	if (!slot.arena) {
		slot.arena = alloc::new(store.allocator, DynamicArenaAllocator);
		slot.arena.init(store.allocator, ELEMENT_ARENA_PAGE);
	}
	slot.arena.reset();
	slot.dirty = false; // before render, so a notify during render asks for another frame
	slot.stamp = 0;
	slot.repaint = false;
	slot.reads.clear(); // render records what it reads again
	slot.renders++;
	Cx cx = { .app = self, .entity = (uint)i, .elements = slot.arena, .rendering = true };
	foreach (w : self.windows) w.hovered = null; // it pointed into a tree that is being rebuilt
	@pool() {
		slot.render(slot.value.ptr, &cx);
	}; // temp strings in render are freed here; elements copy what they keep
	self.stats.renders++;
	slot = &store.slots[i]; // render may create entities, which can move the slots
	slot.tree = cx.root;
	return i != self.inspector_index || !self.inspector_generation;
}

// Whether window `w` shows an entity that rendered since `before` held each slot's render count.
fn bool shows_rendered(App* self, Window* w, uint[] before) @private {
	Window* current = self.window;
	self.window = w;
	Element* root = self.root_tree();
	self.window = current;
	return root && rendered_under(self, root, before);
}

fn bool rendered_under(App* self, Element* e, uint[] before) @private {
	if (e.entity >= before.len || self.entities.slots[e.entity].renders != before[e.entity]) return true;
	for (Element* c = e.first_child; c; c = c.next) if (rendered_under(self, c, before)) return true;
	return false;
}

// Marks the entities of the scroll regions under `e` whose size layout changed, so they render at their new size, as
// lists that render only the rows in view and lines that wrap to the width need; true when there was one.
fn bool render_resized(App* self, Element* e) @private {
	bool found = false;
	bool resized = e.style.scroll && e.style.scroll.resized;
	bool measured = e.style.measure && e.style.measure.changed;
	if (resized || measured) {
		if (resized) e.style.scroll.resized = false;
		if (measured) e.style.measure.changed = false;
		if (e.entity < self.entities.slots.len()) self.entities.slots[e.entity].dirty = true;
		found = true;
	}
	for (Element* c = e.first_child; c; c = c.next) found = render_resized(self, c) || found;
	return found;
}

// Lay out the root view of `w` at the surface's size and draw it.
fn void draw_window(App* self, Window* w) @private {
	self.window = w;
	w.redraw = false;
	Surface surface = w.surface;
	Color background = w.transparent ? (Color) { } : self.theme.background;
	@pool() {
		List{Quad} quads;
		quads.tinit();
		List{ExternalTexture} external_textures;
		external_textures.tinit();
		Element* root = self.root_tree();
		if (root) {
			float[<2>] size = surface.size();
			layout(root, size.x, size.y, &self.fonts);
			if (render_resized(self, root)) w.redraw = true;
			self.run_transitions(root); // sets `hovered` where the elements are shown
			enter_and_leave(self, root, w.hovered); // elements that moved under a still pointer, or left the tree
			update_cursor(self);
			update_text_input(self, root);
			draw_list(
				root,
				&quads,
				w.hovered,
				&self.fonts,
				surface.scale(),
				pressed: self.pressed_element(),
				drop: self.drop_element(root),
				focused: self.focused_element(root),
				external_textures: &external_textures
			);
			draw_drag(self, root, &quads, surface.scale());
			$if DEBUG_TOOLS:
				self.draw_pick(w, &quads);
				if (self.overlay) {
					draw_outlines(root, &quads);
					self.draw_stats(&quads, surface.scale());
				}
			$endif
		} else {
			// nothing is shown, so nothing moves
			w.transitions_running = false;
			if (w.moving.allocator) w.moving.clear();
		}
		surface.draw(
			root ? clear_color(root, background) : background,
			quads.array_view(),
			&self.fonts.atlas,
			self.images.pixels.len ? &self.images : null,
			self.shaders.array_view(),
			external_textures.array_view()
		);
		self.stats.quads = quads.len();
	};
}

// The window's background: the root's color as drawn, or `background` when it has none, faded with the root.
fn Color clear_color(Element* root, Color background) @private {
	Color c = root.looked ? root.look.bg : root.style.bg;
	if (!c.a) c = background;
	float fade = math::clamp(root.looked ? root.look.fade : root.style.fade, 0f, 1f);
	c.a = (char)math::round(c.a * (1 - fade));
	return c;
}

// The backend asks for a frame of one window at once, as during a live resize.
fn void window_redraw(void* data) @private {
	Window* w = data;
	App* app = w.app;
	app.frame();
	if (w.surface) draw_window(app, w);
}

fn Window* new_window(App* app) @private {
	Window* w = alloc::new(app.allocator, Window);
	w.app = app;
	w.hover_keys.init(app.allocator);
	w.hover_leaves.init(app.allocator);
	app.windows.push(w);
	return w;
}

fn void free_window(Window* w) @private {
	if (w.surface && w.relative) w.surface.set_relative_pointer(false); // the OS hides the pointer for the whole app
	if (w.surface) w.surface.close();
	free_window_state(w);
	w.hover_keys.free();
	free_leaves(w);
	w.hover_leaves.free();
	w.moving.free();
	alloc::free(w.app.allocator, w);
}

<*
 Show the entity at slot `index` with `generation` in the backend's `surface`, which the App closes; the App's first
 window takes the first surface. Returns the window.
*>
fn Window* App.add_window(&self, Surface surface, uint index, uint generation) {
	Window* w = self.windows[0].surface ? new_window(self) : self.windows[0];
	if (w == self.windows[0] && w.root_generation) {
		// a closed first window: what it held belonged to the window that was shown in it
		List{ulong} hover_keys = w.hover_keys;
		free_leaves(w);
		List{Envelope} hover_leaves = w.hover_leaves;
		HashMap{ulong, Moving} moving = w.moving;
		hover_keys.clear();
		if (moving.allocator) moving.clear();
		*w = { .app = self, .hover_keys = hover_keys, .hover_leaves = hover_leaves, .moving = moving };
	}
	w.surface = surface;
	w.root_index = index;
	w.root_generation = generation;
	w.redraw = true;
	surface.set_window_area(&window_area, w);
	surface.set_redraw(&window_redraw, w);
	return w;
}

<* Let the App run on `platform`, which it closes in `free`; task workers may wake it from now on. *>
fn void App.set_platform(&self, Platform platform) {
	self.task_lock.@in_lock() {
		self.platform = platform;
	};
}

<* Close `w`; the App's first window stays, without a surface, when it was the last one. *>
fn void App.close_window(&self, Window* w) {
	$if DEBUG_TOOLS:
		close_inspector_with(self, w);
	$endif
	if (self.drag.window == w) end_drag(self);
	if (w.owns_root && w.root_index < self.entities.slots.len()) {
		// nothing else holds the handle of the view open_window made for it
		entity::Slot* root = &self.entities.slots[w.root_index];
		if (root.live && root.generation == w.root_generation) self.entities.remove(w.root_index);
	}
	w.owns_root = false;
	if (self.windows.len() == 1) {
		if (w.surface) w.surface.close();
		w.surface = null;
		free_window_state(w);
		return;
	}
	foreach (i, other : self.windows) {
		if (other != w) continue;
		self.windows.remove_at(i);
		break;
	}
	if (self.window == w) self.window = self.windows[0];
	free_window(w);
}

<* The window whose surface has `id`; 0 = the current window. Null when it closed. *>
fn Window* App.window_of(&self, ulong id) {
	if (!id) return self.window;
	foreach (w : self.windows) if (w.surface && w.surface.id() == id) return w;
	return null;
}

<* Whether a window is open on the backend. *>
fn bool App.has_windows(&self) {
	foreach (w : self.windows) if (w.surface) return true;
	return false;
}

<* Make the entity of `handle` the window's root view: its element tree fills the window and it gets the keys. *>
macro void App.set_root(&self, handle) {
	self.window.root_index = handle.index;
	self.window.root_generation = handle.generation;
}

<*
 Slot index of the window's root view, or -1 when it has no element tree yet or was released. Without `set_root`,
 the first entity with an element tree that no other view places.
*>
fn int App.root_entity(&self) {
	Window* w = self.window;
	if (w.root_generation) {
		if (w.root_index >= self.entities.slots.len()) return -1;
		entity::Slot* slot = &self.entities.slots[w.root_index];
		return slot.live && slot.generation == w.root_generation && slot.tree ? (int)w.root_index : -1;
	}
	// a view placed by another view is not the window's root
	foreach (i, &slot : self.entities.slots) {
		if (slot.live && slot.tree && (slot.mounted != self.link_pass || !self.link_pass)) return (int)i;
	}
	return -1;
}

<* The element tree of the window's root view, or null when no entity has one. *>
fn Element* App.root_tree(&self) {
	if (self.entities.released) link_views(self); // mounts may still point into a released view's tree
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

<*
 In update: render the entity of this context again on the next frame, but not the views that read it, for a change
 only it shows, such as a caret blink or a hover; it skips the render that update asks for by default.
*>
fn void Cx.repaint(&self) {
	self.skip = true;
	self.app.entities.slots[self.entity].repaint = true;
}

<* Render the entity of this context again on the next frame; in a region's render, only the region. *>
fn void Cx.notify(&self) => self.app.entities.slots[self.drawing()].dirty = true;

<* The slot of the view this context renders: the region being rendered, else its entity. *>
fn uint Cx.drawing(&self) {
	uint reader = self.reader();
	return self.app.entities.slots[reader].render ? reader : self.entity;
}
