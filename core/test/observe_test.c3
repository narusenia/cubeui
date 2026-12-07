module qbui::observe_test @test;
import qbui, qbui::entity;

// A model without render, shared by views.
struct Score {
	int points;
}

alias ScoreHandle = entity::Handle{Score};

struct Board {
	ScoreHandle score;
	bool reads; // whether render reads the score
	int shown;
	int renders;
}

fn void Board.render(&self, Cx* cx) {
	self.renders++;
	if (self.reads) self.shown = self.score.get(cx)!!.points;
	cx.@div({ }) {
	};
}

alias BoardHandle = entity::Handle{Board};

struct Page {
	BoardHandle reader, bystander;
}

fn void Page.render(&self, Cx* cx) {
	cx.@div({ }) {
		cx.view(self.reader);
		cx.view(self.bystander);
	};
}

macro void @open(App* app, ScoreHandle* score, BoardHandle* reader, BoardHandle* bystander) {
	app.init(mem);
	*score = entity::create(app, (Score) { 1 });
	*reader = entity::create(app, (Board) { .score = *score, .reads = true });
	*bystander = entity::create(app, (Board) { .score = *score });
	entity::create{Page}(app, { *reader, *bystander });
	app.frame();
}

fn void a_view_renders_again_when_an_entity_it_read_is_notified() {
	App app;
	defer app.free();
	ScoreHandle score;
	BoardHandle reader, bystander;
	@open(&app, &score, &reader, &bystander);

	score.get(&app)!!.points = 5;
	score.notify(&app)!!;
	test::@check(app.needs_frame());
	app.frame();
	test::eq(reader.get(&app)!!.shown, 5);
	test::eq(reader.get(&app)!!.renders, 2);
	test::eq(bystander.get(&app)!!.renders, 1);
	test::@check(!app.needs_frame());
}

fn void a_view_that_stopped_reading_is_left_alone() {
	App app;
	defer app.free();
	ScoreHandle score;
	BoardHandle reader, bystander;
	@open(&app, &score, &reader, &bystander);

	reader.get(&app)!!.reads = false;
	reader.notify(&app)!!;
	app.frame();
	score.notify(&app)!!;
	app.frame();
	test::eq(reader.get(&app)!!.renders, 2);
}

fn void reads_outside_render_are_not_recorded() {
	App app;
	defer app.free();
	ScoreHandle score;
	BoardHandle reader, bystander;
	@open(&app, &score, &reader, &bystander);

	Cx cx = { .app = &app, .entity = bystander.index, .elements = &app.message_arena }; // as update gets it
	(void)score.get(&cx)!!;
	score.notify(&app)!!;
	app.frame();
	test::eq(bystander.get(&app)!!.renders, 1);
}
