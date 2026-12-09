module components;
import qbui, qbui::kit, qbui::kit::headless, qbui::entity, std::math;

const String[*] SIZES = { "Small", "Medium", "Large" };
const String[*] FRUITS = { "Apple", "Banana", "Cherry", "Grape", "Lemon", "Mango", "Orange", "Peach", "Pear", "Plum" };
const String[*] TABS = { "General", "Editor", "Keys" };
const String[*] PANEL_TABS = { "Output", "Problems" };
const String SNIPPET = `// Type a word that is already here, such as "gal", to see completions.
fn void gallery() {
	int clicks = 0;
}
`;

// The gallery: the values the stateless controls show, and the components that keep their own.
struct Gallery {
	int clicks;
	bool checked;
	usz size;
	bool notify;
	usz tab;
	bool confirming;
	Page page; // shown beside the sidebar
	Scroll scroll; // of the page
	entity::Handle{kit::Slider} volume;
	entity::Handle{kit::RangeSlider} trim;
	entity::Handle{kit::Knob} gain;
	entity::Handle{kit::Knob} pan;
	entity::Handle{kit::ColorPicker} picker;
	entity::Handle{kit::GradientEditor} gradient;
	entity::Handle{kit::Select} color;
	entity::Handle{kit::ListBox} fruit;
	entity::Handle{kit::TextField} name;
	entity::Handle{kit::MenuBar} bar;
	entity::Handle{kit::Split} split;
	entity::Handle{kit::Editor} code;
	usz panel_tab;
	String last_command; // the menu item chosen last
	entity::Handle{headless::Slider} level; // a slider in a look of the gallery's own
	bool pill;
	int presses;
	entity::Handle{kit::Toaster} toaster;
	ulong building; // the loading toast, until its work is done
	int undone;
	entity::Handle{kit::Scrubber} opacity;
	entity::Handle{kit::Scrubber} rotation;
	entity::Handle{kit::Scrubber} time;
	entity::Handle{kit::Scrubber} position;
	entity::Handle{kit::Scrubber} frame;
	entity::Handle{kit::PanZoom} graph;
	entity::Handle{kit::NodeEditor} nodes;
	entity::Handle{kit::Chart} visits;
	entity::Handle{kit::Chart} sales;
	entity::Handle{kit::Chart} share;
	entity::Handle{kit::Chart} live;
	Signal{kit::ChartSeries[]} live_data;
	entity::Handle{kit::Scrubber} progress;
	bool reasoning_open;
	Measure reasoning;
	bool details_open;
	Measure details;
}

fn void Gallery.toggle_reasoning(&self, Cx* cx) => self.reasoning_open = !self.reasoning_open;

fn void Gallery.toggle_details(&self, Cx* cx) => self.details_open = !self.details_open;

// What the gallery's timers tell it.
enum GalleryMsg {
	BUILT, // the loading toast's work is done
}

fn void Gallery.update(&self, Cx* cx, GalleryMsg msg) {
	switch (msg) {
		case BUILT:
			self.toaster.update(
				cx,
				self.building,
				{ .title = "Built", .description = "in 2 seconds", .kind = SUCCESS }
			);
	}
}

fn void Gallery.toast(
	&self,
	Cx* cx
) => self.toaster.show(cx, { .title = "Event created", .description = "Sunday at 9:00" });

fn void Gallery.toast_kind(&self, Cx* cx, usz kind) {
	String[*] titles = { "", "Saved", "Update available", "Disk almost full", "Could not connect" };
	self.toaster.show(cx, { .title = titles[kind], .kind = (kit::ToastKind)kind });
}

fn void Gallery.toast_action(&self, Cx* cx) {
	self.toaster.show(cx, { .title = "File deleted", .action = "Undo", .on_action = cx.handler(&Gallery.undo) });
}

fn void Gallery.undo(&self, Cx* cx) => self.undone++;

fn void Gallery.toast_loading(&self, Cx* cx) {
	self.building = self.toaster.show(cx, { .title = "Building…", .kind = LOADING });
	entity::current{Gallery}(cx).send_after(cx, qbui::ms(2000), GalleryMsg.BUILT);
}

fn void Gallery.toast_kept(&self, Cx* cx) {
	self.toaster.show(
		cx,
		{ .title = "Stays until closed", .description = "Escape or × closes it", .duration = kit::TOAST_FOREVER }
	);
}

fn void Gallery.toast_custom(&self, Cx* cx) => self.toaster.show(cx, { .title = "Uploading", .custom = 1 });

// The custom toast: content of the gallery's own in place of the kit's card.
fn void upload_toast(Cx* cx, kit::Toast* toast) {
	cx.@div({ .flex = COLUMN, .grow = 1, .gap = 8, .p = 14, .rounded = 10, .bg = OWN, .shadow = cx.theme().shadow }) {
		cx.text(toast.title, { .color = qbui::rgb(0xffffff) });
		cx.@div({ .h = 6, .rounded = 3, .bg = qbui::rgb(0xffffff).alpha(80) }) {
			cx.box({ .w = 200, .rounded = 3, .bg = qbui::rgb(0xffffff) });
		};
	};
}

fn void Gallery.press_own(&self, Cx* cx) => self.presses++;

fn void Gallery.flip_pill(&self, Cx* cx) => self.pill = !self.pill;

const Color OWN = { 0xe0, 0x5a, 0x2b, 255 };

// A slider of the gallery's own look, with the kit's behavior: a row of bars filled up to the value.
fn void bars(headless::Slider* self, Cx* cx) {
	headless::@slider_track(cx, self, { .h = 24, .flex = ROW, .gap = 3, .align = END, .cursor = POINTER } ; float at) {
		for (int i = 0; i < 10; i++) {
			bool lit = i < self.fraction() * 10 + 0.5f;
			cx.box({ .w = 14, .h = 8 + i * 1.6f, .rounded = 2, .bg = lit ? OWN : OWN.alpha(48) });
		}
	};
}

fn void Gallery.click(&self, Cx* cx) => self.clicks++;

fn void Gallery.check(&self, Cx* cx) => self.checked = !self.checked;

fn void Gallery.choose_size(&self, Cx* cx, usz index) => self.size = index;

fn void Gallery.toggle_notify(&self, Cx* cx) => self.notify = !self.notify;

fn void Gallery.show(&self, Cx* cx, usz index) => self.tab = index;

fn void Gallery.confirm(&self, Cx* cx) => self.confirming = true;

fn void Gallery.cancel(&self, Cx* cx) => self.confirming = false;

fn void Gallery.show_panel_tab(&self, Cx* cx, usz index) => self.panel_tab = index;

fn void Gallery.command(&self, Cx* cx, String name) => self.last_command = name;

fn void Gallery.toggle_own_menus(&self, Cx* cx) => cx.draw_context_menus(!cx.menus().draw_context);

fn void Gallery.context_menu(&self, Cx* cx) {
	cx.show_menu(
		{
			{ .label = "Cut", .on = cx.handler(&Gallery.command, "Cut") },
			{ .label = "Copy", .on = cx.handler(&Gallery.command, "Copy") },
			{ },
			{ .label = "Disabled", .disabled = true },
			{ .label = "More", .items = { { .label = "Paste", .on = cx.handler(&Gallery.command, "Paste") } } },
		}
	);
}

fn void Gallery.toggle_theme(&self, Cx* cx) => cx.set_theme(cx.theme().dark ? qbui::LIGHT : qbui::DARK);

// The gallery's pages, one for each kind of component, chosen in the sidebar.
enum Page : (String title, String note, Lucide icon) {
	BUTTONS { "Buttons", "Kinds of button, enabled and disabled.", MOUSE_POINTER_CLICK },
	CHOICES { "Choices", "Check boxes, a switch and radio buttons.", CHECK },
	INPUTS { "Inputs", "A text field and a select.", TYPE },
	NUMBERS { "Numbers", "A slider, and scrubbers that change numbers when dragged sideways.", HASH },
	LISTS { "Lists and tabs", "A list box chosen from with the keys, and tabs.", LIST },
	OVERLAYS { "Tooltips and dialogs", "Popups over the page.", INFO },
	TOASTS { "Toasts", "Short notifications stacked in a corner.", CIRCLE_CHECK },
	LOADING { "Loading", "Shimmer, skeletons, spinners and progress, for work under way.", REFRESH_CW },
	SECTIONS { "Collapsible", "Sections that open and close, such as an agent's reasoning.", CHEVRON_DOWN },
	MENUS { "Menus", "The menu bar and a context menu.", MENU },
	LAYOUT { "Split and panel", "Panes resized by dragging, and a docked panel.", PANEL_BOTTOM },
	EDITOR { "Editor", "A code editor with word completion.", FILE_CODE },
	COLORS { "Colors", "A color picker, and a gradient whose stops it colors.", EYE },
	NODES { "Nodes", "Nodes linked by wires, in a view that pans and zooms.", GIT_BRANCH },
	CHARTS {
		"Charts",
		"Lines, areas, bars and a pie; the pointer shows the values, and a signal redraws one.",
		SQUARE_FUNCTION
	},
	PAN_ZOOM { "Pan and zoom", "A graph the wheel zooms and a middle drag, or Space and a drag, pans.", SEARCH },
	ICONS { "Icons", "The Lucide icons bundled with qbui.", BOX },
	OWN_LOOK { "Your own look", "The kit's behavior in a look of the app's own, with kit::headless.", PENCIL },
}

String[12] months = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" };
double[12] visits_web = { 42, 48, 61, 58, 72, 90, 104, 98, 83, 70, 55, 63 };
double[12] visits_app = { 20, 26, 30, 41, 44, 52, 61, 66, 70, 74, 81, 90 };
kit::ChartSeries[2] visits_series = {
	{ .name = "Web", .values = &visits_web },
	{ .name = "App", .values = &visits_app }
};
String[4] quarters = { "Q1", "Q2", "Q3", "Q4" };
String[4] regions = { "North", "East", "South", "West" };
double[4] sales_east = { 120, 150, 170, 140 };
double[4] sales_west = { 90, 110, 160, 180 };
kit::ChartSeries[2] sales_series = {
	{ .name = "East", .values = &sales_east },
	{ .name = "West", .values = &sales_west }
};
double[4] share_values = { 45, 25, 20, 10 };
kit::ChartSeries[1] share_series = { { .name = "Share", .values = &share_values } };
double[12] live_values = { 5, 8, 6, 9, 12, 10, 14, 11, 15, 13, 17, 16 };
kit::ChartSeries[1] live_series = { { .name = "Load", .values = &live_values } };
uint shuffle_seed = 7;

fn void Gallery.shuffle(&self, Cx* cx) {
	foreach (&v : live_values) {
		shuffle_seed = shuffle_seed * 1103515245 + 12345;
		*v = (double)((shuffle_seed >> 16) % 20 + 2);
	}
	self.live_data.notify(cx); // changed in place: set would find the same slice
}

fn void Gallery.picked(&self, Cx* cx) {
	self.gradient.get(cx)!!.set_color(self.picker.peek(cx)!!.color());
	self.gradient.notify(cx);
}

fn void Gallery.stop_chosen(&self, Cx* cx) {
	self.picker.peek(cx)!!.set(cx.app, self.gradient.peek(cx)!!.color());
	self.picker.notify(cx);
}

fn void Gallery.fit_graph(&self, Cx* cx) {
	self.graph.get(cx)!!.fit(-10, -1, 10, 1, margin: 16);
}

fn void Gallery.open_page(&self, Cx* cx, Page page) => self.page = page;

// One demo on a page: a card with the component's name, a line on what to try, and the component.
macro void @demo(Cx* cx, String title, String note; @body()) {
	Theme* t = cx.theme();
	Style card = {
		.flex = COLUMN,
		.border = 1,
		.border_color = t.border,
		.rounded = t.radius.lg,
	};
	cx.@div(card) {
		cx.@div({ .flex = COLUMN, .gap = t.space / 2, .px = t.space * 4, .py = t.space * 3 }) {
			cx.text(title, { .color = t.text });
			cx.text(note, { .color = t.muted, .font_size = t.font_size.sm });
		};
		cx.box({ .h = 1, .bg = t.border });
		cx.@div({ .flex = COLUMN, .gap = t.space * 3, .p = t.space * 4, .align = START }) {
			@body();
		};
	};
}

// The list of pages on the left, with the theme switch at its foot.
fn void Gallery.sidebar(&self, Cx* cx) {
	Theme* t = cx.theme();
	Style side = {
		.flex = COLUMN,
		.w = 210,
		.gap = 2,
		.p = t.space * 2,
		.bg = t.surface,
	};
	cx.@div(side) {
		cx.text("components", { .font_size = t.font_size.lg, .color = t.text, .px = t.space * 2, .py = t.space * 2 });
		foreach (page : Page::values) {
			bool current = page == self.page;
			Style row = {
				.flex = ROW,
				.align = CENTER,
				.gap = t.space * 2,
				.px = t.space * 2,
				.h = 30,
				.rounded = t.radius.md,
				.bg = current ? t.hover : { },
				.hover = { .bg = t.hover },
				.focused = { .border_color = t.focus },
				.border = 1,
				.border_color = { },
				.cursor = POINTER,
			};
			headless::@button(cx, row, cx.on_click(&Gallery.open_page, page)) {
				Color color = current ? t.text : t.muted;
				cx.icon(page.icon, { .w = 16, .color = color });
				cx.text(page.title, { .color = color, .nowrap = true });
			};
		}
		cx.box({ .grow = 1 });
		kit::button(cx, t.dark ? "Light theme" : "Dark theme", cx.on_click(&Gallery.toggle_theme), GHOST);
	};
}

fn void Gallery.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	bool panel = !self.split.get(cx)!!.collapsed;
	MenuItem[] file = {
		{ .label = "New", .keys = "primary+n", .on = cx.handler(&Gallery.command, "New") },
		{ .label = "Recent", .items = { { .label = "gallery.c3", .on = cx.handler(&Gallery.command, "Recent") } } },
		{ },
		{ .label = "Disabled", .disabled = true },
	};
	MenuItem[] view = {
		{ .label = "Dark Theme", .on = cx.handler(&Gallery.toggle_theme), .checked = t.dark },
		{
			.label = "Panel",
			.keys = "primary+j",
			.on = cx.handler(self.split, kit::SplitToggle.TOGGLE),
			.checked = panel
		},
	};
	cx.set_menu_bar({ { .label = "File", .items = file }, { .label = "View", .items = view } });
	cx.@div({ .flex = COLUMN, .grow = 1, .bg = t.background }) {
		cx.view(self.bar);
		cx.@div({ .flex = ROW, .grow = 1 }) {
			self.sidebar(cx);
			cx.box({ .w = 1, .bg = t.border });
			Style content = { .flex = COLUMN, .grow = 1, .gap = t.space * 4, .p = t.space * 8, .scroll = &self.scroll };
			cx.@div(content) {
				cx.@div({ .flex = COLUMN, .gap = t.space }) {
					cx.text(self.page.title, { .font_size = t.font_size.lg * 1.5f, .color = t.text });
					cx.text(self.page.note, { .color = t.muted });
				};
				self.show_page(cx);
			};
		};
		if (self.confirming) {
			kit::@dialog(cx, "Delete the file?", cx.on_click(&Gallery.cancel)) {
				cx.text("It cannot be brought back.", { .color = t.muted });
				cx.@div({ .flex = ROW, .gap = t.space * 2, .justify = END }) {
					kit::button(cx, "Cancel", cx.on_click(&Gallery.cancel));
					kit::button(cx, "Delete", cx.on_click(&Gallery.cancel), DANGER);
				};
			};
		}
		kit::ToastLook look = kit::toast_look(t);
		kit::@toasts(cx, self.toaster ; kit::Toast* toast) {
			if (toast.custom) {
				upload_toast(cx, toast);
			} else {
				kit::toast_card(cx, self.toaster, toast, look);
			}
		};
	};
}

fn void Gallery.show_page(&self, Cx* cx) {
	Theme* t = cx.theme();
	Style muted = { .color = t.muted };
	Style row = { .flex = ROW, .wrap = true, .gap = t.space * 2, .align = CENTER };
	switch (self.page) {
		case BUTTONS:
			@demo(cx, "Button", "Primary for the main action, Danger for one that destroys, Ghost for a quiet one.") {
				cx.@div(row) {
					kit::button(cx, "Default", cx.on_click(&Gallery.click));
					kit::button(cx, "Primary", cx.on_click(&Gallery.click), PRIMARY);
					kit::button(cx, "Danger", cx.on_click(&Gallery.click), DANGER);
					kit::button(cx, "Ghost", cx.on_click(&Gallery.click), GHOST);
					kit::button(cx, "Disabled", cx.on_click(&Gallery.click), disabled: true);
				};
				cx.textf("clicked %d times", self.clicks, style: muted);
			};
		case CHOICES:
			@demo(cx, "Check box and switch", "Click them, or Tab to one and press Space.") {
				kit::checkbox(
					cx,
					"Show line numbers",
					self.checked,
					cx.on_click(fn void (Gallery* g, Cx* c) => g.checked = !g.checked)
				);
				kit::checkbox(cx, "Disabled", true, cx.on_click(&Gallery.check), disabled: true);
				kit::toggle_switch(cx, "Notifications", self.notify, cx.on_click(&Gallery.toggle_notify));
			};
			@demo(cx, "Radio group", "One of several; the arrow keys move the choice.") {
				kit::@radio_group(cx, SIZES[..], self.size, &Gallery.choose_size);
			};
		case INPUTS:
			@demo(cx, "Text field", "Typing, selection, undo and the input method.") {
				cx.view(self.name);
			};
			@demo(cx, "Select", "A button that opens a list; Up and Down step while it is closed.") {
				cx.view(self.color);
			};
		case NUMBERS:
			@demo(cx, "Slider", "Drag the thumb, or use the arrow keys, Home and End.") {
				cx.view(self.volume);
				cx.textf("volume %.0f", self.volume.get(cx)!!.value, style: muted);
			};
			@demo(
				cx,
				"Range slider",
				"Two thumbs that cannot cross; a press takes the nearer one, which the keys then move."
			) {
				cx.view(self.trim);
				kit::RangeSlider* trim = self.trim.get(cx)!!;
				cx.textf("in %.0f, out %.0f", trim.low, trim.high, style: muted);
			};
			@demo(
				cx,
				"Knobs",
				"Drag up and down, Shift finer; the second points at the pointer. Double click resets."
			) {
				cx.@div({ .flex = ROW, .gap = t.space * 4, .align = CENTER }) {
					cx.view(self.gain);
					cx.textf("gain %.1f dB", self.gain.get(cx)!!.value, style: muted);
					cx.view(self.pan);
					cx.textf("pan %.2f", self.pan.get(cx)!!.value, style: muted);
				};
			};
			@demo(cx, "Scrubber", "Drag sideways: Shift is finer and Alt coarser. Click or Enter to type a value.") {
				cx.@div({ .flex = ROW, .gap = t.space * 3, .w = 420 }) {
					cx.view(self.opacity);
					cx.view(self.rotation);
					cx.view(self.time);
				};
			};
			@demo(cx, "Scrubbers of a vector", "Each axis drags and types alone; Tab goes on to the next axis.") {
				cx.@div({ .flex = ROW, .w = 420 }) {
					cx.view(self.position);
				};
				kit::Scrubber* p = self.position.get(cx)!!;
				cx.textf("position %.1f, %.1f, %.1f", p.value(0), p.value(1), p.value(2), style: muted);
			};
			@demo(
				cx,
				"An axis's own look",
				"Icons before the labels, the colors as bars along the axes, and each number right after its label."
			) {
				cx.@div({ .flex = ROW, .w = 280 }) {
					cx.view(self.frame);
				};
			};
		case LISTS:
			@demo(cx, "List box", "Click a row, or move with the arrow keys and Page Up and Down.") {
				cx.view(self.fruit);
			};
			@demo(cx, "Tabs", "The underlined tab is the page shown.") {
				kit::@tabs(cx, TABS[..], self.tab, &Gallery.show);
				cx.textf("The %s page", TABS[self.tab], style: muted);
			};
		case OVERLAYS:
			@demo(cx, "Tooltip and dialog", "Rest the pointer on the button for its tooltip; press it for a dialog.") {
				kit::@tooltip(cx, "Deletes nothing: this is a gallery") {
					kit::button(cx, "Delete…", cx.on_click(&Gallery.confirm), DANGER);
				};
			};
		case TOASTS:
			@demo(cx, "Kinds", "Each goes after a few seconds; the pointer over the stack holds them.") {
				cx.@div(row) {
					kit::button(cx, "Default", cx.on_click(&Gallery.toast));
					kit::button(cx, "Success", cx.on_click(&Gallery.toast_kind, (usz)1));
					kit::button(cx, "Info", cx.on_click(&Gallery.toast_kind, (usz)2));
					kit::button(cx, "Warning", cx.on_click(&Gallery.toast_kind, (usz)3));
					kit::button(cx, "Error", cx.on_click(&Gallery.toast_kind, (usz)4));
				};
			};
			@demo(
				cx,
				"With more",
				"An action button, a loading toast that turns into success, and content of your own."
			) {
				cx.@div(row) {
					kit::button(cx, "Action", cx.on_click(&Gallery.toast_action));
					kit::button(cx, "Loading", cx.on_click(&Gallery.toast_loading));
					kit::button(cx, "Until closed", cx.on_click(&Gallery.toast_kept));
					kit::button(cx, "Custom", cx.on_click(&Gallery.toast_custom));
				};
				cx.textf("undone %d times", self.undone, style: muted);
			};
		case LOADING:
			@demo(cx, "Shimmer", "A band of light crosses the text while an agent works.") {
				kit::shimmer(cx, "Thinking…");
				kit::shimmer(cx, "Reading 3 files", { .font_size = t.font_size.sm });
			};
			@demo(cx, "Skeleton", "Placeholders in the shape of content still loading.") {
				cx.@div({ .flex = ROW, .gap = t.space * 3, .align = CENTER }) {
					kit::skeleton(cx, { .w = 40, .h = 40, .rounded = 20 });
					cx.@div({ .flex = COLUMN, .gap = t.space * 2 }) {
						kit::skeleton(cx, { .w = 260, .h = 12 });
						kit::skeleton(cx, { .w = 180, .h = 12 });
					};
				};
			};
			@demo(cx, "Spinner and dots", "For waits of unknown length.") {
				cx.@div(row) {
					kit::spinner(cx);
					kit::spinner(cx, 24, t.primary);
					kit::pulse_dots(cx);
				};
			};
			@demo(cx, "Progress", "A bar and a ring; drag the scrubber to change how full they are.") {
				float done = (float)self.progress.get(cx)!!.value() / 100;
				cx.@div({ .flex = ROW, .gap = t.space * 4, .align = CENTER, .w = 420 }) {
					cx.@div({ .w = 90 }) {
						cx.view(self.progress);
					};
					kit::progress_bar(cx, done);
					kit::progress_ring(cx, done);
				};
			};
		case SECTIONS:
			@demo(cx, "Collapsible", "Click a header, or Tab to it and press Enter; the height moves as it opens.") {
				cx.@div({ .flex = COLUMN, .w = 420 }) {
					kit::@collapsible(
						cx,
						"Thought for 4 seconds",
						self.reasoning_open,
						cx.on_click(&Gallery.toggle_reasoning),
						&self.reasoning,
						muted: true
					) {
						cx.text(
							"The user wants the gallery easier to read, so each kind of component gets a page of its own.",
							{ .color = t.muted, .pl = t.space * 5, .py = t.space }
						);
					};
					kit::@collapsible(
						cx,
						"Details",
						self.details_open,
						cx.on_click(&Gallery.toggle_details),
						&self.details
					) {
						cx.@div({ .flex = COLUMN, .gap = t.space, .pl = t.space * 5, .py = t.space }) {
							cx.text("Arguments: { \"path\": \"src/main.c3\" }", muted);
							cx.text("Result: 370 lines", muted);
						};
					};
				};
			};
		case MENUS:
			@demo(cx, "Context menu", "Right-click the box. The menu bar is at the top of the window or the screen.") {
				Style area = {
					.w = 360,
					.h = 90,
					.border = 1,
					.border_color = t.border,
					.rounded = t.radius.md,
					.align = CENTER,
					.justify = CENTER,
				};
				cx.@div(area, cx.on_right_click(&Gallery.context_menu)) {
					cx.text("Right-click here", muted);
				};
				kit::checkbox(
					cx,
					"Context menus in the app's own look, also where the OS has them",
					cx.menus().draw_context,
					cx.on_click(&Gallery.toggle_own_menus)
				);
				cx.text(self.last_command.len ? self.last_command : "Nothing chosen yet", muted);
			};
		case LAYOUT:
			@demo(
				cx,
				"Split with a docked panel",
				"Drag the line between the panes; View > Panel opens the panel again."
			) {
				kit::@split(
					cx,
					self.split,
					{ .w = 520, .h = 220, .p = 1, .border = 1, .border_color = t.border } ; int pane
				) {
					if (pane == 0) {
						cx.text("The main pane.", { .p = t.space * 2, .color = t.muted });
					} else {
						kit::@panel(cx, self.split, PANEL_TABS[..], self.panel_tab, &Gallery.show_panel_tab) {
							cx.text(
								self.panel_tab == 0 ? "Nothing yet." : "No problems.",
								{ .p = t.space * 2, .color = t.muted }
							);
						};
					}
				};
			};
		case EDITOR:
			@demo(cx, "Editor", "Type a word that is already in the text, such as \"gal\", for completions.") {
				cx.@div({ .flex = COLUMN, .w = 560, .h = 220, .p = 1, .border = 1, .border_color = t.border }) {
					cx.view(self.code);
				};
			};
		case COLORS:
			self.picker.on_change(cx, cx.handler(&Gallery.picked));
			self.gradient.on_change(cx, cx.handler(&Gallery.stop_chosen));
			@demo(
				cx,
				"A color picker and a gradient",
				"Click the strip to add a stop, drag one off or press Delete to remove it; the picker colors the selected stop."
			) {
				cx.@div({ .flex = ROW, .gap = t.space * 6, .align = START }) {
					cx.view(self.picker);
					cx.@div({ .flex = COLUMN, .gap = t.space * 3 }) {
						cx.view(self.gradient);
						Gradient g = self.gradient.get(cx)!!.gradient;
						cx.box({ .w = 240, .h = 120, .rounded = t.radius.md, .bg_gradient = g });
					};
				};
			};
		case NODES:
			@demo(
				cx,
				"A node editor",
				"Drag a node to move it, or from a port to another to link them; drag from an input to move its link. "
					"Drag a box to select, press Delete to remove."
			) {
				cx.@div(
					{
						.flex = COLUMN,
						.w = 640,
						.h = 340,
						.border = 1,
						.border_color = t.border,
						.rounded = t.radius.md
					}
				) {
					cx.view(self.nodes);
				};
			};
		case CHARTS:
			@demo(cx, "Lines and areas", "Two series; the pointer shows the values of a month.") {
				cx.@div({ .w = 560 }) {
					cx.view(self.visits);
				};
			};
			@demo(cx, "Bars and a pie", "Bars side by side for each quarter, and the share of each region.") {
				cx.@div({ .flex = ROW, .gap = t.space * 4, .w = 640 }) {
					cx.@div({ .grow = 1 }) {
						cx.view(self.sales);
					};
					cx.@div({ .w = 220 }) {
						cx.view(self.share);
					};
				};
			};
			@demo(cx, "Following a signal", "The chart reads a signal; Shuffle changes the numbers and notifies it.") {
				cx.@div({ .flex = COLUMN, .gap = t.space * 2, .w = 560 }) {
					cx.view(self.live);
					cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
						kit::button(cx, "Shuffle", cx.on_click(&Gallery.shuffle));
						cx.text("A sparkline:", { .color = t.muted });
						kit::sparkline(cx, live_values[..]);
					};
				};
			};
		case PAN_ZOOM:
			@demo(cx, "A graph", "x zooms alone with the view's zoom_y off; y grows up. Press F to fit the curve.") {
				cx.@div({ .flex = COLUMN }, cx.on_key("f", &Gallery.fit_graph)) {
					kit::@pan_zoom(cx, self.graph, { .w = 560, .h = 300 } ; kit::PanZoom* v) {
						cx.canvas({ .grow = 1 }, &draw_graph, (GraphView) { v.x, v.y });
					};
				};
			};
		case ICONS:
			foreach (float size : { 16, 24 }) {
				@demo(cx, size == 16 ? "16 pixels" : "24 pixels", "Drawn as paths, in any color.") {
					cx.@div({ .flex = ROW, .wrap = true, .gap = t.space * 3, .align = CENTER, .w = 560 }) {
						foreach (icon : Lucide::values) cx.icon(icon, { .w = size, .color = t.text });
					};
				};
			}
		case OWN_LOOK:
			@demo(cx, "A button and a switch", "headless::@button and headless::@toggle with styles of the app.") {
				cx.@div(row) {
					Style own = {
						.px = 14,
						.py = 6,
						.rounded = 14,
						.bg = OWN,
						.hover = { .bg = OWN.alpha(200) },
						.focused = { .border_color = t.focus },
						.border = 2,
						.border_color = OWN,
						.cursor = POINTER,
					};
					headless::@button(cx, own, cx.on_click(&Gallery.press_own)) {
						cx.textf("pressed %d", self.presses, style: { .color = qbui::rgb(0xffffff) });
					};
					Style pill = {
						.w = 44,
						.h = 24,
						.p = 3,
						.rounded = 12,
						.bg = self.pill ? OWN : t.border,
						.cursor = POINTER
					};
					headless::@toggle(cx, pill, self.pill, cx.on_click(&Gallery.flip_pill) ; bool on) {
						cx.box({ .w = 18, .h = 18, .x = on ? 20 : 0, .rounded = 9, .bg = qbui::rgb(0xffffff) });
					};
				};
			};
			@demo(cx, "A slider", "headless::Slider with a skin of the app's own: bars lit up to the value.") {
				cx.view(self.level);
			};
	}
}

// A time in seconds as a time code at 24 frames a second, as video editors show it.
fn void timecode(double seconds, DString* out) {
	long frames = (long)math::round(seconds * 24);
	out.appendf("%02d:%02d:%02d", frames / (24 * 60), frames / 24 % 60, frames % 24);
}

// The gallery's components, created as entities of `app`.
fn Gallery new_gallery(App* app) {
	headless::Slider level = headless::slider(6, 0, 10, 1, width: 170);
	level.skin = &bars;
	kit::Editor code = kit::editor(SNIPPET);
	code.complete_words = true;
	kit::Scrubber time = kit::scrubber(72.5, step: 1.0 / 24, decimals: 3, min: 0);
	time.format = &timecode;
	kit::ScrubAxis[*] axes = {
		{ .value = 120, .label = "X", .color = { 0xe5, 0x48, 0x4d, 255 } },
		{ .value = -40, .label = "Y", .color = { 0x46, 0xa7, 0x58, 255 } },
		{ .value = 0, .label = "Z", .color = { 0x3e, 0x7b, 0xfa, 255 } },
	};
	kit::ScrubAxis[*] sides = {
		{ .value = 1920, .label = "W", .color = { 0xf5, 0x9e, 0x0b, 255 }, .icon = qbui::icon(Lucide.ARROW_RIGHT) },
		{ .value = 1080, .label = "H", .color = { 0x8b, 0x5c, 0xf6, 255 }, .icon = qbui::icon(Lucide.ARROW_UP) },
	};
	kit::PanZoom graph = kit::pan_zoom(60, min_scale: 1, max_scale: 2000, flip_y: true, zoom_y: false);
	graph.x.offset = -4.5; // 0, 0 near the middle of the view
	graph.y.offset = 2.3;
	kit::Scrubber frame = kit::scrubbers(sides[..], unit: "px", min: 1);
	kit::NodeEditor nodes = kit::node_editor(entity::create(app, kit::pan_zoom(min_scale: 0.5, max_scale: 2)));
	int noise = nodes.graph.add("Noise", 20, 30, outputs: { "value" });
	int color = nodes.graph.add("Color", 20, 160, outputs: { "color" });
	int mix = nodes.graph.add("Mix", 240, 70, { "a", "b", "amount" }, { "color" });
	nodes.graph.add("Output", 450, 90, { "color" });
	nodes.graph.connect(noise, 0, mix, 2);
	nodes.graph.connect(color, 0, mix, 0);
	frame.look_of = &bar_look;
	kit::Chart live = kit::chart(BAR, labels: months[..], height: 160);
	live.source = qbui::signal(app, (kit::ChartSeries[])live_series[..]);
	return {
		.volume = entity::create(app, kit::slider(40, 0, 100, 1)),
		.trim = entity::create(app, kit::range_slider(20, 80, 0, 100, 1, width: 240)),
		.gain = entity::create(app, kit::knob(0, -24, 24, 0.1)),
		.pan = entity::create(app, kit::knob(0, -1, 1, 0.01, around: true)),
		.picker = entity::create(app, kit::color_picker(app, qbui::rgb(0x3e93de))),
		.gradient = entity::create(
			app,
			kit::gradient_editor(qbui::linear_gradient(135, { { qbui::rgb(0x3e93de), 0 }, { qbui::rgb(0xe5484d), 1 } }))
		),
		.color = entity::create(app, kit::select({ "Red", "Green", "Blue" })),
		.fruit = entity::create(app, kit::list_box(FRUITS[..], width: 180, height: 180)),
		.name = entity::create(app, kit::text_field(placeholder: "Your name", width: 200)),
		.bar = entity::create(app, kit::menu_bar()),
		.split = entity::create(app, kit::split(80, min: 40, min_other: 40, sized: SECOND, vertical: true)),
		.code = entity::create(app, code),
		.level = entity::create(app, level),
		.toaster = entity::create(app, kit::toaster()),
		.opacity = entity::create(app, kit::scrubber(80, unit: "%", min: 0, max: 100)),
		.rotation = entity::create(app, kit::scrubber(45, step: 0.5, decimals: 1, unit: "°")),
		.time = entity::create(app, time),
		.position = entity::create(app, kit::scrubbers(axes[..], step: 0.5, decimals: 1, unit: "px")),
		.frame = entity::create(app, frame),
		.graph = entity::create(app, graph),
		.nodes = entity::create(app, nodes),
		.visits = entity::create(app, kit::chart(AREA, visits_series[..], months[..])),
		.sales = entity::create(app, kit::chart(BAR, sales_series[..], quarters[..])),
		.share = entity::create(app, kit::chart(PIE, share_series[..], regions[..])),
		.live = entity::create(app, live),
		.live_data = live.source,
		.progress = entity::create(app, kit::scrubber(60, unit: "%", min: 0, max: 100)),
	};
}

<* The axes of the graph's view, for drawing it. *>
struct GraphView {
	kit::ViewAxis x, y;
}

// A grid at the rulers' ticks and a damped sine wave, sampled every two pixels across the view.
fn void draw_graph(Canvas* c, GraphView view) {
	Color grid = { 0x80, 0x80, 0x80, 40 };
	headless::@ticks(&view.x, c.width, 60 ; double value, double at) {
		c.rect((float)at, 0, 1, c.height, grid);
	};
	headless::@ticks(&view.y, c.height, 60 ; double value, double at) {
		c.rect(0, (float)at, c.width, 1, grid);
	};
	c.begin_path();
	for (float px = 0; px <= c.width; px += 2) {
		double x = view.x.to_content(px);
		float py = (float)view.y.to_view(math::sin(x) * math::exp(-x * x / 50));
		if (px == 0) {
			c.move_to(px, py);
		} else {
			c.line_to(px, py);
		}
	}
	c.stroke({ 0x3e, 0x7b, 0xfa, 255 }, 2);
}

fn kit::ScrubberLook bar_look(Theme* t) {
	kit::ScrubberLook look = kit::scrubber_look(t);
	look.mark = BAR;
	look.number.justify = START; // the number right after the label
	return look;
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	Gallery gallery = new_gallery(&app);
	if (catch app.open_window({ .title = "components", .width = 980, .height = 720 }, gallery)) return 1;
	app.run();
	return 0;
}
