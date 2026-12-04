// Every style property, one section each; the page scrolls.
module gallery;
import cubeui;

const Color TEXT = { 0xcd, 0xd6, 0xf4, 255 };
const Color MUTED = { 0x7f, 0x84, 0x9c, 255 };
const Color PANEL = { 0x31, 0x32, 0x44, 255 };
const Color BLUE = { 0x89, 0xb4, 0xfa, 255 };
const Color GREEN = { 0xa6, 0xe3, 0xa1, 255 };
const Color PINK = { 0xf3, 0x8b, 0xa8, 255 };
const Style BOX = { .w = 32, .h = 32, .rounded = 6, .bg = BLUE };

struct Gallery {
	Scroll page;
}

fn void Gallery.render(&self, Cx* cx) {
	cx.@div({ .flex = COLUMN, .bg = cubeui::rgb(0x1e1e2e) }) {
		cx.@div({ .flex = COLUMN, .gap = 4, .p = 24, .drag = true }) {
			cx.text("style", { .font_size = 28, .color = TEXT });
			cx.text(
				"Every style property. Cmd+Option+I shows the layout overlay.",
				{ .font_size = 14, .color = MUTED }
			);
		};
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = 24, .px = 24, .py = 8, .scroll = &self.page }) {
			flex_section(cx);
			size_section(cx);
			paint_section(cx);
			text_section(cx);
		};
	};
}

macro void @section(Cx* cx, String title; @body()) {
	cx.@div({ .flex = COLUMN, .gap = 8 }) {
		cx.text(title, { .font_size = 16, .color = TEXT });
		@body();
	};
}

fn void flex_section(Cx* cx) {
	@section(cx, "flex, gap") {
		cx.@div({ .gap = 16, .align = START }) {
			cx.@div({ .flex = ROW, .gap = 4, .p = 8, .bg = PANEL }) {
				for (int i = 0; i < 3; i++) cx.@div(BOX) {
				};
			};
			cx.@div({ .flex = COLUMN, .gap = 4, .p = 8, .bg = PANEL }) {
				for (int i = 0; i < 3; i++) cx.@div(BOX) {
				};
			};
		};
	};
	@section(cx, "align: STRETCH, START, CENTER, END") {
		cx.@div({ .gap = 8 }) {
			foreach (align : Align::values) {
				cx.@div({ .w = 96, .h = 64, .p = 8, .align = align, .bg = PANEL }) {
					cx.@div({ .w = 32, .bg = GREEN, .h = align == STRETCH ? 0 : 24 }) {
					};
				};
			}
		};
	};
	@section(cx, "justify: START, CENTER, END, SPACE_BETWEEN") {
		cx.@div({ .flex = COLUMN, .gap = 8 }) {
			foreach (justify : Justify::values) {
				cx.@div({ .gap = 4, .p = 4, .justify = justify, .bg = PANEL }) {
					for (int i = 0; i < 3; i++) cx.@div({ .w = 24, .h = 16, .bg = GREEN }) {
					};
				};
			}
		};
	};
}

fn void size_section(Cx* cx) {
	@section(cx, "p, px, py") {
		cx.@div({ .gap = 8, .align = START }) {
			cx.@div({ .p = 16, .bg = PANEL }) {
				cx.@div(BOX) {
				};
			};
			cx.@div({ .px = 32, .py = 4, .bg = PANEL }) {
				cx.@div(BOX) {
				};
			};
			cx.@div({ .p = 16, .py = 0, .bg = PANEL }) {
				cx.@div(BOX) {
				};
			};
		};
	};
	@section(cx, "w, h, grow") {
		cx.@div({ .gap = 8 }) {
			cx.@div({ .w = 80, .h = 32, .bg = PINK }) {
			};
			cx.@div({ .grow = 1, .h = 32, .bg = BLUE }) {
			};
			cx.@div({ .grow = 2, .h = 32, .bg = GREEN }) {
			};
		};
	};
}

fn void paint_section(Cx* cx) {
	@section(cx, "bg, rounded, border, shadow, hover") {
		cx.@div({ .gap = 24, .p = 8 }) {
			cx.@div({ .w = 64, .h = 64, .bg = BLUE }) {
			};
			cx.@div({ .w = 64, .h = 64, .bg = BLUE, .rounded = 16 }) {
			};
			cx.@div({ .w = 64, .h = 64, .rounded = 8, .border = 3, .border_color = PINK }) {
			};
			cx.@div(
				{
					.w = 64,
					.h = 64,
					.bg = GREEN,
					.rounded = 8,
					.shadow = { .y = 6, .blur = 12, .color = { 0, 0, 0, 160 } }
				}
			) {
			};
			cx.@div(
				{
					.w = 64,
					.h = 64,
					.rounded = 8,
					.border = 2,
					.bg = PANEL,
					.border_color = MUTED,
					.hover = { .bg = BLUE, .border_color = TEXT }
				}
			) {
			};
		};
	};
}

fn void text_section(Cx* cx) {
	@section(cx, "color, font_size") {
		cx.@div({ .gap = 16, .align = END }) {
			cx.text("small", { .font_size = 12, .color = MUTED });
			cx.text("default");
			cx.text("large", { .font_size = 24, .color = PINK });
			cx.text("larger", { .font_size = 36, .color = GREEN });
		};
	};
}
