// Balls bouncing across a stage: each is a layer, a clip on a timeline, and all bounce along the curves of a curve
// editor, from the start of their clip.
module motion;
import qbui, qbui::kit, qbui::entity, std::math, std::time;

const double LENGTH = 8; // seconds the motion loops over
const double BOUNCE = 4; // seconds the curves run
const double FPS = 30;
const Duration TICK = qbui::ms(16);
const float STAGE_W = 480;
const float STAGE_H = 240;
const float BALL = 36;
const int LAYERS = 3; // the tracks of balls; an audio track follows them
const int RATE = 8000; // the audio's samples a second

enum MotionMsg {
	TICK,
}

struct Motion {
	entity::Handle{kit::CurveEditor} editor;
	entity::Handle{kit::TimelineView} timeline;
	entity::Handle{kit::PropertyInspector} props;
	entity::Handle{kit::ColorPicker} picker;
	entity::Handle{kit::GradientEditor} backdrop;
	float[] thuds; // the audio clip's samples: a thud each time the red ball lands
	kit::LevelMeter meter;
	bool playing;
	double time; // seconds into the motion
	Duration started; // when the motion would have been at 0, while it plays
	TimerId timer;
}

// A key where the ball touches the floor: its handles break and point up, for a sharp bounce.
fn kit::Keyframe touch_down(double time, double steep) {
	kit::Keyframe k = kit::headless::keyframe(time, 0);
	k.broken = true;
	k.in_time = -0.12;
	k.in_value = steep;
	k.out_time = 0.12;
	k.out_value = steep;
	return k;
}

fn entity::Handle{kit::CurveEditor} new_curves(App* app) {
	kit::PanZoom view = kit::pan_zoom(70, min_scale: 10, max_scale: 4000, flip_y: true);
	view.x.offset = -0.3;
	view.y.scale = 0.36; // the heights and the x of the stage, 0 to 480, with room below the floor
	view.y.min_scale = 0.01;
	view.y.offset = 530;
	kit::CurveEditor editor = kit::curve_editor(entity::create(app, view), frame: 1.0 / FPS, value_step: 1);
	editor.edit.add(
		"x",
		qbui::rgb(0xe5484d),
		kit::headless::keyframe(0, 0, ease: 1),
		kit::headless::keyframe(BOUNCE, STAGE_W - BALL, ease: 1)
	);
	editor.edit.add(
		"height",
		qbui::rgb(0x3e93de),
		kit::headless::keyframe(0, 190, ease: 0.25),
		touch_down(0.7, 110),
		kit::headless::keyframe(1.35, 120, ease: 0.22),
		touch_down(2.0, 90),
		kit::headless::keyframe(2.5, 60, ease: 0.16),
		touch_down(3.0, 60),
		kit::headless::keyframe(3.3, 20, ease: 0.1),
		touch_down(3.6, 30),
		kit::headless::keyframe(BOUNCE, 0)
	);
	return entity::create(app, editor);
}

fn entity::Handle{kit::TimelineView} new_timeline(App* app) {
	kit::PanZoom view = kit::pan_zoom(60, min_scale: 5, max_scale: 2000, zoom_y: false);
	view.x.offset = -0.2;
	kit::TimelineView tl = kit::timeline_view(entity::create(app, view), frame: 1.0 / FPS);
	tl.edit.add("Red ball", { .start = 0, .end = BOUNCE, .name = "red", .color = qbui::rgb(0xe5484d) });
	tl.edit.add("Blue ball", { .start = 1.5, .end = 1.5 + BOUNCE, .name = "blue", .color = qbui::rgb(0x3e93de) });
	tl.edit.add("Green ball", { .start = 3.5, .end = 3.5 + BOUNCE, .name = "green", .color = qbui::rgb(0x30a46c) });
	return entity::create(app, tl);
}

// A decaying low tone at each time the ball lands in `landings`, BOUNCE seconds long.
fn float[] thuds(double[] landings) {
	float[] out = mem::new_array(float, (sz)(BOUNCE * RATE));
	foreach (land : landings) {
		for (sz i = (sz)(land * RATE); i < out.len && i < (sz)((land + 0.35) * RATE); i++) {
			double t = i / (double)RATE - land;
			out[i] += (float)(math::sin(t * 2 * math::PI * 70) * math::exp(-t * 14) * 0.9);
		}
	}
	return out;
}

fn Motion new_motion(App* app) {
	Motion m = { .editor = new_curves(app), .timeline = new_timeline(app) };
	m.thuds = thuds({ 0.7, 2.0, 3.0, 3.6 });
	kit::TimelineView* tl = m.timeline.get(app)!!;
	tl.edit.add(
		"Audio",
		{
			.start = 0,
			.end = BOUNCE,
			.name = "thuds",
			.color = qbui::rgb(0x8e4ec6),
			.samples = m.thuds,
			.sample_rate = RATE
		}
	);
	m.props = entity::create(app, kit::property_inspector(90));
	m.picker = entity::create(app, kit::color_picker(app, tl.edit.tracks[0].clips[0].color, size: 130));
	Gradient sky = qbui::linear_gradient(0, { { qbui::rgb(0x1c2333), 0 }, { qbui::rgb(0x3a4a6b), 1 } });
	m.backdrop = entity::create(app, kit::gradient_editor(sky, width: 150));
	m.meter = kit::headless::level_meter();
	return m;
}

fn void Motion.free(&self) => mem::free(self.thuds.ptr);

<* The track of the layer the inspector shows: the first with a selected clip, else the first. *>
fn int Motion.layer(&self, kit::TimelineEdit* clips) {
	for (int i = 0; i < LAYERS && i < clips.tracks.len(); i++) {
		foreach (&c : clips.tracks[i].clips) if (c.selected) return i;
	}
	return 0;
}

<* The level of the audio at `time`, in dBFS: the loudest sample in the 50 ms before it, or the meter's floor. *>
fn float Motion.audio_level(&self, kit::TimelineEdit* clips, double time) {
	kit::Track* audio = &clips.tracks[LAYERS];
	if (try clip = showing(audio, time)) {
		sz end = math::min((sz)((time - clip.start) * RATE), self.thuds.len);
		sz begin = end > RATE / 20 ? end - RATE / 20 : 0;
		float loudest = 0;
		for (sz i = begin; i < end; i++) loudest = math::max(loudest, math::abs(self.thuds[i]));
		if (loudest > 0) return (float)(20 * math::log10((double)loudest));
	}
	return self.meter.floor;
}

<* The key of `curve` at `time`, within half a frame. *>
fn sz? key_at(kit::Curve* curve, double time) {
	foreach (i, &k : curve.keys) if (math::abs(k.time - time) < 0.5 / FPS) return i;
	return NOT_FOUND~;
}

<* Add a key to curve `curve` at the inspected layer's time, or delete the one there. *>
fn void Motion.toggle_key(&self, Cx* cx, int curve) {
	kit::TimelineEdit* clips = &self.timeline.peek(cx)!!.edit;
	kit::TimelineClip*? clip = showing(&clips.tracks[self.layer(clips)], self.time);
	if (catch clip) return;
	kit::CurveEdit* edit = &self.editor.get(cx)!!.edit;
	double local = self.time - clip.start;
	if (try i = key_at(&edit.curves[curve], local)) {
		edit.curves[curve].keys.remove_at(i);
	} else {
		(void)edit.add_key(curve, local);
	}
	self.editor.notify(cx);
}

<* Color the inspected layer's clip, and so its ball, as the picker says. *>
fn void Motion.recolor(&self, Cx* cx) {
	kit::TimelineEdit* clips = &self.timeline.get(cx)!!.edit;
	clips.tracks[self.layer(clips)].clips[0].color = self.picker.peek(cx)!!.color();
	self.timeline.notify(cx);
}

<* Show the newly inspected layer's color in the picker when the selection changes. *>
fn void Motion.clips_changed(&self, Cx* cx) {
	kit::TimelineEdit* clips = &self.timeline.peek(cx)!!.edit;
	self.picker.peek(cx)!!.set(cx.app, clips.tracks[self.layer(clips)].clips[0].color);
	self.picker.notify(cx);
}

<* Where a ball is `time` seconds into its clip: its x and its height above the floor, in pixels. *>
fn double[2] ball_at(kit::CurveEdit* edit, double time) {
	return { edit.curves[0].value_at(time), edit.curves[1].value_at(time) };
}

<* The clip of track `track` that shows at `time`, unless the track is muted. *>
fn kit::TimelineClip*? showing(kit::Track* track, double time) {
	if (track.muted) return NOT_FOUND~;
	sz[2] at = track.visible(time, time + 1e-9);
	if (at[0] == at[1]) return NOT_FOUND~;
	return &track.clips[at[0]];
}

fn void Motion.play(&self, Cx* cx) {
	self.playing = !self.playing;
	if (!self.playing) {
		cx.cancel_timer(self.timer);
		return;
	}
	self.started = cx.now() - (Duration)(long)(self.time * (double)time::SEC);
	self.timer = entity::current{Motion}(cx).send_every(cx, TICK, MotionMsg.TICK);
}

fn void Motion.rewind(&self, Cx* cx) => self.go_to(cx, 0);

// Show the motion at `time`: on the timeline's playhead, on the curve editor's in the time of the inspected layer's
// clip, or else the first that shows then, and on the meter.
fn void Motion.go_to(&self, Cx* cx, double time) {
	self.time = time;
	self.started = cx.now() - (Duration)(long)(time * (double)time::SEC);
	kit::TimelineView* tl = self.timeline.get(cx)!!;
	tl.edit.playhead = time;
	self.timeline.notify(cx);
	kit::CurveEditor* editor = self.editor.get(cx)!!;
	editor.has_playhead = false;
	int first = self.layer(&tl.edit);
	for (int n = 0; n < LAYERS; n++) {
		int i = (first + n) % LAYERS;
		if (try clip = showing(&tl.edit.tracks[i], time)) {
			editor.has_playhead = true;
			editor.playhead = time - clip.start;
			break;
		}
	}
	self.editor.notify(cx);
	self.meter.feed(self.audio_level(&tl.edit, time), cx.now());
}

fn void Motion.update(&self, Cx* cx, MotionMsg msg) {
	double t = (cx.now() - self.started).to_sec();
	self.go_to(cx, t - math::floor(t / LENGTH) * LENGTH);
}

fn void Motion.seek(&self, Cx* cx) => self.go_to(cx, self.timeline.peek(cx)!!.edit.playhead);

// The inspector of the layer of track `layer`: its color, its curves' keys at the current time, and the stage's
// backdrop.
fn void Motion.inspector(&self, Cx* cx, kit::TimelineEdit* clips, kit::CurveEdit* curves, int layer) {
	Theme* t = cx.theme();
	kit::TimelineClip*? clip = showing(&clips.tracks[layer], self.time);
	double start = clips.tracks[layer].clips[0].start;
	if (try c = clip) start = c.start;
	double local = self.time - start;
	kit::@property_inspector(cx, self.props, { .w = 300, .gap = t.space * 2 }) {
		cx.text(clips.tracks[layer].name, { .font_size = t.font_size.lg, .nowrap = true });
		kit::@property_group(cx, self.props, 0, "Motion") {
			foreach (int i, name : (String[2]) { "X", "Height" }) {
				kit::KeyState key = @ok(clip) ? (@ok(key_at(&curves.curves[i], local)) ? ON : OFF) : NONE;
				kit::@property_row(cx, self.props, name, key, cx.on_click(&Motion.toggle_key, i)) {
					cx.textf("%.0f px", curves.curves[i].value_at(local), style: { .nowrap = true });
				};
			}
		};
		kit::@property_group(cx, self.props, 1, "Color") {
			cx.view(self.picker);
		};
		kit::@property_group(cx, self.props, 2, "Stage") {
			kit::@property_row(cx, self.props, "Backdrop") {
				cx.view(self.backdrop);
			};
		};
	};
}

fn void Motion.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	self.timeline.on_seek(cx, cx.handler(&Motion.seek));
	self.timeline.on_change(cx, cx.handler(&Motion.clips_changed));
	self.picker.on_change(cx, cx.handler(&Motion.recolor));
	// `get` renders this again when the curves, the clips or the backdrop change
	kit::CurveEdit* curves = &self.editor.get(cx)!!.edit;
	kit::TimelineEdit* clips = &self.timeline.get(cx)!!.edit;
	Gradient backdrop = self.backdrop.get(cx)!!.gradient;

	cx.@div({ .flex = ROW, .grow = 1, .gap = t.space * 4, .p = t.space * 4, .bg = t.background }) {
		cx.@div({ .flex = COLUMN, .grow = 1, .gap = t.space * 3 }) {
			cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
				kit::button(cx, self.playing ? "Pause" : "Play", cx.on_click(&Motion.play), PRIMARY);
				kit::button(cx, "Rewind", cx.on_click(&Motion.rewind), GHOST);
				cx.text(kit::headless::timecode(self.time, FPS), { .color = t.muted, .nowrap = true });
			};
			cx.@div({ .flex = ROW, .gap = t.space * 3, .h = STAGE_H }) {
				Style stage = { .w = STAGE_W, .h = STAGE_H, .bg_gradient = backdrop, .rounded = 8, .clip = true };
				cx.@div(stage) {
					for (int i = 0; i < LAYERS; i++) {
						if (try clip = showing(&clips.tracks[i], self.time)) {
							double[2] at = ball_at(curves, self.time - clip.start);
							Style ball = {
								.overlay = true,
								.x = (float)at[0],
								.y = STAGE_H - BALL - (float)at[1],
								.w = BALL,
								.h = BALL,
								.rounded = BALL / 2,
								.bg = clip.color,
							};
							cx.box(ball);
						}
					}
				};
				kit::level_meter_view(cx, self.meter, { .w = 8, .h = STAGE_H });
				cx.view(self.editor);
			};
			cx.text(
				"Curves: drag keys and handles, Alt on a handle breaks it, double click adds a key, Delete removes it. "
					"Timeline: drag clips or their ends, click the ruler or press Left and Right to move the playhead. "
					"The wheel zooms, a middle drag or Space and a drag pans.",
				{ .color = t.muted, .font_size = t.font_size.sm }
			);
			cx.@div({ .flex = COLUMN, .grow = 1 }) {
				cx.view(self.timeline);
			};
		};
		self.inspector(cx, clips, curves, self.layer(clips));
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "motion", .width = 1360, .height = 720 }, new_motion(&app))) return 1;
	app.run();
	return 0;
}
