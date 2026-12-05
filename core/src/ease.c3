// Easing: how the progress of an animation maps to the share of the way it has moved.
module cubeui;
import std::math;

<* The shape of an easing curve; BEZIER takes the control points of its Ease. *>
enum EaseCurve {
	LINEAR,
	IN_QUAD,
	OUT_QUAD,
	IN_OUT_QUAD,
	IN_CUBIC,
	OUT_CUBIC,
	IN_OUT_CUBIC,
	IN_QUART,
	OUT_QUART,
	IN_OUT_QUART,
	IN_SINE,
	OUT_SINE,
	IN_OUT_SINE,
	IN_EXPO,
	OUT_EXPO,
	IN_OUT_EXPO,
	IN_BACK,
	OUT_BACK,
	IN_OUT_BACK,
	BEZIER,
}

<*
 An easing curve; the zero value is linear. The usual curves are constants in `ease`, others come from `ease::bezier`.
*>
struct Ease {
	EaseCurve curve;
	float x1, y1, x2, y2; // BEZIER: the two control points, as in CSS cubic-bezier()
}

<* The eased progress at `t` (clamped to 0..1): 0 at 0 and 1 at 1; BACK curves leave 0..1 in between. *>
fn float Ease.at(self, float t) {
	t = math::clamp(t, 0f, 1f);
	switch (self.curve) {
		case LINEAR: return t;
		case IN_QUAD: return power(t, 2);
		case OUT_QUAD: return 1 - power(1 - t, 2);
		case IN_OUT_QUAD: return in_out(t, 2);
		case IN_CUBIC: return power(t, 3);
		case OUT_CUBIC: return 1 - power(1 - t, 3);
		case IN_OUT_CUBIC: return in_out(t, 3);
		case IN_QUART: return power(t, 4);
		case OUT_QUART: return 1 - power(1 - t, 4);
		case IN_OUT_QUART: return in_out(t, 4);
		case IN_SINE: return 1 - math::cos(t * (float)math::PI / 2);
		case OUT_SINE: return math::sin(t * (float)math::PI / 2);
		case IN_OUT_SINE: return (1 - math::cos(t * (float)math::PI)) / 2;
		case IN_EXPO: return t == 0 ? 0 : math::pow(2f, 10 * t - 10);
		case OUT_EXPO: return t == 1 ? 1 : 1 - math::pow(2f, -10 * t);
		case IN_OUT_EXPO:
			if (t == 0 || t == 1) return t;
			return t < 0.5f ? math::pow(2f, 20 * t - 10) / 2 : (2 - math::pow(2f, -20 * t + 10)) / 2;
		case IN_BACK: return BACK_OUT * power(t, 3) - BACK * power(t, 2);
		case OUT_BACK: return 1 + BACK_OUT * power(t - 1, 3) + BACK * power(t - 1, 2);
		case IN_OUT_BACK:
			float c = BACK * 1.525f;
			if (t < 0.5f) return power(2 * t, 2) * ((c + 1) * 2 * t - c) / 2;
			return (power(2 * t - 2, 2) * ((c + 1) * (2 * t - 2) + c) + 2) / 2;
		case BEZIER: return bezier_at(self, t);
	}
}

const float BACK @private = 1.70158f; // how far BACK curves overshoot, as in the common easing tables
const float BACK_OUT @private = BACK + 1;

fn float power(float x, int n) @private {
	float r = 1;
	for (int i = 0; i < n; i++) r *= x;
	return r;
}

// The in-out curve of power `n`: the in curve to the middle, then the out curve.
fn float in_out(float t, int n) @private {
	return t < 0.5f ? power(2, n - 1) * power(t, n) : 1 - power(-2 * t + 2, n) / 2;
}

// The y of the curve where its x is `x`; x grows with the parameter when both x controls are in 0..1, as in CSS.
fn float bezier_at(Ease e, float x) @private {
	float low = 0;
	float high = 1;
	float s = x;
	for (int i = 0; i < 24; i++) {
		if (bezier(e.x1, e.x2, s) < x) {
			low = s;
		} else {
			high = s;
		}
		s = (low + high) / 2;
	}
	return bezier(e.y1, e.y2, s);
}

// One coordinate of a cubic Bézier curve from 0 to 1 with control coordinates `a` and `b`, at parameter `s`.
fn float bezier(float a, float b, float s) @private {
	float r = 1 - s;
	return 3 * a * r * r * s + 3 * b * r * s * s + s * s * s;
}

module cubeui::ease;
import cubeui;

<* Constant speed. *>
const Ease LINEAR = { .curve = EaseCurve.LINEAR };
<* Starts slow, quadratic. *>
const Ease IN_QUAD = { .curve = EaseCurve.IN_QUAD };
<* Ends slow, quadratic. *>
const Ease OUT_QUAD = { .curve = EaseCurve.OUT_QUAD };
<* Starts and ends slow, quadratic. *>
const Ease IN_OUT_QUAD = { .curve = EaseCurve.IN_OUT_QUAD };
<* Starts slow, cubic. *>
const Ease IN_CUBIC = { .curve = EaseCurve.IN_CUBIC };
<* Ends slow, cubic; a good default for things that appear or move into place. *>
const Ease OUT_CUBIC = { .curve = EaseCurve.OUT_CUBIC };
<* Starts and ends slow, cubic. *>
const Ease IN_OUT_CUBIC = { .curve = EaseCurve.IN_OUT_CUBIC };
<* Starts slow, quartic. *>
const Ease IN_QUART = { .curve = EaseCurve.IN_QUART };
<* Ends slow, quartic. *>
const Ease OUT_QUART = { .curve = EaseCurve.OUT_QUART };
<* Starts and ends slow, quartic. *>
const Ease IN_OUT_QUART = { .curve = EaseCurve.IN_OUT_QUART };
<* Starts slow, along a sine. *>
const Ease IN_SINE = { .curve = EaseCurve.IN_SINE };
<* Ends slow, along a sine. *>
const Ease OUT_SINE = { .curve = EaseCurve.OUT_SINE };
<* Starts and ends slow, along a sine. *>
const Ease IN_OUT_SINE = { .curve = EaseCurve.IN_OUT_SINE };
<* Starts very slow, exponential. *>
const Ease IN_EXPO = { .curve = EaseCurve.IN_EXPO };
<* Ends very slow, exponential. *>
const Ease OUT_EXPO = { .curve = EaseCurve.OUT_EXPO };
<* Starts and ends very slow, exponential. *>
const Ease IN_OUT_EXPO = { .curve = EaseCurve.IN_OUT_EXPO };
<* Pulls back below 0 before it starts. *>
const Ease IN_BACK = { .curve = EaseCurve.IN_BACK };
<* Overshoots past 1 before it settles. *>
const Ease OUT_BACK = { .curve = EaseCurve.OUT_BACK };
<* Pulls back at the start and overshoots at the end. *>
const Ease IN_OUT_BACK = { .curve = EaseCurve.IN_OUT_BACK };
<* CSS `ease`: cubic-bezier(0.25, 0.1, 0.25, 1). *>
const Ease STANDARD = { .curve = EaseCurve.BEZIER, .x1 = 0.25, .y1 = 0.1, .x2 = 0.25, .y2 = 1 };

<*
 A cubic Bézier curve from (0, 0) to (1, 1) with control points (x1, y1) and (x2, y2), as CSS cubic-bezier().
 @require x1 >= 0 && x1 <= 1 && x2 >= 0 && x2 <= 1 : "the x of a control point is in 0..1"
*>
fn Ease bezier(float x1, float y1, float x2, float y2) {
	return { .curve = EaseCurve.BEZIER, .x1 = x1, .y1 = y1, .x2 = x2, .y2 = y2 };
}
