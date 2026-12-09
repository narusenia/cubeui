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

enum MotionMsg {
	TICK,
}

struct Motion {
	entity::Handle{kit::CurveEditor} editor;
	entity::Handle{kit::TimelineView} timeline;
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

fn Motion new_motion(App* app) => { .editor = new_curves(app), .timeline = new_timeline(app) };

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

// Show the motion at `time`: on the timeline's playhead, and on the curve editor's in the time of the first clip
// that shows then.
fn void Motion.go_to(&self, Cx* cx, double time) {
	self.time = time;
	self.started = cx.now() - (Duration)(long)(time * (double)time::SEC);
	kit::TimelineView* tl = self.timeline.get(cx)!!;
	tl.edit.playhead = time;
	self.timeline.notify(cx);
	kit::CurveEditor* editor = self.editor.get(cx)!!;
	editor.has_playhead = false;
	foreach (&track : tl.edit.tracks) {
		if (try clip = showing(track, time)) {
			editor.has_playhead = true;
			editor.playhead = time - clip.start;
			break;
		}
	}
	self.editor.notify(cx);
}

fn void Motion.update(&self, Cx* cx, MotionMsg msg) {
	double t = (cx.now() - self.started).to_sec();
	self.go_to(cx, t - math::floor(t / LENGTH) * LENGTH);
}

fn void Motion.seek(&self, Cx* cx) => self.go_to(cx, self.timeline.peek(cx)!!.edit.playhead);

fn void Motion.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	self.timeline.on_seek(cx, cx.handler(&Motion.seek));
	// `get` renders this again when the curves or the clips change
	kit::CurveEdit* curves = &self.editor.get(cx)!!.edit;
	kit::TimelineEdit* clips = &self.timeline.get(cx)!!.edit;

	cx.@div({ .flex = COLUMN, .grow = 1, .gap = t.space * 3, .p = t.space * 4, .bg = t.background }) {
		cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
			kit::button(cx, self.playing ? "Pause" : "Play", cx.on_click(&Motion.play), PRIMARY);
			kit::button(cx, "Rewind", cx.on_click(&Motion.rewind), GHOST);
			cx.text(kit::headless::timecode(self.time, FPS), { .color = t.muted, .nowrap = true });
		};
		cx.@div({ .flex = ROW, .gap = t.space * 3, .h = STAGE_H }) {
			Style stage = { .w = STAGE_W, .h = STAGE_H, .bg = t.surface, .rounded = 8, .clip = true };
			cx.@div(stage) {
				foreach (&track : clips.tracks) {
					if (try clip = showing(track, self.time)) {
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
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "motion", .width = 1040, .height = 640 }, new_motion(&app))) return 1;
	app.run();
	return 0;
}
