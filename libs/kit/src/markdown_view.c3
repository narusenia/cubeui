// Markdown drawn as styled text in the kit's look: headings, paragraphs, lists, quotes, code blocks and tables from a
// `markdown::Document`, which can grow while a reply streams in.
module qbui::kit;
import qbui, markdown, std::math, std::collections::list;

<* Colors a code block: append to `runs` the runs of `code`, a block in the language `lang`, in the temp allocator. *>
alias CodeHighlighter = fn void(void* data, String lang, String code, List{TextRun}* runs);

<*
 Fonts and colors for Markdown, beyond the theme's. A font of 0 is the element's: without a bold font, strong text
 is drawn in the text color over the muted body; without a monospace font, code is in the body font on a background.
*>
struct MarkdownLook {
	FontId mono; // code, from `app.add_font` or `app.add_system_font`
	FontId bold; // strong text and table headers
	FontId italic; // emphasis
	CodeHighlighter highlight; // colors code blocks; null = one color
	void* highlight_data; // passed to `highlight`
}

// Where the styles of spans change in `text`: the start, every span's ends, and the end, sorted and apart.
fn sz[] span_bounds(markdown::Inline* text) @private {
	List{sz} bounds;
	bounds.tinit();
	bounds.push(0);
	bounds.push(text.text.len);
	foreach (s : text.spans) {
		bounds.push(s.start);
		bounds.push(s.end);
	}
	sz[] b = bounds.array_view();
	for (sz i = 1; i < b.len; i++) {
		// a few bounds: insertion sort
		for (sz j = i; j > 0 && b[j - 1] > b[j]; j--) @swap(b[j - 1], b[j]);
	}
	sz n = 0;
	foreach (x : b) {
		if (!n || b[n - 1] != x) b[n++] = x;
	}
	return b[:n];
}

<*
 The runs that paint `text`'s spans, in the temp allocator: strong in `look.bold` (or the text color), emphasis in
 `look.italic`, code in `look.mono` on the hover color, links in the primary color, underlined, and struck text in the
 muted color. Overlapping spans are cut where their styles change, so the runs are sorted and apart.
*>
fn TextRun[] markdown_runs(markdown::Inline* text, MarkdownLook* look, Theme* t) {
	List{TextRun} runs;
	runs.tinit();
	sz[] bounds = span_bounds(text);
	for (sz i = 0; i + 1 < bounds.len; i++) {
		TextRun run = { .start = bounds[i], .end = bounds[i + 1] };
		bool styled = false;
		foreach (s : text.spans) {
			if (s.start > run.start || s.end < run.end || s.start == s.end) continue;
			styled = true;
			switch (s.kind) {
				case STRONG:
					if (look.bold) {
						run.font = run.font ?: look.bold;
					} else if (!run.color.a) {
						run.color = t.text; // a link inside keeps its color
					}
				case EMPHASIS:
					run.font = run.font ?: look.italic;
				case CODE:
					run.font = look.mono;
					run.background = t.hover;
				case LINK:
					run.color = t.primary;
					run.underline = true;
				case STRIKE:
					run.color = t.muted;
			}
		}
		if (styled) runs.push(run);
	}
	return runs.array_view();
}

fn void inline_text(Cx* cx, markdown::Inline* text, MarkdownLook* look, Style style) @private {
	cx.styled_text(text.text, markdown_runs(text, look, cx.theme()), style);
}

fn float heading_size(Theme* t, int level) @private {
	switch (level) {
		case 1: return t.font_size.lg * 1.6f;
		case 2: return t.font_size.lg * 1.3f;
		case 3: return t.font_size.lg;
		default: return t.font_size.md;
	}
}

fn void list_item(Cx* cx, markdown::Block* b, MarkdownLook* look) @private {
	Theme* t = cx.theme();
	cx.@div({ .flex = ROW, .align = START, .gap = t.space * 2, .pl = t.space * 5 * b.level }) {
		cx.@div({ .flex = ROW, .justify = END, .w = t.space * 4, .h = t.font_size.md * 1.4f, .align = CENTER }) {
			switch {
				case b.task == DONE:
					cx.@div({ .w = 14, .h = 14, .rounded = 3, .bg = t.primary, .align = CENTER, .justify = CENTER }) {
						cx.icon(Lucide.CHECK, { .w = 12, .color = t.on_primary });
					};
				case b.task == OPEN:
					cx.box({ .w = 14, .h = 14, .rounded = 3, .border = 1, .border_color = t.muted });
				case b.ordered:
					cx.textf("%d.", b.number, style: { .color = t.muted, .nowrap = true });
				default:
					cx.box({ .w = 5, .h = 5, .rounded = 2.5f, .bg = t.muted });
			}
		};
		Style text = { .color = b.task == DONE ? t.muted : t.text, .grow = 1 };
		inline_text(cx, &b.content, look, text);
	};
}

// How wide each column's widest text is, so the cells of a column line up from row to row.
fn float[] column_widths(Cx* cx, markdown::Block* b, MarkdownLook* look, float pad) @private {
	float[] widths = mem::temp_array(float, b.columns);
	if (!cx.fonts().loaded) return widths;
	foreach (i, &cell : b.cells) {
		int c = (int)(i % b.columns);
		Style text = { .nowrap = true };
		if (i < b.columns) text.font = look.bold;
		// shortcut: a cell with code is measured all in the monospace font, which is wider; measure by runs if it is too wide
		foreach (span : cell.spans) {
			if (span.kind == CODE && look.mono) text.font = look.mono;
		}
		foreach (line : cx.layout_text(cell.text, float::inf, text).lines) {
			widths[c] = math::max(widths[c], line.width + pad);
		}
	}
	return widths;
}

fn void table(Cx* cx, markdown::Block* b, MarkdownLook* look) @private {
	Theme* t = cx.theme();
	sz rows = b.columns ? b.cells.len() / b.columns : 0;
	float pad = t.space * 3;
	float[] widths = column_widths(cx, b, look, pad * 2);
	cx.@div({ .flex = COLUMN, .border = 1, .border_color = t.border, .rounded = t.radius.md, .clip = true }) {
		for (sz r = 0; r < rows; r++) {
			if (r) cx.box({ .h = 1, .bg = t.border });
			cx.@div({ .flex = ROW, .bg = r == 0 ? t.surface : { } }) {
				for (int c = 0; c < b.columns; c++) {
					// every row gives a column the same width, and the same share of the room left over
					Style cell = { .flex = COLUMN, .w = widths[c], .grow = 1, .px = pad, .py = t.space * 1.5f };
					switch (b.aligns[c]) {
						case CENTER: cell.align = CENTER;
						case RIGHT: cell.align = END;
						default: cell.align = START;
					}
					cx.@div(cell) {
						Style text = { .color = t.text };
						if (r == 0) text.font = look.bold;
						inline_text(cx, &b.cells[r * b.columns + c], look, text);
					};
				}
			};
		}
	};
}

<*
 Draw the blocks of `doc` in a column, in `look`. Each code block has a header with its language, and the body draws
 what goes at its right end, such as a button that copies the code: `kit::icon_button(cx, ..., cx.on_click(&Chat.copy,
 block))`, where `block` indexes `doc.blocks`; an empty body draws nothing there. A code block still open, while a reply
 streams in, is drawn as it will look once closed.
*>
macro void @markdown(Cx* cx, markdown::Document* doc, MarkdownLook look = { }; @actions(sz block)) {
	Theme* t = cx.theme();
	cx.@div({ .flex = COLUMN, .gap = t.space * 3 }) {
		foreach (i, &b : doc.blocks) {
			switch (b.kind) {
				case PARAGRAPH:
					inline_text(cx, &b.content, &look, { .color = t.text });
				case HEADING:
					Style heading = { .color = t.text, .font_size = heading_size(t, b.level), .font = look.bold };
					if (i) heading.pt = t.space * 2;
					inline_text(cx, &b.content, &look, heading);
				case ITEM:
					list_item(cx, b, &look);
				case QUOTE:
					cx.@div({ .flex = ROW, .gap = t.space * 3 }) {
						cx.box({ .w = 3, .rounded = 1.5f, .bg = t.border });
						inline_text(cx, &b.content, &look, { .color = t.muted, .grow = 1 });
					};
				case CODE:
					Style box = {
						.flex = COLUMN,
						.border = 1,
						.border_color = t.border,
						.rounded = t.radius.md,
						.bg = t.surface,
					};
					cx.@div(box) {
						cx.@div(
							{ .flex = ROW, .align = CENTER, .h = t.font_size.md * 2, .pl = t.space * 3, .pr = t.space }
						) {
							cx.text(b.lang, { .color = t.muted, .font_size = t.font_size.sm, .grow = 1 });
							@actions(i);
						};
						List{TextRun} runs;
						runs.tinit();
						if (look.highlight) look.highlight(look.highlight_data, b.lang, b.content.text, &runs);
						foreach (&run : runs) run.font = run.font ?: look.mono;
						if (!runs.len()) runs.push({ .start = 0, .end = b.content.text.len, .font = look.mono });
						Style code = { .color = t.text, .px = t.space * 3, .pb = t.space * 3 };
						cx.styled_text(b.content.text, runs.array_view(), code);
					};
				case TABLE:
					table(cx, b, &look);
				case RULE:
					cx.box({ .h = 1, .bg = t.border });
			}
		}
	};
}
