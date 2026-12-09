module qbui @feat(SAFE_MODE); // DEBUG_TOOLS

<*
 The tree under `root` as text: one line per element with its rect, the style fields that are set, and its source line.
*>
fn String dump(Element* root, Allocator allocator = tmem) {
	DString out;
	out.init(allocator);
	dump_element(&out, root, 0);
	return out.str_view();
}

fn void dump_element(DString* out, Element* e, int depth) @private {
	for (int i = 0; i < depth; i++) out.append("  ");
	describe_element(out, e);
	for (Element* c = e.first_child; c; c = c.next) dump_element(out, c, depth + 1);
}

<* One line for `e`: its kind, rect, the style fields that are set, and its source line. *>
fn void describe_element(DString* out, Element* e) {
	if (e.text.len) {
		out.appendf("text %g,%g %gx%g \"%s\"", e.rect.x, e.rect.y, e.rect.w, e.rect.h, e.text);
	} else {
		out.appendf("div %g,%g %gx%g", e.rect.x, e.rect.y, e.rect.w, e.rect.h);
	}

	Style* s = &e.style;
	if (s.flex == COLUMN) out.append(" column");
	if (s.align != STRETCH) out.appendf(" align=%s", s.align);
	if (s.justify != START) out.appendf(" justify=%s", s.justify);
	if (s.gap) out.appendf(" gap=%g", s.gap);
	if (s.p) out.appendf(" p=%g", s.p);
	if (s.px) out.appendf(" px=%g", s.px);
	if (s.py) out.appendf(" py=%g", s.py);
	if (s.pt) out.appendf(" pt=%g", s.pt);
	if (s.pr) out.appendf(" pr=%g", s.pr);
	if (s.pb) out.appendf(" pb=%g", s.pb);
	if (s.pl) out.appendf(" pl=%g", s.pl);
	if (s.m) out.appendf(" m=%g", s.m);
	if (s.mx) out.appendf(" mx=%g", s.mx);
	if (s.my) out.appendf(" my=%g", s.my);
	if (s.mt) out.appendf(" mt=%g", s.mt);
	if (s.mr) out.appendf(" mr=%g", s.mr);
	if (s.mb) out.appendf(" mb=%g", s.mb);
	if (s.ml) out.appendf(" ml=%g", s.ml);
	if (s.w) out.appendf(" w=%g", s.w);
	if (s.h) out.appendf(" h=%g", s.h);
	if (s.min_w) out.appendf(" min_w=%g", s.min_w);
	if (s.max_w) out.appendf(" max_w=%g", s.max_w);
	if (s.min_h) out.appendf(" min_h=%g", s.min_h);
	if (s.max_h) out.appendf(" max_h=%g", s.max_h);
	if (s.grow) out.appendf(" grow=%g", s.grow);
	if (s.bg.a) out.appendf(" bg=%s", hex(s.bg));
	if (s.fade) out.appendf(" fade=%g", s.fade);
	if (s.transition.duration) out.appendf(" transition=%dms", s.transition.duration.to_ms());
	if (s.transition.layout) out.append(" transition.layout");
	if (s.key) out.appendf(" key=%d", s.key);
	if (s.rounded) out.appendf(" rounded=%g", s.rounded);
	if (s.border) out.appendf(" border=%g", s.border);
	float[4] sides = s.border_sides();
	if (s.border_top || s.border_right || s.border_bottom || s.border_left) out.appendf(
		" border_sides=%g,%g,%g,%g",
		sides[0],
		sides[1],
		sides[2],
		sides[3]
	);
	if (s.border_color.a) out.appendf(" border_color=%s", hex(s.border_color));
	if (s.shadow.color.a) out.appendf(
		" shadow=%g,%g,%g,%s",
		s.shadow.x,
		s.shadow.y,
		s.shadow.blur,
		hex(s.shadow.color)
	);
	if (s.hover.bg.a) out.appendf(" hover.bg=%s", hex(s.hover.bg));
	if (s.hover.border_color.a) out.appendf(" hover.border_color=%s", hex(s.hover.border_color));
	if (s.pressed.bg.a) out.appendf(" pressed.bg=%s", hex(s.pressed.bg));
	if (s.pressed.border_color.a) out.appendf(" pressed.border_color=%s", hex(s.pressed.border_color));
	if (s.drag) out.append(" drag");
	if (s.overlay) out.append(" overlay");
	if (s.nowrap) out.append(" nowrap");
	if (s.ellipsis) out.append(" ellipsis");
	if (s.wrap) out.append(" wrap");
	if (s.max_lines) out.appendf(" max_lines=%d", s.max_lines);
	if (s.cursor != DEFAULT) out.appendf(" cursor=%s", s.cursor);
	if (s.x || s.y) out.appendf(" x=%g y=%g", s.x, s.y);
	if (s.clip) out.append(" clip");
	if (s.scroll) out.appendf(" scroll=%g,%g", s.scroll.x, s.scroll.y);
	if (s.color.a) out.appendf(" color=%s", hex(s.color));
	if (s.font_size) out.appendf(" font_size=%g", s.font_size);
	if (s.line_height) out.appendf(" line_height=%g", s.line_height);
	out.appendf("  @%s:%d\n", e.file, e.line);
}

fn String hex(Color c) @private => string::tformat("#%02x%02x%02x%02x", c.r, c.g, c.b, c.a);
