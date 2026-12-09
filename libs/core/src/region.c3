// Watched regions: part of a view, drawn by a method of its entity, that renders again alone.
module qbui::regions <Type>;
import qbui, qbui::entity;

alias RegionFn = fn void(Type*, Cx*);

<* A view without a type of its own: it draws `method` of its entity in a box of `style`. *>
struct Region {
	RegionFn method;
	uint owner;
	uint owner_generation;
	Style style;
}

fn void Region.render(&self, Cx* cx) {
	entity::Slot* owner = &cx.app.entities.slots[self.owner];
	if (!owner.live || owner.generation != self.owner_generation) {
		cx.box({ });
		return;
	}
	// it renders whenever its entity does, and alone when only what it reads changed
	entity::note_read(&cx.app.entities, cx.entity, self.owner, self.owner_generation);
	// the entity's Cx, so handlers in it reach the entity, recording reads in the region's own slot
	Cx inner = *cx;
	inner.entity = self.owner;
	inner.computing = true;
	inner.computed = cx.entity;
	inner.@div(self.style) {
		self.method(owner.value.ptr, &inner);
	};
	inner.root.entity = cx.entity; // so a window sees that the region rendered; it has no handlers of its own
	cx.root = inner.root;
}

<* Place the region of `method` for the entity of `cx`, made the first time and kept with the entity. *>
macro void place(Cx* cx, RegionFn method, Style style) {
	App* app = cx.app;
	uint generation = app.entities.slots[cx.entity].generation;
	entity::Handle{Region} h;
	if (try found = qbui::find_computed(app, cx.entity, method)) {
		h = { found, app.entities.slots[found].generation };
		Region* r = h.peek(app)!!;
		if (!mem::equals((char*)&r.style, (char*)&style, Style::size)) {
			r.style = style;
			h.notify(app);
		}
	} else {
		h = entity::create{Region}(
			app,
			{ .method = method, .owner = cx.entity, .owner_generation = generation, .style = style }
		);
		app.entities.own(h.index, cx.entity);
		app.computed.push({ (ulong)cx.entity << 32 | generation, (void*)method, null, h.index, h.generation });
	}
	cx.view(h);
}

module qbui;
import qbui::regions;

<*
 Draw `method`, a method of the entity of the Cx, here as a view of its own in a box of `style`: when only what the
 method reads changed, such as a signal, only the region renders again; it also renders whenever its entity does.
 Handlers in it reach the entity. `cx.region(&Clock.time_label);`
*>
macro void Cx.region(&self, method, Style style = { }) {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner);
	assert(self.app.entities.slots[self.entity].value.type
		== $Type::typeid, "a region of %s in the Cx of another type", $Type::name);
	regions::place{$Type}(self, method, style);
}
