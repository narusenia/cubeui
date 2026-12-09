// A ball bouncing across a stage, its x and its height drawn as curves to edit while it plays.
module motion;
import qbui, qbui::kit, qbui::entity, std::math, std::time;

const double LENGTH = 4; // seconds the motion loops over
const double FPS = 30;
const Duration TICK = qbui::ms(16);
const float STAGE_W = 600;
const float STAGE_H = 220;
const float BALL = 36;

enum MotionMsg {
	TICK,
}

struct Motion {
	entity::Handle{kit::CurveEditor} editor;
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

fn Motion new_motion(App* app) {
	kit::PanZoom view = kit::pan_zoom(130, min_scale: 10, max_scale: 4000, flip_y: true);
	view.x.offset = -0.3;
	view.y.scale = 0.42;
	view.y.min_scale = 0.01;
	view.y.offset = 600;
	kit::CurveEditor editor = kit::curve_editor(entity::create(app, view), frame: 1.0 / FPS, value_step: 1);
	editor.edit.add(
		"x",
		qbui::rgb(0xe5484d),
		kit::headless::keyframe(0, 0, ease: 1),
		kit::headless::keyframe(LENGTH, STAGE_W - BALL, ease: 1)
	);
	editor.edit.add(
		"height",
		qbui::rgb(0x3e93de),
		kit::headless::keyframe(0, 170, ease: 0.25),
		touch_down(0.7, 110),
		kit::headless::keyframe(1.35, 110, ease: 0.22),
		touch_down(2.0, 90),
		kit::headless::keyframe(2.5, 55, ease: 0.16),
		touch_down(3.0, 60),
		kit::headless::keyframe(3.3, 18, ease: 0.1),
		touch_down(3.6, 30),
		kit::headless::keyframe(LENGTH, 0)
	);
	editor.has_playhead = true;
	return { .editor = entity::create(app, editor) };
}

<* Where the ball is at `time`: its x and its height above the floor, in pixels. *>
fn double[2] ball_at(kit::CurveEdit* edit, double time) {
	return { edit.curves[0].value_at(time), edit.curves[1].value_at(time) };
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

fn void Motion.rewind(&self, Cx* cx) {
	self.time = 0;
	self.started = cx.now();
	self.show_time(cx);
}

fn void Motion.show_time(&self, Cx* cx) {
	kit::CurveEditor* editor = self.editor.get(cx)!!;
	editor.playhead = self.time;
	self.editor.notify(cx);
}

fn void Motion.update(&self, Cx* cx, MotionMsg msg) {
	double t = (cx.now() - self.started).to_sec();
	self.time = t - math::floor(t / LENGTH) * LENGTH;
	self.show_time(cx);
}

fn void Motion.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	// `get` renders this again when the editor changes the curves
	double[2] at = ball_at(&self.editor.get(cx)!!.edit, self.time);

	cx.@div({ .flex = COLUMN, .grow = 1, .gap = t.space * 3, .p = t.space * 4, .bg = t.background }) {
		cx.@div({ .flex = ROW, .gap = t.space * 2, .align = CENTER }) {
			kit::button(cx, self.playing ? "Pause" : "Play", cx.on_click(&Motion.play), PRIMARY);
			kit::button(cx, "Rewind", cx.on_click(&Motion.rewind), GHOST);
			cx.textf(
				"%.2f s, frame %d",
				self.time,
				(int)math::round(self.time * FPS),
				style: { .color = t.muted, .nowrap = true }
			);
		};
		Style stage = { .w = STAGE_W, .h = STAGE_H, .bg = t.surface, .rounded = 8, .clip = true };
		cx.@div(stage) {
			Style ball = {
				.overlay = true,
				.x = (float)at[0],
				.y = STAGE_H - BALL - (float)at[1],
				.w = BALL,
				.h = BALL,
				.rounded = BALL / 2,
				.bg = t.primary,
			};
			cx.box(ball);
		};
		cx.text(
			"Drag keys and handles, Alt on a handle breaks it; double click adds a key, Delete removes it. "
				"The wheel zooms, a middle drag or Space and a drag pans.",
			{ .color = t.muted, .font_size = t.font_size.sm }
		);
		cx.view(self.editor);
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	if (catch app.open_window({ .title = "motion", .width = 760, .height = 680 }, new_motion(&app))) return 1;
	app.run();
	return 0;
}
