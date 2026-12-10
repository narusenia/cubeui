// Tracks of clips over time in a pan and zoom view, with a ruler of time codes, a playhead and track headers.
module qbui::kit;
import qbui, qbui::lucide, std::math;

alias TimelineClip = headless::TimelineClip;
alias TimelineTrack = headless::TimelineTrack;
alias TimelineEdit = headless::TimelineEdit;

const float TRACK_H = 34; // a track's height, in logical pixels
const float TRACK_HEADER_W = 150; // the width of the track headers at the left
const float CLIP_EDGE = 6; // how near a clip's end the pointer trims it instead of moving it
const float SNAP_PIXELS = 8; // how near an edge, on screen, a moved edge snaps to it

<*
 A timeline: an entity that shows the tracks of `edit` in the pan and zoom view `view`, which zooms only in time.
 Track headers at the left show each track's name and buttons that mute and lock it. A press or a drag on the ruler
 moves the playhead, and so do Left and Right by a frame (with Shift by ten) and Home. A press selects a clip, Shift
 adds to the selection, and a drag moves the selected clips or, near a clip's ends, trims it, snapping to the
 playhead, to other clips' edges and to frames. A drag from an empty place selects the clips in a box. Only the clips
 in view are laid out. Make one with `timeline`; learn of changes with `on_change`, `on_commit` and `on_seek`.
*>
struct TimelineView {
	TimelineEdit edit;
	Handle{PanZoom} view;
	Style style; // the timeline's, such as its size
	float press_x, press_y; // the pointer at the press of the drag, in the tracks' pixels
	float box_x, box_y; // the pointer during a box selection
	bool edited; // the drag has changed a clip
	sz drawn; // how many clips the last render laid out
	Kept changed; // see `on_change`
	Kept committed; // see `on_commit`
	Kept seeked; // see `on_seek`
}

<*
 A timeline shown through `view`, a pan and zoom view the timeline makes an entity of and releases with itself, whose
 times snap to multiples of `frame` (0 = none), with time codes counting frames when `frame` is set. Add tracks with
 `edit.add`. `ctx` is the App or a Cx.
*>
macro TimelineView timeline_view(
	ctx,
	PanZoom view = pan_zoom(zoom_y: false),
	double frame = 0,
	Style style = { .grow = 1 }
) {
	return { .edit = { .frame = frame }, .view = qbui::create(ctx, view), .style = style };
}

<*
 Send the message, or run the method, given as `cx.on_click` takes them, whenever a clip or a track's switch changes, on
 every step of a drag.
*>
macro void Handle{TimelineView}.on_change(self, Cx* cx, ...) => cx.keep(&self.peek(cx).changed, cx.handler(...$vaarg));

<*
 Send the message, or run the method, given as `cx.on_click` takes them, once a change is done: at the end of a drag
 that changed a clip, and after a switch.
*>
macro void Handle{TimelineView}.on_commit(
	self,
	Cx* cx,
	...
) => cx.keep(&self.peek(cx).committed, cx.handler(...$vaarg));

<*
 Send the message, or run the method, given as `cx.on_click` takes them, when the user moves the playhead; read
 `edit.playhead`.
*>
macro void Handle{TimelineView}.on_seek(self, Cx* cx, ...) => cx.keep(&self.peek(cx).seeked, cx.handler(...$vaarg));

<* Free the tracks. *>
fn void TimelineView.free(&self) {
	self.edit.free();
	self.changed.free();
	self.committed.free();
	self.seeked.free();
}

fn void timeline_commit(TimelineView* self, Cx* cx) @private {
	cx.send(self.changed);
	cx.send(self.committed);
}

<* Mute or unmute track `track`, as its header's button does. *>
fn void TimelineView.toggle_mute(&self, Cx* cx, int track) {
	self.edit.tracks[track].muted = !self.edit.tracks[track].muted;
	timeline_commit(self, cx);
}

<* Lock or unlock track `track`, as its header's button does; locking unselects its clips. *>
fn void TimelineView.toggle_lock(&self, Cx* cx, int track) {
	TimelineTrack* t = &self.edit.tracks[track];
	t.locked = !t.locked;
	if (t.locked) foreach (&c : t.clips) c.selected = false;
	timeline_commit(self, cx);
}

fn void timeline_seek(TimelineView* self, Cx* cx, double time) @private {
	double before = self.edit.playhead;
	self.edit.seek(time);
	if (self.edit.playhead == before) return cx.skip_render();
	cx.send(self.seeked);
}

<* Move the playhead to the pointer while the left button is down on the ruler. *>
fn void TimelineView.use_ruler(&self, Cx* cx, PointerEvent e) {
	PanZoom* v = self.view.get(cx);
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			cx.focus_self();
			self.edit.drag = SEEK;
			timeline_seek(self, cx, v.x.to_content(e.x));
		case POINTER_MOVE:
			if (self.edit.drag != SEEK) return cx.propagate();
			timeline_seek(self, cx, v.x.to_content(e.x));
		case POINTER_UP:
			if (self.edit.drag != SEEK) return cx.propagate();
			self.edit.release();
		default:
	}
}

fn sz track_at(float y) @private => (sz)math::max(y, 0.0f) / (sz)TRACK_H;

// Start a drag at `e`: on a clip or its ends, or a box from an empty place.
fn void timeline_press(TimelineView* self, PanZoom* v, PointerEvent e) @private {
	sz track = track_at(e.y);
	if (track < self.edit.tracks.len()) {
		TimelineTrack* t = &self.edit.tracks[track];
		double margin = CLIP_EDGE / v.x.scale;
		double time = v.x.to_content(e.x);
		sz[2] near = t.visible(time - margin, time + margin);
		// the clip under the pointer first, then the ends just outside clips, so a clip after another can be trimmed
		for (int pass = 0; pass < 2; pass++) for (sz i = near[0]; i < near[1]; i++) {
			TimelineClip* c = &t.clips[i];
			float start = (float)v.x.to_view(c.start);
			float end = (float)v.x.to_view(c.end);
			if (e.x < start - CLIP_EDGE || e.x > end + CLIP_EDGE) continue;
			if (pass == 0 && (e.x < start || e.x > end)) continue;
			headless::TimelineDrag drag = MOVE;
			if (end - start > CLIP_EDGE * 3) {
				if (e.x <= start + CLIP_EDGE) drag = TRIM_START;
				if (e.x >= end - CLIP_EDGE) drag = TRIM_END;
			}
			if (drag == MOVE && (e.x < start || e.x > end)) continue;
			self.edit.press_clip(track, i, drag, add: e.mods.shift);
			return;
		}
	}
	if (!e.mods.shift) self.edit.select_none();
	self.edit.drag = BOX;
	self.box_x = e.x;
	self.box_y = e.y;
}

<* Select, move and trim clips with the left button; pass the others on to the view, to pan. *>
fn void TimelineView.use_pointer(&self, Cx* cx, PointerEvent e) {
	PanZoom* v = self.view.get(cx);
	switch (e.kind) {
		case POINTER_DOWN:
			if (e.button != qbui::LEFT_BUTTON) return cx.propagate();
			cx.focus_self();
			self.press_x = e.x;
			self.press_y = e.y;
			self.edited = false;
			timeline_press(self, v, e);
		case POINTER_MOVE:
			switch (self.edit.drag) {
				case MOVE:
				case TRIM_START:
				case TRIM_END:
					if (!self.edit.drag_to(v.x.to_content(e.x) - v.x.to_content(self.press_x))) {
						return cx.skip_render();
					}
					self.edited = true;
					cx.send(self.changed);
				case BOX:
					self.box_x = e.x;
					self.box_y = e.y;
				default:
					return cx.propagate();
			}
		case POINTER_UP:
			if (self.edit.drag == NONE || self.edit.drag == SEEK) return cx.propagate();
			if (self.edit.drag == BOX) {
				double from = v.x.to_content(self.press_x);
				self.edit.select_box(from, v.x.to_content(e.x), track_at(self.press_y), track_at(e.y), add: true);
			}
			if (self.edited) cx.send(self.committed);
			self.edit.release();
		default:
	}
}

<* Move the playhead a frame with Left and Right, ten with Shift, and to the start with Home. *>
fn void TimelineView.use_key(&self, Cx* cx, KeyEvent e) {
	double step = (self.edit.frame > 0 ? self.edit.frame : 0.1) * (e.mods.shift ? 10 : 1);
	switch (e.key) {
		case Key.LEFT: timeline_seek(self, cx, self.edit.playhead - step);
		case Key.RIGHT: timeline_seek(self, cx, self.edit.playhead + step);
		case Key.HOME: timeline_seek(self, cx, 0);
		default: return cx.propagate();
	}
}

<* The view's time axis and the frame length, for drawing the ruler. *>
struct TimeRuler {
	ViewAxis x;
	double frame;
}

<* Draw the ruler's ticks with time codes. *>
fn void draw_time_ruler(Canvas* c, TimeRuler r) {
	Theme* t = c.theme;
	float size = t.font_size.sm * 0.85f;
	double fps = r.frame > 0 ? 1 / r.frame : 0;
	headless::@ticks(&r.x, c.width, 90 ; double value, double at) {
		c.rect((float)at, c.height - 8, 1, 8, t.border);
		c.text(headless::timecode(value, fps), (float)at + 3, 3, t.muted, size);
	};
}

fn void track_header(Cx* cx, TimelineTrack* track, int i) @private {
	Theme* t = cx.theme();
	Style row = {
		.flex = ROW,
		.align = CENTER,
		.h = TRACK_H - 1,
		.px = t.space * 2,
		.gap = t.space / 2,
	};
	cx.@div(row) {
		Style name = { .grow = 1, .nowrap = true, .clip = true, .font_size = t.font_size.sm };
		name.color = track.muted ? t.muted : t.text;
		cx.text(track.name, name);
		icon_button(
			cx,
			qbui::icon(track.muted ? Lucide.EYE_OFF : Lucide.EYE),
			cx.on_click(&TimelineView.toggle_mute, i),
			tip: track.muted ? "Unmute" : "Mute"
		);
		icon_button(
			cx,
			qbui::icon(Lucide.LOCK),
			cx.on_click(&TimelineView.toggle_lock, i),
			kind: track.locked ? DEFAULT : GHOST,
			tip: track.locked ? "Unlock" : "Lock"
		);
	};
	cx.box({ .h = 1, .bg = t.border });
}

fn void clip_box(Cx* cx, PanZoom* v, TimelineTrack* track, TimelineClip* c) @private {
	Theme* t = cx.theme();
	float x = (float)v.x.to_view(c.start);
	float w = math::max((float)((c.end - c.start) * v.x.scale), 2.0f);
	Style look = {
		.overlay = true,
		.flex = ROW,
		.align = CENTER,
		.x = x,
		.y = 3,
		.w = w,
		.h = TRACK_H - 6,
		.rounded = 4,
		.clip = true,
		.bg = track.locked || track.muted ? c.color.alpha(110) : c.color,
		.outline = c.selected ? 2 : 0, // inside the clip, taking no room, so the name does not move
		.outline_offset = -2,
		.outline_color = t.text,
	};
	cx.@div(look) {
		if (c.samples.len && c.sample_rate > 0) {
			// takes no room, under the name
			Style wave = { .overlay = true, .w = w, .h = TRACK_H - 6 };
			waveform(cx, c.samples, c.sample_rate / v.x.scale, wave, color: qbui::rgb(0xffffff).alpha(90));
		}
		Cursor edge = track.locked ? Cursor.NOT_ALLOWED : Cursor.EW_RESIZE;
		cx.box({ .w = CLIP_EDGE, .h = TRACK_H - 6, .cursor = edge });
		Style label = { .grow = 1, .nowrap = true, .clip = true, .font_size = t.font_size.sm };
		label.color = qbui::rgb(0xffffff);
		cx.text(c.name, label);
		cx.box({ .w = CLIP_EDGE, .h = TRACK_H - 6, .cursor = edge });
	};
}

fn void tracks_area(TimelineView* self, Cx* cx, PanZoom* v) @private {
	Theme* t = cx.theme();
	double[2] seen = v.x.visible(v.size.w);
	self.drawn = 0;
	Style rows = { .flex = COLUMN, .overlay = true, .w = v.size.w, .h = v.size.h - RULER };
	cx.@div(rows) {
		foreach (&track : self.edit.tracks) {
			cx.@div({ .flex = ROW, .h = TRACK_H - 1 }) {
				sz[2] shown = track.visible(seen[0], seen[1]);
				for (sz i = shown[0]; i < shown[1]; i++) clip_box(cx, v, track, &track.clips[i]);
				self.drawn += shown[1] - shown[0];
			};
			cx.box({ .h = 1, .bg = t.border.alpha(120) });
		}
	};
	if (self.edit.drag == BOX) {
		Style box = {
			.overlay = true,
			.x = math::min(self.press_x, self.box_x),
			.y = math::min(self.press_y, self.box_y),
			.w = math::abs(self.box_x - self.press_x) ?: qbui::ZERO, // not the whole width at the press
			.h = math::abs(self.box_y - self.press_y) ?: qbui::ZERO,
			.bg = t.primary.alpha(40),
			.border = 1,
			.border_color = t.primary,
		};
		cx.box(box);
	}
}

<* Draw the track headers, and the ruler, the clips in view and the playhead in the view. *>
fn void TimelineView.render(&self, Cx* cx) {
	cx.adopt(self.view);
	Theme* t = cx.theme();
	Style outer = self.style;
	outer.flex = ROW;
	outer.border = 1;
	outer.border_color = t.border;
	outer.clip = true;
	// the view's region takes the focus, and the keys it does not use come up to here
	cx.@div(outer, cx.on_key_down(&TimelineView.use_key)) {
		cx.@div({ .flex = COLUMN, .w = TRACK_HEADER_W, .bg = t.surface }) {
			cx.box({ .h = RULER - 1 });
			cx.box({ .h = 1, .bg = t.border });
			foreach (i, &track : self.edit.tracks) track_header(cx, track, (int)i);
		};
		cx.box({ .w = 1, .bg = t.border });
		headless::@pan_zoom(cx, self.view, { .grow = 1, .bg = t.background } ; PanZoom* v) {
			self.edit.snap = SNAP_PIXELS / v.x.scale;
			// the ruler and the tracks take no room, so that the playhead starts at the top and lies over them
			cx.@div({ .flex = COLUMN, .overlay = true, .w = v.size.w, .h = v.size.h }) {
				cx.@div({ .flex = COLUMN, .h = RULER, .bg = t.surface }, cx.on_pointer(&TimelineView.use_ruler)) {
					cx.canvas({ .grow = 1 }, &draw_time_ruler, (TimeRuler) { v.x, self.edit.frame });
					cx.box({ .h = 1, .bg = t.border });
				};
				cx.@div({ .grow = 1, .flex = COLUMN }, cx.on_pointer(&TimelineView.use_pointer)) {
					tracks_area(self, cx, v);
				};
			};
			Style playhead = {
				.overlay = true,
				.x = (float)v.x.to_view(self.edit.playhead) - 1,
				.w = 2,
				.h = v.size.h,
				.bg = t.primary,
			};
			cx.box(playhead);
		};
	};
}
