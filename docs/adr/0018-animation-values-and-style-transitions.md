# ADR-0018: Animations are values in entities, with style transitions on top

- Status: Accepted
- Date: 2026-12-05

## Context

Element trees are rebuilt on every render and live in a per-view arena (ADR-0003), so an element has no state of its own to animate. gpui keeps animation state on the view and passes the progress to a closure (`with_animation`); CSS keeps it on the element and starts a transition when a styled value changes. cubeui has no closures (ADR-0002), but it has entities and a key per element that stays the same across renders while the tree keeps its shape (`Element.key`, used for clicks and hovering).

## Decision

- **Values in entities**: `Tween{Value}` and `Spring{Value}` are fields of an entity. `update` starts them (`tween.to(cx, target, duration, ease)`), and `render` reads the value at the frame time with `cx.animate(&tween)`. While it runs, reading it asks for another render of the entity, so frames are drawn only while something moves. Values are `float`, `float[<2>]` and `Color`
- **Values without fields**: `cx.tween(target, duration)` and `cx.spring(target)` in `render` return the moving value; the App keeps the motion for the call site of the entity (and a `key` for calls in a loop) and starts it when the target changes. A render that does not make the call drops the motion. Fields stay for motions that `update` must look at, such as an exit that ends with the row being removed
- **Easing**: `Ease` values for the usual curves (quad, cubic, quart, sine, expo, back; in, out, in-out) and cubic Bézier curves, as in CSS
- **Timelines**: a `Timeline` places animations one after another (`then`), together (`with`) or after a pause (`wait`), and repeats the whole, alternating if asked; `render` reads the progress of each part
- **Enter and exit**: a `Tween{float}` from 0 to 1 when an element is added and back to 0 when it is removed; the view shows the element while the value is above 0 and styles it by the value (height, `Style.fade`)
- **Fade**: `Style.fade` (0 opaque, 1 invisible) fades an element and its children; the zero value keeps existing styles opaque
- **Style transitions**: `Style.transition = { .duration, .ease }` makes the App remember the element's colors (hover colors included) and fade by its key, and move toward new values when they change instead of jumping. With `.layout = true` the laid-out rect moves too, which is the layout animation: position and size follow the layout over the duration. `Style.key` names an element when its place in the tree changes (lists that reorder)
- **Time**: every animation reads the App's frame time, taken once at the start of a frame; `App.set_time` fixes it, so tests and debugging reproduce any moment
- **Themes**: `App.set_theme` moves the theme colors over a short transition, and the App can follow the OS appearance, switching between a light and a dark theme when it changes
- Rejected: only style transitions, as in CSS (enter and exit, springs and timelines need state that a style cannot hold)
- Rejected: only values in entities (a hover color or a reordered list would need an animation field for every element)
- Rejected: progress callbacks per element, as in gpui (no closures in C3)

## Consequences

- An animating view renders on every frame while its animation runs; views around it do not
- A transition of a rect moves the element and its children with it, but a size transition does not lay the children out again on each frame; they take their final layout at once
- Layout transitions are opt-in: an element whose position another animation changes on every frame (below a panel that opens) would start over each frame and lag behind
- Keys come from the tree shape unless `Style.key` is set, so an element that moves to another place in the tree without a key starts over instead of moving
- A theme transition renders every view on every frame while it runs
