// Signals: one value that views read like an entity, rendering again when it is set.
module qbui::signals <Type>;
import qbui, qbui::entity, std::core::mem;

<*
 One value, held by a small entity of its own, that views read with `get` and render again when it is set to a
 different value. Make one with `qbui::signal(ctx, value)`; one made in a Cx is released with its entity.
*>
struct Signal {
	uint index;
	uint generation; // 0 is never live: a zero Signal is not made
}

<* The entity that holds a signal's value. *>
struct SignalCell {
	Type value;
}

<* Make a signal holding `value`, released with the entity of `ctx` when it is a Cx, else with the App. *>
macro Signal make(ctx, Type value) {
	entity::Handle{SignalCell} h = entity::create{SignalCell}(ctx, { value });
	$if $defined(ctx.entity):
		qbui::app_of(ctx).entities.own(h.index, ctx.entity);
	$endif
	return { h.index, h.generation };
}

fn entity::Handle{SignalCell} Signal.cell(self) @inline => { self.index, self.generation };

<*
 The value. Read in a render, the view renders again when the signal is set to a different value. Reading a signal
 that was released, with the entity that made it, stops the program. `ctx` is the App or a Cx.
*>
macro Type Signal.get(self, ctx) => self.cell().get(ctx)!!.value;

<* The value, as `get` gives it, without rendering the view again when it changes. `ctx` is the App or a Cx. *>
macro Type Signal.peek(self, ctx) => self.cell().peek(ctx)!!.value;

<*
 Set the value; the views that read it render again on the next frame, once however many times it is set before.
 Setting the value it has already does nothing. `ctx` is the App or a Cx.
*>
macro void Signal.set(self, ctx, Type value) {
	SignalCell* cell = self.cell().peek(ctx)!!;
	if (same(cell.value, value)) return;
	cell.value = value;
	self.cell().notify(ctx);
}

<*
 Render the views that read the signal again, as `set` does, after what its value points to changed in place, such as
 the numbers of a slice it holds. `ctx` is the App or a Cx.
*>
macro void Signal.notify(self, ctx) => self.cell().notify(ctx);

<* Whether `a` and `b` are the same value: by `==` where the type has it, by contents for slices, else byte for byte. *>
macro bool same(Type a, Type b) {
	$switch:
		$case Type::kind == SLICE:
			return a.len == b.len && mem::equals(a, b);
		$case $defined(a == b):
			return a == b;
		$default:
			return mem::equals((char*)&a, (char*)&b, Type::size);
	$endswitch
}

module qbui;
import qbui::signals;

<*
 A signal holding `value`, typed as `value` is: `qbui::signal(cx, 0)` holds an `int`, `qbui::signal(cx, 0.5f)` a
 `float`. Made in a Cx, it is released with that entity; made with the App, with the App. `ctx` is the App or a Cx.
*>
macro signal(ctx, value) => signals::make{$Typeof(value)}(ctx, value);
