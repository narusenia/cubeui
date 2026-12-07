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

<* How a command palette is laid out and drawn; see `kit::headless::CommandPaletteLook`. *>
alias CommandPaletteLook = headless::CommandPaletteLook;

<* Makes a command palette's look from the theme, on each render. *>
alias CommandPaletteLookOf = headless::CommandPaletteLookOf;

<* How a command palette renders in the app's own look; see `kit::headless::CommandPaletteSkin`. *>
alias CommandPaletteSkin = headless::CommandPaletteSkin;

<* One selectable entry in a CommandPalette. *>
alias PaletteItem = headless::PaletteItem;

<* A search field over a list of items that narrows as the user types; see `kit::headless::CommandPalette`. *>
alias CommandPalette = headless::CommandPalette;

<*
 Create a closed CommandPalette in the kit's look with its internal TextField created in `app`, laid out with the sizes
 of `look` where its `look_of` is not set. Free with the entity or `free`.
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
 The kit's look of a command palette, with the default sizes: a panel in the popover color near the top of the window
 over a dimmed one, a search icon before the field, a line under it, rows with the matched characters in the primary
 color, a muted detail and the shortcut in a key cap, the highlighted row on the selection color, and a muted line when
 nothing matches.
*>
fn CommandPaletteLook command_palette_look(Theme* t) {
	Style row = {
		.flex = ROW,
		.align = CENTER,
		.px = t.space * 3,
		.gap = t.space * 2,
		.hover = { .bg = t.hover },
		.cursor = POINTER,
	};
	Style highlighted_row = row;
	highlighted_row.bg = t.selection;
	highlighted_row.hover = { .bg = t.selection };
	return {
		.width = PALETTE_WIDTH,
		.max_height = PALETTE_MAX_HEIGHT,
		.row_height = PALETTE_ROW_HEIGHT,
		.top_offset = PALETTE_TOP_OFFSET,
		.font_size = PALETTE_FONT_SIZE,
		.scrim = { .flex = COLUMN, .grow = 1, .align = CENTER, .justify = START, .bg = { 0, 0, 0, 88 } },
		.panel = {
			.flex = COLUMN,
			.bg = t.popover,
			.border = 1,
			.border_color = t.border,
			.rounded = t.radius.lg,
			.shadow = t.shadow,
			.clip = true,
		},
		.header = { .flex = ROW, .align = CENTER, .h = 40, .px = t.space * 3, .gap = t.space * 2 },
		.search_icon = { .w = 15, .color = t.muted },
		.search = qbui::icon(Lucide.SEARCH),
		.field = { .flex = ROW, .align = CENTER, .grow = 1 },
		.rule = { .h = 1, .bg = t.border },
		.list = { .py = t.space, .scroll_bar = { .width = 6, .color = t.muted.alpha(72) } },
		.row = row,
		.highlighted_row = highlighted_row,
		.item = { .flex = ROW, .align = CENTER, .grow = 1, .gap = t.space * 2, .clip = true },
		.icon = { .color = t.muted },
		.label = { .color = t.text, .ellipsis = true },
		.disabled_label = { .color = t.muted, .ellipsis = true },
		.matched = t.primary,
		.detail = { .color = t.muted, .font_size = t.font_size.sm, .ellipsis = true, .grow = 1 },
		.key = {
			.px = t.space * 1.5f,
			.py = 2,
			.rounded = t.radius.sm,
			.bg = t.surface,
			.border = 1,
			.border_color = t.border,
		},
		.key_text = { .color = t.muted, .font_size = t.font_size.sm, .nowrap = true },
		.empty = { .flex = ROW, .align = CENTER, .px = t.space * 3 },
		.empty_text = { .color = t.muted, .font_size = t.font_size.sm },
	};
}

<* Draws a command palette in its `look_of`, or in `command_palette_look` of the theme with the sizes of its `look`. *>
fn void command_palette_skin(CommandPalette* self, Cx* cx) {
	CommandPaletteLook look = palette_look(self, cx.theme());
	Style scrim = look.scrim;
	scrim.pt = look.top_offset ?: PALETTE_TOP_OFFSET;
	Style panel = look.panel;
	panel.w = look.width ?: PALETTE_WIDTH;
	headless::@palette(cx, self, scrim, panel) {
		cx.@div(look.header) {
			cx.icon(look.search, look.search_icon);
			cx.@div(look.field) {
				cx.view(self.input);
			};
		};
		if (look.rule.h) cx.box(look.rule);
		render_palette_results(self, cx, &look, self.query(cx));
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

// The look a palette draws in: its `look_of`, kept in `look` for the list's sizes, or the theme's with the sizes of
// `look`, which the app may have set when it made the palette.
fn CommandPaletteLook palette_look(CommandPalette* self, Theme* t) @private {
	if (self.look_of) {
		self.look = self.look_of(t);
		return self.look;
	}
	CommandPaletteLook look = command_palette_look(t);
	look.width = self.look.width ?: look.width;
	look.max_height = self.look.max_height ?: look.max_height;
	look.row_height = self.look.row_height ?: look.row_height;
	look.top_offset = self.look.top_offset ?: look.top_offset;
	look.font_size = self.look.font_size ?: look.font_size;
	return look;
}

fn void render_palette_results(CommandPalette* self, Cx* cx, CommandPaletteLook* look, String query) @private {
	if (!self.filtered.len()) {
		String msg = self.empty_message.len ? self.empty_message : "No matching items";
		Style empty = look.empty;
		empty.h = (look.row_height ?: PALETTE_ROW_HEIGHT) * 1.4f;
		cx.@div(empty) {
			cx.text(msg, look.empty_text);
		};
		return;
	}
	headless::@palette_list(cx, self, look.list ; sz row) {
		PaletteItem* item = &self.items[self.filtered[row].index];
		Style row_style = row == self.highlighted && !item.disabled ? look.highlighted_row : look.row;
		if (item.disabled) {
			row_style.hover = { };
			row_style.cursor = DEFAULT;
		}
		headless::@palette_row(cx, self, row_style, row ; PaletteItem* unused, bool highlighted) {
			render_palette_label(cx, look, item, query);
			if (item.shortcut.len) {
				cx.@div(look.key) {
					cx.text(format_chord(item.shortcut, tmem), look.key_text);
				};
			}
		};
	};
}

fn void render_palette_label(Cx* cx, CommandPaletteLook* look, PaletteItem* item, String query) @private {
	float font_size = look.font_size ?: PALETTE_FONT_SIZE;
	Style label = item.disabled ? look.disabled_label : look.label;
	label.font_size = label.font_size ?: font_size;
	cx.@div(look.item) {
		if (!item.icon.is_empty()) {
			Style icon = look.icon;
			icon.w = icon.w ?: font_size;
			cx.icon(item.icon, icon);
		}
		List{sz} positions;
		positions.tinit();
		bool highlight = false;
		if (query.len && !item.disabled) {
			FuzzyMatch m = fuzzy_match(query, item.label, &positions);
			highlight = m.matched && positions.len() > 0;
		}
		if (highlight) {
			highlighted_text(cx, item.label, positions.array_view(), label.color, look.matched, label.font_size);
		} else {
			cx.text(item.label, label);
		}
		if (item.detail.len) cx.text(item.detail, look.detail);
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
