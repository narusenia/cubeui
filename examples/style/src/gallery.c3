// Every style property, one section each; the page scrolls.
module gallery;
import qbui;

// colors outside the theme, for contrast with its tokens
const Color GREEN = { 0xa6, 0xe3, 0xa1, 255 };
const Color PINK = { 0xf3, 0x8b, 0xa8, 255 };
// the size of most tiles; a style splats it and adds its own fields: { ...TILE, .bg = GREEN }
const Style TILE = { .w = 64, .h = 64, .rounded = 8 };
struct Gallery {
	Scroll page;
}

fn void Gallery.toggle_theme(&self, Cx* cx) {
	cx.app.set_theme(cx.theme().dark ? qbui::LIGHT : qbui::DARK);
}

fn Style box(Cx* cx) => { .w = 32, .h = 32, .rounded = cx.theme().radius.md, .bg = cx.theme().primary };

fn void Gallery.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN }) {
		cx.@div({ .gap = 16, .p = 24, .align = CENTER, .drag = true }) {
			cx.@div({ .flex = COLUMN, .gap = 4, .grow = 1 }) {
				cx.text("style", { .font_size = 28, .color = t.text });
				cx.text(
					"Every style property. Cmd+Option+I shows the layout overlay.",
					{ .font_size = 14, .color = t.muted }
				);
			};
			cx.@div(
				{ .px = t.space * 2, .py = t.space, .rounded = t.radius.md, .bg = t.primary, .cursor = POINTER },
				cx.on_click(&Gallery.toggle_theme)
			) {
				cx.text(t.dark ? "light theme" : "dark theme", { .color = t.on_primary });
			};
		};
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = 24, .px = 24, .py = 8, .scroll = &self.page }) {
			flex_section(cx);
			size_section(cx);
			paint_section(cx);
			clip_section(cx);
			motion_section(cx);
			text_section(cx);
		};
	};
}

macro void @section(Cx* cx, String title; @body()) {
	cx.@div({ .flex = COLUMN, .gap = 8 }) {
		cx.text(title, { .font_size = 16, .color = cx.theme().text });
		@body();
	};
}

fn void flex_section(Cx* cx) {
	@section(cx, "flex, gap") {
		cx.@div({ .gap = 16, .align = START }) {
			cx.@div({ .flex = ROW, .gap = 4, .p = 8, .bg = cx.theme().surface }) {
				for (int i = 0; i < 3; i++) cx.box(box(cx));
			};
			cx.@div({ .flex = COLUMN, .gap = 4, .p = 8, .bg = cx.theme().surface }) {
				for (int i = 0; i < 3; i++) cx.box(box(cx));
			};
		};
	};
	@section(cx, "align: STRETCH, START, CENTER, END") {
		cx.@div({ .gap = 8 }) {
			foreach (align : Align::values) {
				cx.@div({ .w = 96, .h = 64, .p = 8, .align = align, .bg = cx.theme().surface }) {
					cx.box({ .w = 32, .bg = GREEN, .h = align == STRETCH ? 0 : 24 });
				};
			}
		};
	};
	@section(cx, "justify: START, CENTER, END, SPACE_BETWEEN") {
		cx.@div({ .flex = COLUMN, .gap = 8 }) {
			foreach (justify : Justify::values) {
				cx.@div({ .gap = 4, .p = 4, .justify = justify, .bg = cx.theme().surface }) {
					for (int i = 0; i < 3; i++) cx.box({ .w = 24, .h = 16, .bg = GREEN });
				};
			}
		};
	};
}

fn void size_section(Cx* cx) {
	@section(cx, "p, px, py") {
		cx.@div({ .gap = 8, .align = START }) {
			cx.@div({ .p = 16, .bg = cx.theme().surface }) {
				cx.box(box(cx));
			};
			cx.@div({ .px = 32, .py = 4, .bg = cx.theme().surface }) {
				cx.box(box(cx));
			};
			cx.@div({ .p = 16, .py = 0, .bg = cx.theme().surface }) {
				cx.box(box(cx));
			};
		};
	};
	@section(cx, "w, h, grow") {
		cx.@div({ .gap = 8 }) {
			cx.box({ .w = 80, .h = 32, .bg = PINK });
			cx.box({ .grow = 1, .h = 32, .bg = cx.theme().primary });
			cx.box({ .grow = 2, .h = 32, .bg = GREEN });
		};
	};
	@section(cx, "m, mx, my, min_w, max_w") {
		cx.@div({ .bg = cx.theme().surface, .align = START }) {
			cx.box({ .m = 8, .w = 32, .h = 32, .bg = PINK });
			cx.box({ .mx = 24, .my = 4, .w = 32, .h = 32, .bg = PINK });
			cx.box({ .grow = 1, .max_w = 120, .h = 32, .bg = cx.theme().primary });
			cx.box({ .min_w = 64, .h = 32, .bg = GREEN });
		};
	};
	@section(cx, "shrink: text in a row wraps instead of overflowing") {
		cx.@div({ .gap = 8, .align = START }) {
			cx.box({ .w = 48, .h = 48, .rounded = cx.theme().radius.md, .bg = cx.theme().primary });
			cx.text(
				"A long line of text next to a fixed box. When the window is narrower than the text, the row shrinks it and the text wraps.",
				{ .color = cx.theme().text }
			);
		};
	};
}

fn void paint_section(Cx* cx) {
	@section(cx, "overlay: a badge and a label over one box, taking no room") {
		cx.@div({ .p = 8 }) {
			cx.@div({ .w = 120, .h = 64, .rounded = 8, .bg = cx.theme().primary, .align = START }) {
				// children draw after their parent, so these lie on top of the box; the overlay takes no width
				cx.box({ .w = 20, .h = 20, .rounded = 10, .bg = PINK, .overlay = true, .mx = 92 });
				cx.text("box", { .color = cx.theme().on_primary, .m = 8 });
			};
		};
	};
	@section(cx, "bg, rounded, border, shadow, hover, pressed") {
		cx.@div({ .gap = 24, .p = 8 }) {
			cx.box({ ...TILE, .rounded = 0, .bg = cx.theme().primary });
			cx.box({ ...TILE, .bg = cx.theme().primary, .rounded = 16 });
			cx.box({ ...TILE, .border = 3, .border_color = PINK });
			cx.box({ ...TILE, .bg = GREEN, .shadow = { .y = 6, .blur = 12, .color = { 0, 0, 0, 160 } } });
			cx.box(
				{
					...TILE,
					.border = 2,
					.bg = cx.theme().surface,
					.border_color = cx.theme().muted,
					.hover = { .bg = cx.theme().primary, .border_color = cx.theme().text },
					.pressed = { .bg = PINK }
				}
			);
		};
	};
	@section(cx, "bg_gradient: linear at 90 and 135 degrees, radial, under a border") {
		GradientStop[2] pair = { { cx.theme().primary, 0 }, { PINK, 1 } };
		GradientStop[3] glow = { { GREEN, 0 }, { cx.theme().primary, 0.6 }, { { 0, 0, 0, 0 }, 1 } };
		cx.@div({ .gap = 24, .p = 8 }) {
			cx.box({ ...TILE, .bg_gradient = qbui::linear_gradient(90, pair[..]) });
			cx.box({ ...TILE, .bg_gradient = qbui::linear_gradient(135, pair[..]) });
			cx.box({ ...TILE, .rounded = 32, .bg_gradient = qbui::radial_gradient(glow[..]) });
			cx.box(
				{ ...TILE, .border = 3, .border_color = GREEN, .bg_gradient = qbui::linear_gradient(180, pair[..]) }
			);
		};
	};
}

fn void clip_section(Cx* cx) {
	@section(cx, "x, y, clip: a tile moved past its parent's corner, then cut there") {
		cx.@div({ .gap = 32, .p = 8 }) {
			foreach (clip : (bool[]) { false, true }) {
				cx.@div({ ...TILE, .bg = cx.theme().surface, .clip = clip }) {
					cx.box({ ...TILE, .bg = GREEN, .x = 24, .y = 24 });
				};
			}
		};
	};
}

fn void motion_section(Cx* cx) {
	@section(cx, "fade, transition: the hover color moves in over 250 ms") {
		cx.@div({ .gap = 24, .p = 8 }) {
			foreach (fade : (float[]) { 0, 0.25, 0.5, 0.75 }) {
				cx.box({ ...TILE, .bg = cx.theme().primary, .fade = fade });
			}
			cx.box(
				{
					...TILE,
					.border = 2,
					.bg = cx.theme().surface,
					.border_color = cx.theme().muted,
					.hover = { .bg = cx.theme().primary, .border_color = cx.theme().text },
					.transition = transition::SMOOTH
				}
			);
		};
	};
}

fn void text_section(Cx* cx) {
	@section(cx, "color, font_size") {
		cx.@div({ .gap = 16, .align = END }) {
			cx.text("small", { .font_size = 12, .color = cx.theme().muted });
			cx.text("default", { .color = cx.theme().text });
			cx.text("large", { .font_size = 24, .color = PINK });
			cx.text("larger", { .font_size = 36, .color = GREEN });
		};
	};
	@section(cx, "nowrap, ellipsis: buttons 120 px wide") {
		cx.@div({ .gap = 16 }) {
			foreach (label : (String[]) { "Save", "Save and close", "Save a copy to another folder" }) {
				cx.@div({ .w = 120, .px = 12, .py = 8, .rounded = cx.theme().radius.md, .bg = cx.theme().primary }) {
					cx.text(label, { .color = cx.theme().on_primary, .ellipsis = true });
				};
			}
		};
	};
}
