module qbui_macos @test;
import qbui, qbui_macos::reference, shader::shaders, std::collections::list, std::time, std::math, std::os::darwin::objc;

struct Boxes {
	int unused;
}

fn void Boxes.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 8, .gap = 8, .align = START }) {
		cx.@div({ .w = 24, .h = 24, .bg = qbui::rgb(0x89b4fa), .rounded = 6 }) {
		};
		cx.@div(
			{
				.w = 24,
				.h = 24,
				.bg = qbui::rgb(0x313244),
				.rounded = 4,
				.border = 2,
				.border_color = qbui::rgb(0xf38ba8)
			}
		) {
		};
		cx.@div(
			{
				.w = 24,
				.h = 24,
				.bg = qbui::rgb(0xa6e3a1),
				.rounded = 12,
				.shadow = { .y = 3, .blur = 4, .color = { 0, 0, 0, 160 } }
			}
		) {
		};
	};
}

fn void rounded_bordered_and_shadowed_boxes_match_reference() {
	Headless target;
	open_headless(&target, 104, 44, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Boxes}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 104, 44);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		reference::check("boxes", pixels, target.width, target.height);
	};
}

// A linear gradient across a rounded box, a radial one, and a bordered linear one.
struct Gradients {
	int unused;
}

fn void Gradients.render(&self, Cx* cx) {
	GradientStop[2] blue_pink = { { qbui::rgb(0x89b4fa), 0 }, { qbui::rgb(0xf38ba8), 1 } };
	GradientStop[2] glow = { { qbui::rgb(0xf9e2af), 0 }, { { 0xf9, 0xe2, 0xaf, 0 }, 1 } };
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 8, .gap = 8, .align = START }) {
		cx.@div({ .w = 24, .h = 24, .bg_gradient = qbui::linear_gradient(90, blue_pink[..]), .rounded = 6 }) {
		};
		cx.@div({ .w = 24, .h = 24, .bg_gradient = qbui::radial_gradient(glow[..]), .rounded = 12 }) {
		};
		cx.@div(
			{
				.w = 24,
				.h = 24,
				.bg_gradient = qbui::linear_gradient(180, blue_pink[..]),
				.rounded = 4,
				.border = 2,
				.border_color = qbui::rgb(0xa6e3a1)
			}
		) {
		};
	};
}

fn void linear_and_radial_gradients_match_reference() {
	Headless target;
	open_headless(&target, 104, 44, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Gradients}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 104, 44);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		reference::check("gradients", pixels, target.width, target.height);
	};
}

// The same words with ligatures, then from a second id of the font with them off; a tab moves "fit" to a stop.
struct Ligatures {
	FontId plain;
}

fn void Ligatures.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0xffffff), .p = 6, .flex = COLUMN, .gap = 2 }) {
		cx.text("office\tfit", { .font_size = 16 });
		cx.text("office\tfit", { .font_size = 16, .font = self.plain });
	};
}

fn void ligatures_on_and_off_match_reference() {
	Headless target;
	open_headless(&target, 120, 56, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../../test/fonts/NotoSansJP.ttf")!!;
	app.fonts.color = qbui::DEFAULT_TEXT_COLOR;
	FontId plain = app.add_font("../../../test/fonts/NotoSansJP.ttf")!!;
	app.set_font_features(plain, { qbui::font_feature("liga", 0) });

	qbui::create{Ligatures}(&app, { plain });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 120, 56, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas)!!;
		reference::check("ligatures", pixels, target.width, target.height);
	};
}

// Emoji from the system's color font among outline text.
struct Emoji {
	int unused;
}

fn void Emoji.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0xffffff), .p = 6 }) {
		cx.text("hi 😀👍🎉 ok", { .font_size = 16 });
	};
}

fn void emoji_match_reference() {
	Headless target;
	open_headless(&target, 120, 36, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../../test/fonts/NotoSansJP.ttf")!!;
	app.fonts.color = qbui::DEFAULT_TEXT_COLOR;

	qbui::create{Emoji}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 120, 36, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas, &app.images)!!;
		reference::check("emoji", pixels, target.width, target.height);
	};
}

// A box sliding right while its color moves, beside a half faded one.
struct Sliding {
	anim::Tween{float} slide;
	anim::Tween{Color} tint;
}

fn void Sliding.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 8, .gap = 8, .align = START }) {
		Style box = { .w = 24, .h = 24, .rounded = 6, .bg = cx.animate(&self.tint) };
		box.mx = cx.animate(&self.slide);
		cx.@div(box) {
		};
		cx.@div({ .w = 24, .h = 24, .rounded = 6, .bg = qbui::rgb(0xa6e3a1), .fade = 0.5 }) {
		};
	};
}

fn void an_animation_halfway_matches_reference() {
	Headless target;
	open_headless(&target, 136, 44, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.set_time((Duration)0);
	app.frame();

	Sliding sliding;
	sliding.tint.set(qbui::rgb(0x89b4fa));
	sliding.slide.to(&app, 40f, 200 * time::MS, ease::LINEAR);
	sliding.tint.to(&app, qbui::rgb(0xf38ba8), 200 * time::MS, ease::LINEAR);
	qbui::create{Sliding}(&app, sliding);
	app.set_time(100 * time::MS);
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 136, 44);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		reference::check("anim_halfway", pixels, target.width, target.height);
	};
}

struct Paragraphs {
	int unused;
}

fn void Paragraphs.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = qbui::rgb(0xffffff), .p = 6, .gap = 4 }) {
		cx.text("Text wraps at spaces.", { .font_size = 14 });
		cx.text("日本語は文字の間で折り返す。", { .font_size = 14, .color = qbui::rgb(0x1e66f5) });
	};
}

// The same paragraphs at two widths: the wrap points move.
fn void text_matches_reference_at_two_widths() {
	foreach (width : (uint[]) { 220, 110 }) {
		Headless target;
		open_headless(&target, width, 90, 2)!!;
		defer target.close();
		App app;
		app.init(mem);
		defer app.free();
		app.load_font("../../../test/fonts/NotoSansJP.ttf")!!;
		app.fonts.size = 16; // the reference images show 16 px text
		app.fonts.color = qbui::DEFAULT_TEXT_COLOR;

		qbui::create{Paragraphs}(&app, { });
		app.frame();
		Element* root = app.root_tree();

		@pool() {
			qbui::layout(root, width, 90, &app.fonts);
			List{Quad} quads;
			quads.tinit();
			qbui::draw_list(root, &quads, null, &app.fonts, 2);
			char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas)!!;
			reference::check(string::tformat("text_%d", width), pixels, target.width, target.height);
		};
	}
}

struct Highlighted {
	int unused;
}

fn void Highlighted.render(&self, Cx* cx) {
	TextRun[] runs = {
		{ .start = 0, .end = 2, .color = qbui::rgb(0x8839ef) },
		{ .start = 3, .end = 7, .color = qbui::rgb(0x1e66f5), .underline = true },
		{ .start = 10, .end = 17, .color = qbui::rgb(0x40a02b), .background = qbui::rgb(0xeff1f5) },
		{ .start = 18, .end = 25, .background = qbui::rgb(0xfe640b) },
	};
	cx.@div({ .bg = qbui::rgb(0xffffff), .p = 6 }) {
		cx.styled_text("fn main() \"hello\" // comment", runs, { .font_size = 14 });
	};
}

// Runs paint colors, an underline and backgrounds over one shaped line, which wraps where it would without runs.
fn void styled_text_runs_match_reference() {
	Headless target;
	open_headless(&target, 160, 60, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../../test/fonts/NotoSansJP.ttf")!!;
	app.fonts.color = qbui::DEFAULT_TEXT_COLOR;

	qbui::create{Highlighted}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 160, 60, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas)!!;
		reference::check("styled_text", pixels, target.width, target.height);
	};
}

fn void the_layout_overlay_matches_reference() {
	Headless target;
	open_headless(&target, 320, 80, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.load_font("../../../test/fonts/NotoSansJP.ttf")!!;
	app.stats = { .frames = 12, .renders = 3, .quads = 40 };

	qbui::create{Boxes}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 320, 80, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		qbui::draw_outlines(root, &quads);
		app.draw_stats(&quads, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas)!!;
		reference::check("overlay", pixels, target.width, target.height);
	};
}

struct Pictures {
	Image image;
}

fn void Pictures.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 4, .gap = 4, .align = START }) {
		cx.image(self.image, { .w = 32 });
		cx.image(self.image, { .w = 32, .rounded = 6 });
	};
}

fn void images_match_reference() {
	Headless target;
	open_headless(&target, 76, 24, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Pictures}(&app, { app.load_image("../../core/test/assets/pixels.png")!! });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 76, 24);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, null, &app.images)!!;
		reference::check("images", pixels, target.width, target.height);
	};
}

fn void quads_are_cut_to_their_clip_rect() {
	Headless target;
	defer target.close();
	open_headless(&target, 40, 40, 1)!!;

	@pool() {
		Quad[] quads = { { .bounds = { 0, 0, 40, 40 }, .background = { 1, 0, 0, 1 }, .clip = { 10, 10, 20, 20 } } };
		char[] pixels = target.render(qbui::rgb(0x000000), quads, tmem)!!;

		test::eq(pixels[(5 * 40 + 5) * 4], 0); // outside the clip rect: the clear color
		test::eq(pixels[(20 * 40 + 20) * 4], 255); // inside: red
		test::eq(pixels[(20 * 40 + 35) * 4], 0);
	};
}

fn void quads_are_cut_to_the_rounded_corners_of_their_clip() {
	Headless target;
	defer target.close();
	open_headless(&target, 40, 40, 1)!!;

	@pool() {
		Quad[] quads = {
			{
				.bounds = { 0, 0, 40, 40 },
				.background = { 1, 0, 0, 1 },
				.clip = { 0, 0, 40, 40 },
				.clip_radius = { 16, 0, 0, 0 }
			}
		};
		char[] pixels = target.render(qbui::rgb(0x000000), quads, tmem)!!;

		test::eq(pixels[(1 * 40 + 1) * 4], 0); // outside the rounded top-left corner
		test::eq(pixels[(1 * 40 + 38) * 4], 255); // the top-right corner is square
		test::eq(pixels[(20 * 40 + 20) * 4], 255);
	};
}

// Paths through triangles: a star filled by each rule, a circle, and stroked curves and corners.
struct Shapes {
	int unused;
}

fn void Shapes.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0xffffff), .p = 4 }) {
		cx.canvas({ .w = 152, .h = 52 }, &Shapes.draw);
	};
}

macro void star(Canvas* c, float cx, float cy, float r) {
	for (int i = 0; i < 5; i++) {
		float a = -(float)math::PI / 2 + (float)(i * 4) * (float)math::PI / 5; // every second point of five
		float x = cx + r * math::cos(a);
		float y = cy + r * math::sin(a);
		if (i == 0) {
			c.move_to(x, y);
		} else {
			c.line_to(x, y);
		}
	}
	c.close();
}

fn void Shapes.draw(&self, Canvas* c) {
	star(c, 24, 26, 22);
	c.fill(qbui::rgb(0x1e66f5));
	c.begin_path();
	star(c, 72, 26, 22);
	c.fill(qbui::rgb(0x1e66f5), EVEN_ODD);
	c.begin_path();
	c.arc(112, 14, 10, 0, 2 * (float)math::PI);
	c.close();
	c.fill({ 0xe4, 0x40, 0x40, 160 });
	c.begin_path();
	c.move_to(100, 46);
	c.curve_to(110, 20, 130, 60, 146, 30);
	c.stroke(qbui::rgb(0x09090b), 2);
	c.begin_path();
	c.move_to(126, 4);
	c.line_to(146, 4);
	c.line_to(136, 20);
	c.stroke(qbui::rgb(0x40a040), 3);
}

fn void filled_and_stroked_paths_through_triangles_match_reference() {
	Headless target;
	open_headless(&target, 160, 60, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Shapes}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 160, 60);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, null, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		reference::check("paths_triangles", pixels, target.width, target.height);
	};
}

// Paths through the atlas: one SVG, filled by even-odd and stroked, at three sizes and colors, and enum icons.
const String RING = `<svg viewBox="0 0 20 10"><path fill-rule="evenodd" d="M5 0a5 5 0 1 1 0 10A5 5 0 1 1 5 0zm0 2a3 3 0 1 0 0 6 3 3 0 1 0 0-6z"/><path fill="none" stroke="currentColor" stroke-width="2" d="M12 5h6"/></svg>`;

enum Marks : (String svg) {
	DIAMOND { `<svg viewBox="0 0 10 10"><path d="M5 0 10 5 5 10 0 5Z"/></svg>` },
}

struct Icons {
	Icon ring;
}

fn void Icons.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0xffffff), .p = 4, .gap = 6, .align = CENTER }) {
		cx.icon(self.ring, { .h = 8, .color = qbui::rgb(0x09090b) });
		cx.icon(self.ring, { .h = 12, .color = qbui::rgb(0x1e66f5) });
		cx.icon(self.ring, { .h = 20, .color = qbui::rgb(0xe44040) });
		cx.icon(IconName.CHECK, { .w = 16, .color = qbui::rgb(0x40a040) });
		cx.icon(IconName.CHEVRON_RIGHT, { .w = 16, .color = qbui::rgb(0x09090b) });
		cx.icon(Marks.DIAMOND, { .w = 16, .color = qbui::rgb(0x1e66f5) });
	};
}

fn void icons_through_the_atlas_match_reference() {
	Headless target;
	open_headless(&target, 200, 28, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Icons}(&app, { .ring = app.icon(RING)!! });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 200, 28, &app.fonts);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads, null, &app.fonts, 2);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, &app.fonts.atlas)!!;
		reference::check("icons", pixels, target.width, target.height);
	};
}

// A box filled by the shader example's gradient, at a fixed time; the same image on every backend.
struct Gradient {
	Shader gradient;
}

fn void Gradient.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 8, .align = START }) {
		cx.shader(
			self.gradient,
			{ .w = 104, .h = 40, .rounded = 8 },
			a: { 0.23, 0.51, 0.96, 1 },
			b: { 0.93, 0.29, 0.60, 1 }
		);
	};
}

fn void a_custom_shader_matches_reference() {
	Headless target;
	open_headless(&target, 120, 56, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();
	app.set_time(1500 * time::MS);

	qbui::create{Gradient}(&app, { app.shader(shaders::GRADIENT) });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 120, 56);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, shaders: app.shaders.array_view())!!;
		reference::check("custom_shader", pixels, target.width, target.height);
	};
}

// A panel of stripes under the frost effect, beside the same stripes without it; `wide` grows the panel.
struct Frosted {
	Shader frost;
	bool wide;
}

fn void Frosted.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x1e1e2e), .p = 8, .gap = 8, .align = START }) {
		cx.@shader(
			self.frost,
			{ .w = self.wide ? 64 : 48, .h = 40, .rounded = 8, .gap = 4, .p = 4 },
			a: { 1, 1, 1, 0.25 }
		) {
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0xf38ba8) });
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0x89b4fa) });
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0xa6e3a1) });
		};
		cx.@div({ .w = 48, .h = 40, .rounded = 8, .gap = 4, .p = 4 }) {
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0xf38ba8) });
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0x89b4fa) });
			cx.box({ .w = 8, .grow = 1, .bg = qbui::rgb(0xa6e3a1) });
		};
	};
}

fn void an_effect_over_children_matches_reference_and_keeps_its_texture() {
	Headless target;
	open_headless(&target, 128, 56, 2)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	Handle{Frosted} h = qbui::create(&app, (Frosted) { app.shader(shaders::FROST), false });
	for (int frame = 0; frame < 3; frame++) {
		if (frame == 2) {
			h.get(&app).wide = true;
			app.entities.slots[h.index].dirty = true;
		}
		app.frame();
		Element* root = app.root_tree();
		@pool() {
			qbui::layout(root, 128, 56);
			List{Quad} quads;
			quads.tinit();
			qbui::draw_list(root, &quads);
			char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, shaders: app.shaders.array_view())!!;
			if (frame == 0) reference::check("effect", pixels, target.width, target.height);
		};
		test::@check(
			target.renderer.layers_made == (ulong)(frame == 2 ? 2 : 1),
			"frame %d made %d textures",
			frame,
			target.renderer.layers_made
		);
	}
}

// More effects than the renderer has textures for, each over a red box.
struct ManyEffects {
	Shader frost;
}

fn void ManyEffects.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x000000), .gap = 4, .align = START }) {
		for (int i = 0; i < 6; i++) {
			cx.@shader(self.frost, { .w = 16, .h = 16 }, a: { 1, 1, 1, 0 }) {
				cx.box({ .grow = 1, .bg = qbui::rgb(0xff0000) });
			};
		}
	};
}

fn void the_content_of_effects_past_the_last_texture_shows_without_them() {
	Headless target;
	open_headless(&target, 120, 16, 1)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	Handle{ManyEffects} h = qbui::create(&app, (ManyEffects) { app.shader(shaders::FROST) });
	app.set_root(h);
	app.frame();
	Element* root = app.root_tree();
	@pool() {
		qbui::layout(root, 120, 16);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem, shaders: app.shaders.array_view())!!;
		for (int i = 0; i < 6; i++) {
			usz at = ((usz)8 * target.width + (usz)(i * 20 + 8)) * 4;
			test::@check(pixels[at] > 128, "effect %d shows its red box: %d", i, pixels[at]);
		}
	};
}

fn void menu_chords_on_keys_that_type_nothing_get_appkit_characters() {
	test::@check(qbui_macos::key_equivalent((Key)'s') == 's');
	test::@check(qbui_macos::key_equivalent(Key.ENTER) == 0x0D);
	test::@check(qbui_macos::key_equivalent(Key.UP) == 0xF700);
	test::@check(qbui_macos::key_equivalent(Key.F1) == 0xF704);
	test::@check(qbui_macos::key_equivalent(Key.F12) == 0xF70F);
}

// A box with a thick bottom border and a thin left one, and nothing on the other sides.
struct Sides {
	int unused;
}

fn void Sides.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x000000), .p = 10, .align = START }) {
		cx.box(
			{
				.w = 40,
				.h = 40,
				.bg = qbui::rgb(0x0000ff),
				.border_bottom = 8,
				.border_left = 2,
				.border_color = qbui::rgb(0xff0000)
			}
		);
	};
}

macro char[4] pixel_at(char[] pixels, uint width, uint x, uint y) {
	sz at = ((sz)y * width + x) * 4;
	return { pixels[at], pixels[at + 1], pixels[at + 2], pixels[at + 3] };
}

fn void each_side_of_a_box_draws_its_own_border_width() {
	Headless target;
	open_headless(&target, 60, 60, 1)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Sides}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 60, 60);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		// the box spans 10..50 on both axes
		test::eq(pixel_at(pixels, 60, 30, 13)[2], 255); // the top: no border, blue
		test::eq(pixel_at(pixels, 60, 47, 30)[2], 255); // the right: no border
		test::eq(pixel_at(pixels, 60, 30, 45)[0], 255); // the bottom 8 pixels: red
		test::eq(pixel_at(pixels, 60, 30, 41)[2], 255); // just above them: blue
		test::eq(pixel_at(pixels, 60, 10, 30)[0], 255); // the left 2 pixels: red
		test::eq(pixel_at(pixels, 60, 13, 30)[2], 255); // just right of them: blue
	};
}

// A box whose gradient has eight hard stops, red and blue in turn, from left to right.
struct Bands {
	int unused;
}

fn void Bands.render(&self, Cx* cx) {
	GradientStop[8] stops;
	for (int i = 0; i < 8; i++) stops[i] = { i % 2 ? qbui::rgb(0x0000ff) : qbui::rgb(0xff0000), (float)i / 7 };
	cx.@div({ .bg = qbui::rgb(0x000000), .align = START }) {
		cx.box({ .w = 140, .h = 20, .bg_gradient = qbui::linear_gradient(90, stops[..]) });
	};
}

fn void a_gradient_reaches_its_eighth_stop() {
	Headless target;
	open_headless(&target, 140, 20, 1)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Bands}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 140, 20);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		// stop 6 (red) sits at 6/7 of the width, stop 7 (blue) at the right edge
		test::@check(pixel_at(pixels, 140, 120, 10)[0] > 200, "red at the seventh stop");
		test::@check(pixel_at(pixels, 140, 139, 10)[2] > 200, "blue at the eighth");
	};
}

// A dashed border and an outline a gap outside the box.
struct Dashes {
	int unused;
}

fn void Dashes.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x000000), .p = 10, .align = START }) {
		Style box = {
			.w = 40,
			.h = 40,
			.bg = qbui::rgb(0x0000ff),
			.border = 2,
			.border_color = qbui::rgb(0xff0000),
			.dash = 4,
			.outline = 2,
			.outline_offset = 2,
			.outline_color = qbui::rgb(0x00ff00),
		};
		cx.box(box);
	};
}

fn void a_dashed_border_leaves_gaps_and_an_outline_sits_outside_the_box() {
	Headless target;
	open_headless(&target, 60, 60, 1)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Dashes}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 60, 60);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		// the box spans 10..50; along the top border, a dash for 4 pixels, then a gap of 4
		test::@check(pixel_at(pixels, 60, 21, 10)[0] > 200, "a dash on the top edge");
		test::@check(pixel_at(pixels, 60, 25, 10)[2] > 200, "a gap shows the background");
		// the outline: 2 pixels at 6..8, beyond a gap of 2 at 8..10
		test::@check(pixel_at(pixels, 60, 30, 7)[1] > 200, "the outline");
		test::@check(pixel_at(pixels, 60, 30, 9)[1] < 60, "the gap before it");
	};
}

// A bar turned a quarter around its center.
struct Turned {
	int unused;
}

fn void Turned.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x000000), .flex = COLUMN, .align = CENTER, .justify = CENTER, .w = 60, .h = 60 }) {
		cx.box({ .w = 40, .h = 10, .bg = qbui::rgb(0xff0000), .rotate = 90 });
	};
}

fn void a_turned_element_draws_where_it_turned_to() {
	Headless target;
	open_headless(&target, 60, 60, 1)!!;
	defer target.close();
	App app;
	app.init(mem);
	defer app.free();

	qbui::create{Turned}(&app, { });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 60, 60);
		List{Quad} quads;
		quads.tinit();
		qbui::draw_list(root, &quads);
		char[] pixels = target.render(root.style.bg, quads.array_view(), tmem)!!;
		test::@check(pixel_at(pixels, 60, 30, 14)[0] > 200, "the bar stands up through the center");
		test::@check(pixel_at(pixels, 60, 14, 30)[0] < 60, "and no longer lies across it");
	};
}

// An externally rendered Metal texture composited inside a padded box.
struct ExternalView {
	ExternalTexture tex;
}

fn void ExternalView.render(&self, Cx* cx) {
	cx.@div({ .bg = qbui::rgb(0x000000), .p = 10, .w = 60, .h = 60 }) {
		cx.external_texture(self.tex, { .w = 40, .h = 40 });
	};
}

fn void external_gpu_device_and_texture_composite_into_a_quad() {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);

	ObjId device = mtl_create_system_default_device();
	test::@check((bool)device);
	defer device.release();
	ObjId queue = device.send(ObjId, "newCommandQueue");
	test::@check((bool)queue);
	defer queue.release();

	// Create a 4x4 RGBA8 external texture filled with solid cyan (0, 255, 255, 255).
	ObjId desc = objc::@class("MTLTextureDescriptor")
		.send(
			ObjId,
			"texture2DDescriptorWithPixelFormat:width:height:mipmapped:",
			MTLPixelFormat.RGBA8_UNORM,
			(ulong)4,
			(ulong)4,
			false
		);
	ObjId tex = device.send(ObjId, "newTextureWithDescriptor:", desc);
	test::@check((bool)tex);
	defer tex.release();

	char[4 * 4 * 4] cyan;
	for (sz i = 0; i < cyan.len; i += 4) {
		cyan[i] = 0;
		cyan[i + 1] = 255;
		cyan[i + 2] = 255;
		cyan[i + 3] = 255;
	}
	tex.send_void(
		"replaceRegion:mipmapLevel:withBytes:bytesPerRow:",
		(MtlRegion) { .w = 4, .h = 4, .d = 1 },
		(ulong)0,
		(void*)&cyan[0],
		(ulong)16
	);

	Headless target;
	open_headless(&target, 60, 60, 1, external_device: (void*)device, external_queue: (void*)queue)!!;
	defer target.close();
	test::@check(target.renderer.device == device);
	test::@check(target.renderer.queue == queue);

	App app;
	app.init(mem);
	defer app.free();

	qbui::create{ExternalView}(&app, { .tex = { .handle = (void*)tex, .width = 4, .height = 4 } });
	app.frame();
	Element* root = app.root_tree();

	@pool() {
		qbui::layout(root, 60, 60);
		List{Quad} quads;
		quads.tinit();
		List{ExternalTexture} externals;
		externals.tinit();
		qbui::draw_list(root, &quads, external_textures: &externals);
		test::eq(externals.len(), (sz)1);

		char[] pixels = target.render(
			root.style.bg,
			quads.array_view(),
			tmem,
			external_textures: externals.array_view()
		)!!;
		char[4] center = pixel_at(pixels, 60, 30, 30);
		char[4] corner = pixel_at(pixels, 60, 2, 2);
		test::@check(center[0] < 10 && center[1] > 245 && center[2] > 245, "external texture fills the center");
		test::@check(corner[0] < 10 && corner[1] < 10 && corner[2] < 10, "background stays outside padding");
	};
}

module qbui_macos::reference;
import std::io, std::os::env;

// Images live in test/reference as binary PPM; QBUI_UPDATE_REFERENCE=1 rewrites them instead of comparing.
const String REFERENCE_DIR = "test/reference/";
const int TOLERANCE = 2; // per channel, for differences between GPUs

fn void check(String name, char[] rgba, uint width, uint height) {
	String path = REFERENCE_DIR.tconcat(name).tconcat(".ppm");
	char[] actual = ppm(rgba, width, height);
	if (env::tget_var("QBUI_UPDATE_REFERENCE") ?? "" == "1" || !file::exists(path)) {
		file::save(path, actual)!!;
		io::printfn("wrote %s", path);
		return;
	}

	char[] expected = file::load_temp(path)!!;
	test::eq(expected.len, actual.len);
	int worst = 0;
	foreach (i, channel : expected) {
		int diff = (int)channel - (int)actual[i];
		if (diff < 0) diff = -diff;
		if (diff > worst) worst = diff;
	}

	if (worst > TOLERANCE) file::save(path.tconcat(".actual.ppm"), actual)!!;
	test::@check(worst <= TOLERANCE, "%s differs by %d (see %s.actual.ppm)", path, worst, path);
}

// Binary PPM (RGB); alpha is dropped because the targets are cleared opaque.
fn char[] ppm(char[] rgba, uint width, uint height) {
	DString out;
	out.tinit();
	out.appendf("P6\n%d %d\n255\n", width, height);

	for (usz i = 0; i < rgba.len; i += 4) {
		out.append_char(rgba[i]);
		out.append_char(rgba[i + 1]);
		out.append_char(rgba[i + 2]);
	}
	return out.str_view();
}
