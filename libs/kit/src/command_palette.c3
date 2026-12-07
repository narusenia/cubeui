// A command palette in the kit's look: a search field over a list of items that narrows as the user types.
module qbui::kit;
import qbui, qbui::kit::headless, qbui::entity, std::collections::list, std::os::env;

<* Default width of the command palette panel, in logical pixels. *>
const float PALETTE_WIDTH = headless::PALETTE_WIDTH;

<* Default maximum height of the command palette results list, in logical pixels. *>
const float PALETTE_MAX_HEIGHT = headless::PALETTE_MAX_HEIGHT;

<* Default height of one result row in the command palette, in logical pixels. *>
const float PALETTE_ROW_HEIGHT = headless::PALETTE_ROW_HEIGHT;

<* Default distance from the top edge of the window to the palette panel, in logical pixels. *>
const float PALETTE_TOP_OFFSET = headless::PALETTE_TOP_OFFSET;

<* Default font size for palette item labels, in logical pixels. *>
const float PALETTE_FONT_SIZE = headless::PALETTE_FONT_SIZE;

<* Sizes of a CommandPalette in place of the defaults; see `kit::headless::CommandPaletteLook`. *>
alias CommandPaletteLook = headless::CommandPaletteLook;

<* One selectable entry in a CommandPalette. *>
alias PaletteItem = headless::PaletteItem;

<* A search field over a list of items that narrows as the user types; see `kit::headless::CommandPalette`. *>
alias CommandPalette = headless::CommandPalette;

<*
 Create a closed CommandPalette in the kit's look with its internal TextField created in `app`. Free with the entity
 or `free`.
*>
fn CommandPalette command_palette(App* app, CommandPaletteLook look = { }) {
	CommandPalette pal = headless::command_palette(app, look);
	pal.input.get(app)!!.look_of = &palette_input_look;
	pal.skin = &command_palette_skin;
	return pal;
}

<*
 Register `on` (from `cx.on_click`) to run when the palette is dismissed without choosing an item.
 Call in the parent view's `render`, alongside `kit::on_change` for item confirmation.
*>
fn void on_palette_dismiss(Cx* cx, entity::Handle{CommandPalette} handle, On on) {
	headless::on_palette_dismiss(cx, handle, on);
}

<*
 The kit's look of a command palette: a panel in the popover color near the top of the window over a dimmed one, a
 search icon before the field, a line under it, rows with the matched characters in the primary color, a muted detail
 and the shortcut in a key cap, the highlighted row on the selection color, and a muted line when nothing matches.
*>
fn void command_palette_skin(CommandPalette* self, Cx* cx) {
	Theme* t = cx.theme();
	Style scrim = {
		.flex = COLUMN,
		.grow = 1,
		.align = CENTER,
		.justify = START,
		.pt = self.look.top_offset ?: PALETTE_TOP_OFFSET,
		.bg = { 0, 0, 0, 88 },
	};
	Style panel = {
		.flex = COLUMN,
		.w = self.look.width ?: PALETTE_WIDTH,
		.bg = t.popover,
		.border = 1,
		.border_color = t.border,
		.rounded = t.radius.lg,
		.shadow = t.shadow,
		.clip = true,
	};
	headless::@palette(cx, self, scrim, panel) {
		render_palette_header(self, cx, t);
		cx.box({ .h = 1, .bg = t.border });
		render_palette_results(self, cx, t, self.query(cx), self.look.font_size ?: PALETTE_FONT_SIZE);
	};
}

<*
 Format a qbui chord string (such as `"primary+shift+p"`) for display on the current platform (`"⌘⇧P"` on macOS,
 `"Ctrl+Shift+P"` elsewhere). Unrecognized strings are copied verbatim into `allocator`.
*>
fn String format_chord(String text, Allocator allocator) {
	if (!text.len) return "";
	Chord? parsed = qbui::chord(text);
	if (catch parsed) return text.copy(allocator);

	DString out;
	out.init(allocator);
	if (env::DARWIN) {
		if (parsed.mods.ctrl) out.append("⌃");
		if (parsed.mods.alt) out.append("⌥");
		if (parsed.mods.shift) out.append("⇧");
		if (parsed.mods.cmd) out.append("⌘");
	} else {
		if (parsed.mods.ctrl) out.append("Ctrl+");
		if (parsed.mods.alt) out.append("Alt+");
		if (parsed.mods.shift) out.append("Shift+");
		if (parsed.mods.cmd) out.append("Super+");
	}
	append_key_name(&out, parsed.key);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

fn void render_palette_header(CommandPalette* self, Cx* cx, Theme* t) @private {
	Style header = {
		.flex = ROW,
		.align = CENTER,
		.h = 40,
		.px = t.space * 3,
		.gap = t.space * 2,
	};
	cx.@div(header) {
		cx.icon(Lucide.SEARCH, { .w = 15, .color = t.muted });
		cx.@div({ .flex = ROW, .align = CENTER, .grow = 1 }) {
			cx.view(self.input);
		};
	};
}

fn void render_palette_results(CommandPalette* self, Cx* cx, Theme* t, String query, float font_size) @private {
	if (!self.filtered.len()) {
		String msg = self.empty_message.len ? self.empty_message : "No matching items";
		float row_h = self.look.row_height ?: PALETTE_ROW_HEIGHT;
		cx.@div({ .flex = ROW, .align = CENTER, .h = row_h * 1.4f, .px = t.space * 3 }) {
			cx.text(msg, { .color = t.muted, .font_size = t.font_size.sm });
		};
		return;
	}
	Style list_style = { .py = t.space, .scroll_bar = { .width = 6, .color = t.muted.alpha(72) } };
	headless::@palette_list(cx, self, list_style ; sz row) {
		PaletteItem* item = &self.items[self.filtered[row].index];
		bool active = row == self.highlighted && !item.disabled;
		Style row_style = {
			.flex = ROW,
			.align = CENTER,
			.px = t.space * 3,
			.gap = t.space * 2,
			.bg = active ? t.selection : { },
			.hover = item.disabled ? (Hover) { } : (Hover) { .bg = active ? t.selection : t.hover },
			.cursor = item.disabled ? DEFAULT : POINTER,
		};
		headless::@palette_row(cx, self, row_style, row ; PaletteItem* unused, bool highlighted) {
			render_palette_label(cx, t, item, query, font_size);
			if (item.shortcut.len) {
				String badge = format_chord(item.shortcut, tmem);
				Style key_style = {
					.px = t.space * 1.5f,
					.py = 2,
					.rounded = t.radius.sm,
					.bg = t.surface,
					.border = 1,
					.border_color = t.border,
				};
				cx.@div(key_style) {
					cx.text(badge, { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true });
				};
			}
		};
	};
}

fn void render_palette_label(Cx* cx, Theme* t, PaletteItem* item, String query, float font_size) @private {
	Color label_color = item.disabled ? t.muted : t.text;
	cx.@div({ .flex = ROW, .align = CENTER, .grow = 1, .gap = t.space * 2, .clip = true }) {
		if (!item.icon.is_empty()) cx.icon(item.icon, { .w = font_size, .color = t.muted });
		List{sz} positions;
		positions.tinit();
		bool highlight = false;
		if (query.len && !item.disabled) {
			FuzzyMatch m = fuzzy_match(query, item.label, &positions);
			highlight = m.matched && positions.len() > 0;
		}
		if (highlight) {
			highlighted_text(cx, item.label, positions.array_view(), label_color, t.primary, font_size);
		} else {
			cx.text(item.label, { .color = label_color, .font_size = font_size, .ellipsis = true });
		}
		if (item.detail.len) {
			cx.text(item.detail, { .color = t.muted, .font_size = t.font_size.sm, .ellipsis = true, .grow = 1 });
		}
	};
}

<*
 `text` in one row, in `normal` with the characters that start at the byte offsets `positions` (ascending, as
 `fuzzy_match` fills them) in `accent`, `font_size` high: the label of a fuzzy match, as the command palette shows it.
 Each offset colors a whole UTF-8 character.
*>
fn void highlighted_text(Cx* cx, String text, sz[] positions, Color normal, Color accent, float font_size) {
	cx.@div({ .flex = ROW, .align = CENTER, .clip = true }) {
		sz cursor = 0;
		sz pi = 0;
		while (pi < positions.len) {
			sz start = positions[pi];
			if (start > cursor) {
				cx.text(text[cursor:start - cursor], { .color = normal, .font_size = font_size, .nowrap = true });
			}
			sz end = char_end(text, start);
			pi++;
			while (pi < positions.len && positions[pi] == end) {
				end = char_end(text, end);
				pi++;
			}
			cx.text(text[start:end - start], { .color = accent, .font_size = font_size, .nowrap = true });
			cursor = end;
		}
		if (cursor < text.len) {
			cx.text(text[cursor..], { .color = normal, .font_size = font_size, .nowrap = true });
		}
	};
}

// The end of the UTF-8 character that starts at byte `at`.
fn sz char_end(String text, sz at) @private {
	sz end = at + 1;
	while (end < text.len && conv::is_cont(text[end])) end++;
	return end;
}

fn TextLook palette_input_look(Theme* t) @private {
	return {
		.own_box = true,
		.box = { .h = 34, .grow = 1, .bg = { } },
		.text = t.text,
		.muted = t.muted,
		.selection = t.selection,
		.caret = t.primary,
	};
}

fn void append_key_name(DString* out, Key key) @private {
	switch (key) {
		case ENTER: out.append(env::DARWIN ? "↩" : "Enter");
		case ESCAPE: out.append("Esc");
		case BACKSPACE: out.append(env::DARWIN ? "⌫" : "Backspace");
		case DELETE: out.append(env::DARWIN ? "⌦" : "Delete");
		case TAB: out.append(env::DARWIN ? "⇥" : "Tab");
		case SPACE: out.append("Space");
		case UP: out.append("↑");
		case DOWN: out.append("↓");
		case LEFT: out.append("←");
		case RIGHT: out.append("→");
		case HOME: out.append("Home");
		case END: out.append("End");
		case PAGE_UP: out.append("PgUp");
		case PAGE_DOWN: out.append("PgDn");
		case INSERT: out.append("Ins");
		default:
			if (key >= Key.F1 && key <= Key.F12) {
				out.appendf("F%d", (int)((uint)key - (uint)Key.F1 + 1));
			} else if ((uint)key >= 'a' && (uint)key <= 'z') {
				out.append_char((char)((uint)key - ('a' - 'A')));
			} else if ((uint)key > ' ' && (uint)key < 127) {
				out.append_char((char)key);
			}
	}
}
