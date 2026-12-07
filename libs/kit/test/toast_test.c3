module qbui::kit::toast_test;
import qbui, qbui::kit, qbui::kit::headless, qbui::entity, flex, std::time;

// A window that lays out the toasts of its toaster, each a 40 high box, and notes which it drew.
struct Host {
	entity::Handle{headless::Toaster} toaster;
	headless::ToastStack stack;
	ulong[8] drawn; // ids, in the order the body got them
	int count;
	ulong custom_seen; // `custom` of the last toast the body got
}

fn void Host.render(&self, Cx* cx) {
	self.count = 0;
	cx.@div({ .grow = 1 }) {
		headless::@toaster(cx, self.toaster, self.stack ; headless::Toast* t) {
			self.drawn[self.count++] = t.id;
			if (t.custom) self.custom_seen = t.custom;
			cx.box({ .h = 40 });
		};
	};
}

// A window that lays out the toasts of its toaster in the kit's look with less padding in the cards.
struct TightCards {
	entity::Handle{headless::Toaster} toaster;
}

fn void TightCards.render(&self, Cx* cx) {
	cx.@div({ .grow = 1 }) {
		kit::toasts(cx, self.toaster, look_of: &tight_cards);
	};
}

// An app's own look: the kit's, with less padding in the cards.
fn kit::ToastLook tight_cards(Theme* t) {
	kit::ToastLook look = kit::toast_look(t);
	look.card.p = 4;
	return look;
}

// A window, 400 x 300, with a toaster whose toasts stay `duration`.
struct Setup {
	App app;
	entity::Handle{headless::Toaster} toaster;
	entity::Handle{Host} host;
}

fn void Setup.init(
	&self,
	Duration duration = headless::TOAST_DURATION,
	headless::ToastStack stack = headless::TOAST_STACK
) {
	self.app.init(mem);
	self.app.set_time((Duration)0);
	self.toaster = entity::create(&self.app, headless::toaster(duration));
	self.host = entity::create(&self.app, (Host) { .toaster = self.toaster, .stack = stack });
	self.app.set_root(self.host);
	self.step();
}

fn void Setup.free(&self) => self.app.free();

fn void Setup.step(&self) {
	self.app.frame();
	@pool() {
		qbui::layout(self.app.root_tree(), 400, 300, tmem);
	};
}

// Move the frame time to `now` and run a frame.
fn void Setup.at(&self, Duration now) {
	self.app.set_time(now);
	self.step();
}

fn Cx Setup.cx(&self) => { .app = &self.app, .entity = self.host.index };

fn headless::Toaster* Setup.get(&self) => self.toaster.get(&self.app)!!;

fn ulong Setup.add(&self, String title, headless::ToastKind kind = DEFAULT, Duration duration = (Duration)0) {
	Cx cx = self.cx();
	ulong id = self.toaster.show(&cx, { .title = title, .description = "details", .kind = kind, .duration = duration });
	self.step();
	return id;
}

fn Element* Setup.stack(&self) => self.app.root_tree().first_child; // the popup

fn Element* find_toast_text(Element* e, String text) {
	if (e.text == text) return e;
	for (Element* c = e.first_child; c; c = c.next) {
		Element* found = find_toast_text(c, text);
		if (found) return found;
	}
	return null;
}

fn void Setup.pointer(&self, float x, float y) {
	self.app.pointer({ .kind = POINTER_MOVE, .x = x, .y = y });
	self.step();
}

module qbui::kit::toast_test @test;
import qbui, qbui::kit, qbui::kit::headless, qbui::entity, flex, std::time;

fn void a_toast_goes_after_its_duration_and_its_strings_are_freed() {
	Setup s;
	s.init();
	defer s.free();
	ulong id = s.add("Saved");
	headless::Toast* t = s.get().find(id)!!;
	test::eq(t.title, "Saved");
	test::eq(t.description, "details");

	s.at(kit::TOAST_DURATION - qbui::ms(1));
	test::@check(!t.dismissed);
	s.at(kit::TOAST_DURATION);
	test::@check(t.dismissed, "its duration passed");
	test::eq(s.get().toasts.len(), 1); // still going away
	s.at(kit::TOAST_DURATION + headless::TOAST_MOTION);
	test::eq(s.get().toasts.len(), 0);
}

fn void the_pointer_over_the_stack_expands_it_and_holds_the_durations() {
	Setup s;
	s.init();
	defer s.free();
	ulong id = s.add("Saved");
	s.at(qbui::ms(1000));
	flex::Rect r = s.stack().rect;
	s.pointer(r.x + 10, r.y + 10);
	test::@check(s.get().hovered);

	s.at(qbui::ms(60_000));
	test::@check(!s.get().find(id)!!.dismissed, "held while the pointer is over it");
	s.pointer(1, 1);
	s.at(qbui::ms(62_999)); // 3 s were left
	test::@check(!s.get().find(id)!!.dismissed);
	s.at(qbui::ms(63_000));
	test::@check(s.get().find(id)!!.dismissed);
}

fn void a_toast_goes_by_hand_by_its_close_message_or_escape() {
	Setup s;
	s.init();
	defer s.free();
	ulong first = s.add("One");
	ulong second = s.add("Two");
	Cx cx = s.cx();
	s.toaster.dismiss(&cx, first);
	s.step();
	test::@check(s.get().find(first)!!.dismissed);

	s.at(qbui::ms(1000)); // the first went
	test::eq(s.get().toasts.len(), 1);
	flex::Rect r = s.stack().first_child.rect;
	s.app.pointer({ .kind = POINTER_DOWN, .x = r.x + 5, .y = r.y + 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	s.app.pointer({ .kind = POINTER_UP, .x = r.x + 5, .y = r.y + 5, .button = qbui::LEFT_BUTTON, .clicks = 1 });
	s.step();
	s.app.key({ .kind = KEY_DOWN, .key = ESCAPE });
	s.app.key({ .kind = KEY_UP, .key = ESCAPE });
	s.step();
	test::@check(s.get().find(second)!!.dismissed, "Escape on the focused toast");
}

fn void a_loading_toast_stays_until_it_is_updated_and_then_goes() {
	Setup s;
	s.init();
	defer s.free();
	ulong id = s.add("Building", LOADING);
	s.at(qbui::ms(60_000));
	headless::Toast* t = s.get().find(id)!!;
	test::@check(!t.dismissed, "loading");

	Cx cx = s.cx();
	s.toaster.update(&cx, id, { .title = "Built", .description = "in 2 s", .kind = SUCCESS });
	s.step();
	test::eq(t.title, "Built");
	test::eq(t.description, "in 2 s");
	test::@check(t.kind == SUCCESS);
	s.at(qbui::ms(60_000) + kit::TOAST_DURATION);
	test::@check(t.dismissed);
}

fn void a_toast_kept_forever_stays_until_dismissed() {
	Setup s;
	s.init();
	defer s.free();
	ulong kept = s.add("Kept", duration: kit::TOAST_FOREVER);
	ulong usual = s.add("Usual");
	s.at(qbui::ms(3_600_000));
	s.at(qbui::ms(3_600_000) + headless::TOAST_MOTION);
	test::@check(!s.get().find(kept)!!.dismissed, "an hour later");
	test::@check(@catch(s.get().find(usual)), "the other went");

	Cx cx = s.cx();
	s.toaster.dismiss(&cx, kept);
	s.step();
	s.at(qbui::ms(3_600_000) + headless::TOAST_MOTION * 2);
	test::eq(s.get().toasts.len(), 0);
}

fn void a_toaster_kept_forever_keeps_toasts_without_a_duration() {
	Setup s;
	s.init(kit::TOAST_FOREVER);
	defer s.free();
	ulong kept = s.add("Kept");
	ulong timed = s.add("Timed", duration: qbui::ms(1000));
	s.at(qbui::ms(3_600_000));
	s.at(qbui::ms(3_600_000) + headless::TOAST_MOTION);
	test::@check(!s.get().find(kept)!!.dismissed);
	test::@check(@catch(s.get().find(timed)), "a toast's own duration still counts");
}

fn void the_newest_toasts_show_in_front_and_the_oldest_wait() {
	Setup s;
	s.init();
	defer s.free();
	for (int i = 0; i < 5; i++) s.add("Toast");
	s.at(qbui::ms(1000));
	Host* host = s.host.get(&s.app)!!;
	test::eq(host.count, 3);
	test::eq(host.drawn[0], (ulong)3);
	test::eq(host.drawn[2], (ulong)5); // last, drawn in front

	// stacked at the bottom right: the front one 24 from the corner, the older ones peeking out above it
	Element* front = s.stack().first_child.next.next;
	test::eq(front.rect.x, 400 - 24 - 356);
	test::eq(front.rect.y, 300 - 24 - 40);
	test::eq(s.stack().first_child.next.rect.y, 300 - 24 - 40 - 10);
	test::eq(s.stack().first_child.rect.y, 300 - 24 - 40 - 20);
}

fn void an_expanded_stack_at_the_top_lists_the_newest_first() {
	Setup s;
	s.init(stack: { ...headless::TOAST_STACK, .position = TOP_CENTER, .expand = true });
	defer s.free();
	for (int i = 0; i < 2; i++) s.add("Toast");
	s.at(qbui::ms(1000));
	Host* host = s.host.get(&s.app)!!;
	test::eq(host.drawn[0], (ulong)2);
	test::eq(host.drawn[1], (ulong)1);
	Element* newest = s.stack().first_child;
	test::eq(newest.rect.x, (400 - 356) / 2);
	test::eq(newest.rect.y, 24);
	test::eq(newest.next.rect.y, 24 + 40 + 12);
}

fn void the_body_gets_the_toast_with_its_custom_mark() {
	Setup s;
	s.init(stack: { ...headless::TOAST_STACK, .position = TOP_LEFT });
	defer s.free();
	Cx cx = s.cx();
	s.toaster.show(&cx, { .title = "Uploading", .custom = 7 });
	s.at(qbui::ms(1000));
	test::eq(s.host.get(&s.app)!!.custom_seen, (ulong)7);
	test::eq(s.stack().rect.x, 24);
	test::eq(s.stack().rect.y, 24);
}

struct Undo {
	int undone;
}

fn void Undo.undo(&self, Cx* cx) => self.undone++;

fn void the_action_button_sends_its_message_and_dismisses_the_toast() {
	Setup s;
	s.init();
	defer s.free();
	entity::Handle{Undo} undo = entity::create(&s.app, (Undo) { });
	ulong id;
	@pool() {
		Cx cx = { .app = &s.app, .entity = s.host.index, .elements = tmem };
		id = s.toaster.show(&cx, { .title = "Deleted", .action = "Undo", .on_action = cx.handler(undo, &Undo.undo) });
	}; // the toaster keeps its own copy of the message
	s.step();
	s.toaster.send(&s.app, (headless::ToastMsg) { id, ACTION });
	s.step();
	test::eq(undo.get(&s.app)!!.undone, 1);
	test::@check(s.get().find(id)!!.dismissed);
}

fn void an_app_changes_the_padding_of_the_toast_cards_in_their_look() {
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../test/fonts/NotoSansJP.ttf")!!;
	app.set_time((Duration)0);
	entity::Handle{headless::Toaster} toaster = entity::create(&app, headless::toaster());
	entity::Handle{TightCards} host = entity::create(&app, (TightCards) { toaster });
	app.set_root(host);
	Cx cx = { .app = &app, .entity = host.index };
	toaster.show(&cx, { .title = "Saved" });
	app.frame();
	@pool() {
		qbui::layout(app.root_tree(), 400, 300, tmem, &app.fonts);
	};

	Element* title = find_toast_text(app.root_tree(), "Saved");
	Element* card = title.parent.parent;
	test::eq(card.style.p, 4f);
	test::eq(title.rect.x - card.rect.x, 5f); // the padding inside the card's border
}
