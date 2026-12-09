// A pan and zoom view in the kit's look, with rulers along its top and left edges.
module qbui::kit;
import qbui, qbui::entity, std::math;

alias PanZoom = headless::PanZoom;
alias ViewAxis = headless::ViewAxis;

<* A pan and zoom view at `scale`, as `headless::pan_zoom` makes it. *>
fn PanZoom pan_zoom(
	double scale = 1,
	double min_scale = 0.001,
	double max_scale = 1000,
	bool flip_y = false,
	bool zoom_x = true,
	bool zoom_y = true
) => headless::pan_zoom(scale, min_scale, max_scale, flip_y, zoom_x, zoom_y);

const float RULER = 22; // the rulers' thickness, in logical pixels

fn void ruler_label(Cx* cx, double value, int decimals, Style style) @private {
	cx.textf("%.*f", decimals, value, style: style);
}

// The ruler of `axis` along the top (`across` false) or the left edge, `size` pixels long.
fn void ruler(Cx* cx, ViewAxis* axis, float size, bool across) @private {
	Theme* t = cx.theme();
	Style bar = { .flex = across ? COLUMN : ROW, .bg = t.surface, .clip = true };
	if (across) {
		bar.w = RULER;
		bar.h = size;
	} else {
		bar.h = RULER;
		bar.w = size;
	}
	int decimals = headless::tick_decimals(axis.tick_step(60));
	Style label = { .color = t.muted, .font_size = t.font_size.sm * 0.85f, .nowrap = true };
	cx.@div(bar) {
		headless::@ticks(axis, size, 60 ; double value, double at) {
			if (across) {
				Style tick = { .overlay = true, .flex = ROW, .y = (float)at, .h = 1, .w = RULER, .bg = t.border };
				cx.box(tick);
				Style text = label;
				text.overlay = true;
				text.y = (float)at + 2;
				text.x = 3;
				ruler_label(cx, value, decimals, text);
			} else {
				Style tick = { .overlay = true, .x = (float)at, .w = 1, .h = RULER, .bg = t.border };
				cx.box(tick);
				Style text = label;
				text.overlay = true;
				text.x = (float)at + 3;
				text.y = 3;
				ruler_label(cx, value, decimals, text);
			}
		};
	};
}

<*
 Lay out the view of `handle`, made with `pan_zoom`, in `style`, with rulers of its axes along the top and the left
 edge when `rulers` is true. The body draws the content as in `headless::@pan_zoom`.
*>
macro void @pan_zoom(
	Cx* cx,
	entity::Handle{PanZoom} handle,
	Style style = { },
	bool rulers = true; @body(PanZoom* view)
) {
	Theme* t = cx.theme();
	PanZoom* view = handle.get(cx)!!;
	style.flex = COLUMN;
	style.border = 1;
	style.border_color = t.border;
	style.clip = true;
	cx.@div(style) {
		if (rulers) {
			cx.@div({ .flex = ROW }) {
				cx.box({ .w = RULER, .h = RULER, .bg = t.surface });
				ruler(cx, &view.x, view.size.w, false);
			};
		}
		cx.@div({ .flex = ROW, .grow = 1 }) {
			if (rulers) ruler(cx, &view.y, view.size.h, true);
			headless::@pan_zoom(cx, handle, { .grow = 1, .bg = t.background } ; PanZoom* v) {
				@body(v);
			};
		};
	};
}
