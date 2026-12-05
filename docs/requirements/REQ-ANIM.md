# ANIM requirements (Animation)

## REQ-ANIM-001: Frame time and continuous drawing while animating

| Item | Value |
|------|-------|
| ID | REQ-ANIM-001 |
| Priority | Must |
| Stage | v0.3 |
| Status | Draft |

### Description

- Animations get the frame time, and frames keep being drawn only while an animation runs
- `cx.animate(&tween)` reads a value at `App.time`, taken once per frame, and renders the entity again while it moves
- `cx.tween(target, duration)` and `cx.spring(target)` need no field: the App keeps the motion of each call site and starts it when the target changes (ADR-0018)

### Acceptance criteria

- [x] After an animation ends the frame counter stops
- [x] `cx.tween` and `cx.spring` move toward a changed target, and their state is dropped when the entity renders without the call or is released (unit test)

### Dependencies

- REQ-CORE-005

## REQ-ANIM-002: Style transitions

| Item | Value |
|------|-------|
| ID | REQ-ANIM-002 |
| Priority | Must |
| Stage | v0.3 |
| Status | Draft |

### Description

- Transition color, size, position and opacity
- `anim::Tween{Value}` for `float`, `float[<2>]` and `Color` in entities; `Style.transition` for colors and `Style.fade`, with `.layout` for position and size; presets `transition::QUICK` and `transition::SMOOTH`

### Acceptance criteria

- [x] Interpolated values at fixed times match expected values (unit test)

### Dependencies

- REQ-ANIM-001
- REQ-STYLE-001

## REQ-ANIM-003: Easing

| Item | Value |
|------|-------|
| ID | REQ-ANIM-003 |
| Priority | Must |
| Stage | v0.3 |
| Status | Draft |

### Description

- A standard set of easing functions and cubic Bézier curves
- `ease::OUT_CUBIC` and the other quad, cubic, quart, sine, expo and back curves; `ease::bezier(x1, y1, x2, y2)` and `ease::STANDARD` (CSS `ease`)

### Acceptance criteria

- [x] Values at fixed times match expected values (unit test)

### Dependencies

- REQ-ANIM-002

## REQ-ANIM-004: Springs

| Item | Value |
|------|-------|
| ID | REQ-ANIM-004 |
| Priority | Should |
| Stage | v0.3 |
| Status | Draft |

### Description

- Physics-based spring animation
- `anim::Spring{Value}` with stiffness and damping; it keeps its speed when the target changes

### Acceptance criteria

- [x] Values at fixed times match expected values (unit test)

### Dependencies

- REQ-ANIM-001

## REQ-ANIM-005: Timelines

| Item | Value |
|------|-------|
| ID | REQ-ANIM-005 |
| Priority | Should |
| Stage | v0.3 |
| Status | Draft |

### Description

- Combine animations in sequence and in parallel, with delays and repetition
- `Timeline` with `then`, `with`, `wait`, `repeat` (`FOREVER`) and `alternate`, read with `cx.timeline(&timeline, part)`

### Acceptance criteria

- [x] Values of a combined timeline at each time match expected values (unit test)

### Dependencies

- REQ-ANIM-002

## REQ-ANIM-006: Enter and exit animations

| Item | Value |
|------|-------|
| ID | REQ-ANIM-006 |
| Priority | Should |
| Stage | v0.3 |
| Status | Draft |

### Description

- Animate elements when they are added and removed
- A `Tween{float}` from 0 to 1 and back that the view holds; the element shows while it is above 0

### Acceptance criteria

- [x] In `examples/anim` adding and removing an element runs an animation

### Dependencies

- REQ-ANIM-002

## REQ-ANIM-007: Layout animations

| Item | Value |
|------|-------|
| ID | REQ-ANIM-007 |
| Priority | Could |
| Stage | v0.3 |
| Status | Draft |

### Description

- Interpolate position and size when the layout changes
- `Style.transition` with `.layout = true`; `Style.key` keeps an element's identity when it changes place

### Acceptance criteria

- [x] Values at fixed times match expected values (unit test)

### Dependencies

- REQ-ANIM-002
- REQ-STYLE-003

## REQ-ANIM-008: Controllable time

| Item | Value |
|------|-------|
| ID | REQ-ANIM-008 |
| Priority | Must |
| Stage | v0.3 |
| Status | Draft |

### Description

- Time can be advanced from outside, to reproduce any moment in tests and debugging
- `App.set_time`

### Acceptance criteria

- [x] A headless render at a given time matches a reference image

### Dependencies

- REQ-ANIM-001
