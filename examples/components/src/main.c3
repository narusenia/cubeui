module components;
import qbui, qbui::kit, qbui::kit::headless, qbui::entity;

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
	Scroll page;
	entity::Handle{kit::Slider} volume;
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
}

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

macro void @section(Cx* cx, String title; @body()) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2 }) {
		cx.text(title, { .font_size = t.font_size.lg, .color = t.text });
		@body();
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
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = t.space * 6, .p = t.space * 6, .scroll = &self.page }) {
			cx.@div({ .flex = ROW, .align = CENTER, .gap = t.space * 2 }) {
				cx.text("components", { .font_size = t.font_size.lg * 1.5f, .color = t.text, .grow = 1 });
				kit::button(cx, t.dark ? "Light theme" : "Dark theme", cx.on_click(&Gallery.toggle_theme), GHOST);
			};
			@section(cx, "Buttons") {
				cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
					kit::button(cx, "Default", cx.on_click(&Gallery.click));
					kit::button(cx, "Primary", cx.on_click(&Gallery.click), PRIMARY);
					kit::button(cx, "Danger", cx.on_click(&Gallery.click), DANGER);
					kit::button(cx, "Ghost", cx.on_click(&Gallery.click), GHOST);
					kit::button(cx, "Disabled", cx.on_click(&Gallery.click), disabled: true);
					cx.textf("clicked %d times", self.clicks, style: { .color = t.muted });
				};
			};
			@section(cx, "Choices") {
				cx.@div({ .flex = ROW, .gap = t.space * 8, .align = START }) {
					cx.@div({ .flex = COLUMN, .gap = t.space * 2 }) {
						kit::checkbox(
							cx,
							"Show line numbers",
							self.checked,
							cx.on_click(fn void (Gallery* g, Cx* c) => g.checked = !g.checked)
						);
						kit::checkbox(cx, "Disabled", true, cx.on_click(&Gallery.check), disabled: true);
						kit::toggle_switch(cx, "Notifications", self.notify, cx.on_click(&Gallery.toggle_notify));
					};
					kit::@radio_group(cx, SIZES[..], self.size, &Gallery.choose_size);
				};
			};
			@section(cx, "Values") {
				cx.@div({ .flex = ROW, .gap = t.space * 6, .align = START }) {
					cx.@div({ .flex = COLUMN, .gap = t.space * 2 }) {
						cx.view(self.volume);
						cx.textf("volume %.0f", self.volume.get(cx)!!.value, style: { .color = t.muted });
						cx.view(self.color);
						cx.view(self.name);
					};
					cx.view(self.fruit);
				};
			};
			@section(cx, "Tabs") {
				kit::@tabs(cx, TABS[..], self.tab, &Gallery.show);
				cx.textf("The %s page", TABS[self.tab], style: { .color = t.muted });
			};
			@section(cx, "Tooltips and dialogs") {
				cx.@div({ .flex = ROW, .gap = t.space * 2 }) {
					kit::@tooltip(cx, "Deletes nothing: this is a gallery") {
						kit::button(cx, "Delete…", cx.on_click(&Gallery.confirm), DANGER);
					};
				};
			};
			@section(cx, "Toasts") {
				cx.@div({ .flex = ROW, .wrap = true, .gap = t.space * 2, .align = CENTER }) {
					kit::button(cx, "Default", cx.on_click(&Gallery.toast));
					kit::button(cx, "Success", cx.on_click(&Gallery.toast_kind, (usz)1));
					kit::button(cx, "Info", cx.on_click(&Gallery.toast_kind, (usz)2));
					kit::button(cx, "Warning", cx.on_click(&Gallery.toast_kind, (usz)3));
					kit::button(cx, "Error", cx.on_click(&Gallery.toast_kind, (usz)4));
					kit::button(cx, "Action", cx.on_click(&Gallery.toast_action));
					kit::button(cx, "Loading", cx.on_click(&Gallery.toast_loading));
					kit::button(cx, "Until closed", cx.on_click(&Gallery.toast_kept));
					kit::button(cx, "Custom", cx.on_click(&Gallery.toast_custom));
					cx.textf("undone %d times", self.undone, style: { .color = t.muted });
				};
			};
			@section(cx, "Your own look, with kit::headless") {
				cx.@div({ .flex = ROW, .gap = t.space * 4, .align = CENTER }) {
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
					cx.view(self.level);
				};
			};
			@section(cx, "Menus") {
				cx.@div(
					{
						.p = t.space * 4,
						.border = 1,
						.border_color = t.border,
						.rounded = t.radius.md,
						.align = CENTER,
						.justify = CENTER,
					},
					cx.on_right_click(&Gallery.context_menu)
				) {
					cx.text("Right-click here for a context menu", { .color = t.muted });
				};
				kit::checkbox(
					cx,
					"Context menus in the app's own look, also where the OS has them",
					cx.menus().draw_context,
					cx.on_click(&Gallery.toggle_own_menus)
				);
				cx.text(
					self.last_command.len ? self.last_command : "Choose an item from the menu bar or the context menu",
					{ .color = t.muted }
				);
			};
			@section(cx, "Icons") {
				foreach (float size : { 16, 24 }) {
					cx.@div({ .flex = ROW, .wrap = true, .gap = t.space * 3, .align = CENTER }) {
						foreach (icon : Lucide::values) cx.icon(icon, { .w = size, .color = t.text });
					};
				}
			};
			@section(cx, "Split and panel") {
				kit::@split(cx, self.split, { .h = 200, .p = 1, .border = 1, .border_color = t.border } ; int pane) {
					if (pane == 0) {
						cx.text("Drag the splitter below; View > Panel opens the panel again.", { .p = t.space * 2 });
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
			@section(cx, "Editor and completion") {
				cx.@div({ .flex = COLUMN, .h = 160, .p = 1, .border = 1, .border_color = t.border }) {
					cx.view(self.code);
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
		};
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

// The gallery's components, created as entities of `app`.
fn Gallery new_gallery(App* app) {
	headless::Slider level = headless::slider(6, 0, 10, 1, width: 170);
	level.skin = &bars;
	kit::Editor code = kit::editor(SNIPPET);
	code.complete_words = true;
	return {
		.volume = entity::create(app, kit::slider(40, 0, 100, 1)),
		.color = entity::create(app, kit::select({ "Red", "Green", "Blue" })),
		.fruit = entity::create(app, kit::list_box(FRUITS[..], width: 180, height: 180)),
		.name = entity::create(app, kit::text_field(placeholder: "Your name", width: 200)),
		.bar = entity::create(app, kit::menu_bar()),
		.split = entity::create(app, kit::split(80, min: 40, min_other: 40, sized: SECOND, vertical: true)),
		.code = entity::create(app, code),
		.level = entity::create(app, level),
		.toaster = entity::create(app, kit::toaster()),
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	Gallery gallery = new_gallery(&app);
	if (catch app.open_window({ .title = "components", .width = 760, .height = 760 }, gallery)) return 1;
	app.run();
	return 0;
}
