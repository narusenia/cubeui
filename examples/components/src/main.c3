module components;
import qbui, qbui::kit, qbui::entity;

const String[*] SIZES = { "Small", "Medium", "Large" };
const String[*] FRUITS = { "Apple", "Banana", "Cherry", "Grape", "Lemon", "Mango", "Orange", "Peach", "Pear", "Plum" };
const String[*] TABS = { "General", "Editor", "Keys" };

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
}

fn void Gallery.click(&self, Cx* cx) => self.clicks++;

fn void Gallery.check(&self, Cx* cx) => self.checked = !self.checked;

fn void Gallery.choose_size(&self, Cx* cx, usz index) => self.size = index;

fn void Gallery.toggle_notify(&self, Cx* cx) => self.notify = !self.notify;

fn void Gallery.show(&self, Cx* cx, usz index) => self.tab = index;

fn void Gallery.confirm(&self, Cx* cx) => self.confirming = true;

fn void Gallery.cancel(&self, Cx* cx) => self.confirming = false;

fn void Gallery.toggle_theme(&self, Cx* cx) => cx.app.set_theme(cx.theme().dark ? qbui::LIGHT : qbui::DARK);

macro void @section(Cx* cx, String title; @body()) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 2 }) {
		cx.text(title, { .font_size = t.font_size.lg, .color = t.text });
		@body();
	};
}

fn void Gallery.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 6, .p = t.space * 6, .bg = t.background, .scroll = &self.page }) {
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
					kit::checkbox(cx, "Show line numbers", self.checked, cx.on_click(&Gallery.check));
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
					cx.@div({ .flex = COLUMN, .w = 200 }) {
						cx.view(self.name);
					};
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
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	Gallery gallery = {
		.volume = entity::create(&app, kit::slider(40, 0, 100, 1)),
		.color = entity::create(&app, kit::select(mem, { "Red", "Green", "Blue" })),
		.fruit = entity::create(&app, kit::list_box(mem, FRUITS[..], width: 180, height: 180)),
		.name = entity::create(&app, kit::text_field(mem, placeholder: "Your name")),
	};
	if (catch app.open_window({ .title = "components", .width = 760, .height = 720 }, gallery)) return 1;
	app.run();
	return 0;
}
