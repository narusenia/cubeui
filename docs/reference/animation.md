# Animation

cubeui draws frames only while something moves. There are three ways to animate, from the simplest:

| Way | Use it for |
|---|---|
| [`cx.tween` and `cx.spring`](#cxtween-and-cxspring) | A value in `render` that should move to its new target instead of jumping |
| [Style transitions](#style-transitions) | Colors, fade and positions of elements, hover colors included, without any code in handlers |
| [Tweens and springs in fields](#tweens-and-springs-in-fields), [timelines](#timelines) | Motions that handlers start and look at, such as an exit that ends with the element being removed, or a staged sequence |

All of them read the App's **frame time**, taken once at the start of each frame, so everything moves in step and tests can fix the time (see [Testing](app.md#testing-without-a-window)).

Durations are `Duration` values (microseconds). Write them with `cubeui::ms(250)`; it works in `const` declarations too.

## cx.tween and cx.spring

Call them in `render` with the value you want to show. When the value changes, they move to it instead of jumping:

```c3
fn void Panel.render(&self, Cx* cx) {
	float open = cx.tween(self.open ? 1f : 0f, cubeui::ms(300));
	cx.@div({ .h = 200 * open, .fade = 1 - open, .clip = true }) { ... };

	float x = cx.spring(self.right ? 300f : 0f); // overshoots a little, then settles
	cx.box({ .w = 24, .h = 24, .x = x, .bg = cx.theme().primary });
}
```

```c3
macro Cx.tween(&self, target, Duration duration, Ease ease = ease::OUT_CUBIC, ulong key = 0)
macro Cx.spring(&self, target, float stiffness = 0, float damping = 0, ulong key = 0)
```

- `target` is a `float`, a `float[<2>]` or a `Color`; the result has the same type. Write float literals as `1f`, not `1`.
- `tween` moves over `duration` along `ease`. `spring` moves like a weight on a spring and keeps its speed when the target changes in the middle; stiffness 0 and damping 0 take the defaults (170 and 26).
- The first call shows the target at once. The entity renders again on every frame while the value moves.
- The App keeps the motion for this entity and this source line. Calls that share a line (in a loop, in a helper called twice) are told apart by their order; when the order can change, as in a list that is reordered or filtered, give each a `key`: `cx.tween(item.open ? 1f : 0f, cubeui::ms(200), key: (ulong)item.id)`. Keys are `ulong`, and C3 does not turn an `int` into one by itself.
- When the entity renders without making the call (the code took another branch), the motion is dropped; the next call starts from its target again.

## Style transitions

Give an element a `transition`, and its colors and fade move to new values instead of jumping, hover and pressed colors included:

```c3
cx.@div({
	.bg = self.active ? t.primary : t.surface,
	.hover = { .bg = t.border },
	.transition = transition::QUICK,
}) { ... };
```

```c3
struct Transition {
	Duration duration; // 0 = no transition
	Ease ease;
	bool layout;       // also move the position and size
}
```

| Preset | Value |
|---|---|
| `transition::QUICK` | 150 ms, `OUT_QUAD`: hover colors and small changes |
| `transition::SMOOTH` | 250 ms, `OUT_CUBIC`: larger changes |

Write your own as a literal, or start from a preset: `{ ...transition::SMOOTH, .layout = true }`.

### Moving positions and sizes

With `.layout = true`, the element's laid-out position and size move too: rows that are reordered slide to their new places, a box that gets wider grows. Its children move with it.

```c3
foreach (item : self.items) {
	cx.@div({ .key = (ulong)item.id, .h = 32, .transition = { ...transition::SMOOTH, .layout = true } }) {
		cx.text(item.name);
	};
}
```

- Give list rows a `key` (their item id), so cubeui follows a row when it changes place. Without a key, an element is recognised by its source line and place among its siblings, and one that changes place starts over.
- Layout transitions are off by default: an element below a panel that opens with an animation would lag behind the panel on every frame.
- A size transition does not lay the children out again on each frame; they take their final layout at once.

## Fade

`.fade` is 0 for opaque and 1 for invisible. It multiplies down the tree: a child at 0.5 inside a parent at 0.5 shows at a quarter. Combine it with a tween for things that appear:

```c3
float shown = cx.tween(self.visible ? 1f : 0f, cubeui::ms(200));
if (shown > 0) cx.@div({ .fade = 1 - shown }) { ... };
```

## Tweens and springs in fields

When a handler must start a motion, or look at it later, keep it in a field. `anim::Tween{Value}` and `anim::Spring{Value}` hold a `float`, `float[<2>]` or `Color`.

```c3
struct Item {
	int id;
	anim::Tween{float} life; // 0 = gone, 1 = fully shown
	bool leaving;
}

fn void List.add(&self, Cx* cx) {
	Item* item = &self.items[self.count++];
	*item = { .id = ++self.next_id };
	item.life.to(cx, 1f, cubeui::ms(250));            // grows in from 0
}

fn void List.remove(&self, Cx* cx, int i) {
	self.items[i].leaving = true;
	self.items[i].life.to(cx, 0f, cubeui::ms(250), ease::IN_CUBIC);
}

fn void List.render(&self, Cx* cx) {
	for (int i = 0; i < self.count; i++) {
		float life = cx.animate(&self.items[i].life); // renders again while it moves
		if (life <= 0) continue;
		cx.@div({ .h = 32 * life, .fade = 1 - life, .key = (ulong)self.items[i].id }) { ... };
	}
}
```

Drop an item once `leaving` is set and `!item.life.running(cx.app.time)`.

| Call | What it does |
|---|---|
| `tween.to(ctx, target, duration, ease = ease::OUT_CUBIC)` | Moves from the value shown now to `target` |
| `tween.set(value)` | Jumps to `value` and rests there |
| `spring.to(ctx, target)` | Pulls toward `target`, keeping the current speed |
| `spring.set(value)` | Jumps to `value` and rests there |
| `spring.stiffness`, `spring.damping` | Fields; 0 takes `SPRING_STIFFNESS` (170) and `SPRING_DAMPING` (26) |
| `cx.animate(&tween)` | The value now; renders the entity again while it moves |
| `x.at(now)`, `x.running(now)` | The value and whether it moves at a time, for code outside `render` |

`to` called with a `Cx` renders the entity again; with the App it does not.

## Timelines

A `Timeline` plays several parts as one: one after another, together, with pauses, repeated, back and forth.

```c3
Timeline pulse = { .repeat = cubeui::FOREVER, .alternate = true };
uint a = pulse.then(cubeui::ms(400), ease::IN_OUT_SINE); // starts at 0
pulse.wait(cubeui::ms(150));
uint b = pulse.with(cubeui::ms(400), ease::IN_OUT_SINE); // starts 150 ms after a
pulse.play(&app);

// in render: the eased progress of each part, 0 to 1
float pa = cx.timeline(&self.pulse, a);
```

| Call or field | Meaning |
|---|---|
| `then(duration, ease)` | A part that starts when every part before it has ended |
| `with(duration, ease)` | A part that starts with the part added last |
| `wait(pause)` | The next part added starts `pause` later |
| `repeat` | More passes after the first; `FOREVER` until `stop` |
| `alternate` | Every other pass runs backward |
| `play(ctx)`, `stop()` | Start from the beginning at the frame time; stop where it is (every part reads 0 until `play`) |
| `cx.timeline(&tl, part)` | The progress of a part; renders again while it plays |

A timeline holds at most `TIMELINE_PARTS` (16) parts. A timeline that repeats forever keeps frames coming until it is stopped.

## Easing

An `Ease` maps the progress of a motion (0 to 1) to how far the value has gone. The constants are in `cubeui::ease`:

| Family | In (starts slow) | Out (ends slow) | In-out |
|---|---|---|---|
| Quadratic | `IN_QUAD` | `OUT_QUAD` | `IN_OUT_QUAD` |
| Cubic | `IN_CUBIC` | `OUT_CUBIC` | `IN_OUT_CUBIC` |
| Quartic | `IN_QUART` | `OUT_QUART` | `IN_OUT_QUART` |
| Sine | `IN_SINE` | `OUT_SINE` | `IN_OUT_SINE` |
| Exponential | `IN_EXPO` | `OUT_EXPO` | `IN_OUT_EXPO` |
| Back (overshoots) | `IN_BACK` | `OUT_BACK` | `IN_OUT_BACK` |

`ease::LINEAR` moves at a constant speed (and is the zero value of `Ease`). `ease::STANDARD` is CSS `ease`. `ease::bezier(x1, y1, x2, y2)` makes any CSS `cubic-bezier()` curve.

`OUT_CUBIC` is a good default for things that appear or move into place; `IN_CUBIC` for things that leave.
