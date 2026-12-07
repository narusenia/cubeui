// Global state: one entity per type that the App keeps, read from any view without a handle passed down.
module qbui;
import qbui::entity, std::collections::list;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* No global of the asked type was set. *>
excuse NO_GLOBAL;
// c3fmt on

<* A global: the type and the entity that holds it. *>
struct Global {
	typeid type;
	uint index;
	uint generation;
}

<* The global of `type`, or NO_GLOBAL; one whose entity was released is forgotten. *>
fn Global? find_global(App* self, typeid type) @private {
	foreach (i, g : self.globals) {
		if (g.type != type) continue;
		entity::Slot* slot = &self.entities.slots[g.index];
		if (slot.live && slot.generation == g.generation) return g;
		self.globals.remove_at(i);
		break;
	}
	return NO_GLOBAL~;
}

<*
 Keep `value` as the global of its type, replacing (and freeing, through its `free` method) one set before; views
 that read it render again. Returns its handle, for messages. `ctx` is the App or a Cx.
*>
macro set_global(ctx, value) {
	App* app = qbui::app_of(ctx);
	if (try g = find_global(app, $Typeof(value)::typeid)) {
		entity::Handle{$Typeof(value)} h = { g.index, g.generation };
		$Typeof(value)* old = h.get(app)!!;
		$if $defined($Typeof(value).free):
			old.free();
		$endif
		*old = value;
		app.entities.slots[g.index].dirty = true;
		return h;
	}
	entity::Handle{$Typeof(value)} h = entity::create(app, value);
	app.globals.push({ $Typeof(value)::typeid, h.index, h.generation });
	return h;
}

<* The handle of the global of type `$Type`, to send it messages, or NO_GLOBAL. `ctx` is the App or a Cx. *>
macro global_handle(ctx, $Type) {
	entity::Handle{$Type}? h = NO_GLOBAL~;
	if (try g = find_global(qbui::app_of(ctx), $Type::typeid)) h = { g.index, g.generation };
	return h;
}

<* The global of type `$Type`, or NO_GLOBAL. Read in render, it renders the view again whenever the global changes. *>
macro Cx.global(&self, $Type) {
	$Type*? value = NO_GLOBAL~;
	if (try h = global_handle(self, $Type)) value = h.get(self);
	return value;
}
