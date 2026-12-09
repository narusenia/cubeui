// Memos and effects: methods of an entity that run again when what they read changes.
module qbui::memos <Type, Value>;
import qbui, qbui::entity, qbui::signals;

alias MemoFn = fn Value(Type*, Cx*);

<* The entity that keeps a memo's method, its entity and its last value. *>
struct MemoCell {
	MemoFn method;
	uint owner;
	uint owner_generation;
	Value value;
}

// Compute the memo at `cell` again, recording what it reads; true when the value changed.
fn bool compute(void* cell, Cx* cx) {
	MemoCell* m = cell;
	entity::Slot* owner = &cx.app.entities.slots[m.owner];
	if (!owner.live || owner.generation != m.owner_generation) return false;
	Value value = m.method(owner.value.ptr, cx);
	if (signals::same{Value}(m.value, value)) return false;
	m.value = value;
	return true;
}

<* The value of `method` for the entity of `cx`, computed once and again only when what it read changed. *>
macro Value get(Cx* cx, MemoFn method) {
	App* app = cx.app;
	uint index;
	if (try found = qbui::find_computed(app, cx.entity, method)) {
		index = found;
		qbui::refresh_computed(app, index);
	} else {
		uint generation = app.entities.slots[cx.entity].generation;
		MemoCell cell = { .method = method, .owner = cx.entity, .owner_generation = generation };
		entity::Handle{MemoCell} h = entity::create{MemoCell}(app, cell);
		index = h.index;
		app.entities.own(index, cx.entity);
		app.entities.slots[index].compute = &compute;
		app.entities.slots[index].dirty = false;
		app.computed.push(
			{ (ulong)cx.entity << 32 | generation, (void*)method, null, index, app.entities.slots[index].generation }
		); // found by a memo it reads
		qbui::run_compute(app, index);
	}
	if (cx.rendering) entity::note_read(&app.entities, cx.reader(), index, app.entities.slots[index].generation);
	return ((MemoCell*)app.entities.slots[index].value.ptr).value;
}

module qbui::effects <Type>;
import qbui, qbui::entity;

alias EffectFn = fn void(Type*, Cx*);

<* The entity that keeps an effect's method and its entity. *>
struct EffectCell {
	EffectFn method;
	uint owner;
	uint owner_generation;
}

// Run the effect at `cell`, recording what it reads.
fn bool run(void* cell, Cx* cx) {
	EffectCell* e = cell;
	entity::Slot* owner = &cx.app.entities.slots[e.owner];
	if (owner.live && owner.generation == e.owner_generation) e.method(owner.value.ptr, cx);
	return false;
}

<* Register `method` as an effect of the entity of `cx`, once; it runs in the next frame, then after each change. *>
macro void add(Cx* cx, EffectFn method) {
	App* app = cx.app;
	if (try found = qbui::find_computed(app, cx.entity, method)) return;
	uint generation = app.entities.slots[cx.entity].generation;
	EffectCell cell = { .method = method, .owner = cx.entity, .owner_generation = generation };
	entity::Handle{EffectCell} h = entity::create{EffectCell}(app, cell);
	app.entities.own(h.index, cx.entity);
	entity::Slot* slot = &app.entities.slots[h.index];
	slot.compute = &run;
	slot.effect = true;
	slot.pending = true;
	slot.dirty = false;
	app.computed.push({ (ulong)cx.entity << 32 | generation, (void*)method, null, h.index, h.generation });
}

module qbui;
import qbui::entity, qbui::memos, qbui::effects;

<* A memo or effect: the entity and method it belongs to, and the slot that keeps it. *>
struct Computed {
	ulong owner; // index << 32 | generation
	void* method;
	void* work; // a resource's work, so two resources of one input method are two; else null
	uint index;
	uint generation; // of the slot at `index`
}

<*
 The slot of the memo, effect, region or resource `method` (and `work`) of the entity at `owner`, or NOT_FOUND;
 forgets those that went.
*>
fn uint? find_computed(App* app, uint owner, void* method, void* work = null) {
	ulong key = (ulong)owner << 32 | app.entities.slots[owner].generation;
	// shortcut: a linear search, fine for tens of memos; a map when apps keep hundreds
	for (sz i = 0; i < app.computed.len();) {
		Computed c = app.computed[i];
		entity::Slot* slot = &app.entities.slots[c.index];
		if (!slot.live || slot.generation != c.generation) {
			app.computed.remove_at(i);
			continue;
		}
		if (c.owner == key && c.method == method && c.work == work) return c.index;
		i++;
	}
	return NOT_FOUND~;
}

<* Compute the memo or run the effect at `index`, recording what it reads in its slot; true when a memo changed. *>
fn bool run_compute(App* app, uint index) {
	entity::Slot* slot = &app.entities.slots[index];
	slot.reads.clear();
	slot.computed++;
	// its owner's Cx, so the method can read its owner's memos, recording in the memo's own slot
	Cx cx = { .app = app, .entity = (uint)(slot.owner >> 32), .rendering = true, .computing = true, .computed = index };
	slot.busy = true;
	slot.seen = app.stamp;
	bool changed;
	@pool() {
		changed = slot.compute(slot.value.ptr, &cx); // temp memory goes here: a value must not point into it
	};
	app.entities.slots[index].busy = false; // computing may create entities, which can move the slots
	return changed;
}

<*
 Compute the memo or resource at `index` again now if what it read changed since, as when a handler reads a memo
 after setting a signal it reads; its readers then render as after a change.
*>
fn void refresh_computed(App* app, uint index) {
	entity::Slot* slot = &app.entities.slots[index];
	if (slot.busy || slot.effect || !slot.reads.len() || !read_changed(app, slot, slot.seen)) return;
	if (!run_compute(app, index)) return;
	app.entities.slots[index].dirty = true;
	app.entities.slots[index].stamp = ++app.stamp;
	app.respread = true;
}

<*
 The value of `method`, a method of the entity of the Cx that returns a value: computed once, and again only when a
 signal or entity it read changed. Read in a render, the view renders again when the value changes.
 `int total = cx.memo(&Cart.total);`
*>
macro Cx.memo(&self, method) {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner);
	var $Value = $Typefrom($Typeof(method)::returns);
	entity::Slot* slot = &self.app.entities.slots[self.entity];
	assert(slot.value.type == $Type::typeid, "a memo of %s in the Cx of another type", $Type::name);
	return memos::get{$Type, $Value}(self, method);
}

<*
 Run `method`, a method of the entity of the Cx, in the next frame and again after each frame in which a signal or
 entity it read changed, for work that is not drawing, such as saving. Calling it again does nothing.
 `cx.effect(&Settings.save);`
*>
macro void Cx.effect(&self, method) {
	var $Type = $Typefrom($Typeof(method)::params[0].type.inner);
	entity::Slot* slot = &self.app.entities.slots[self.entity];
	assert(slot.value.type == $Type::typeid, "an effect of %s in the Cx of another type", $Type::name);
	effects::add{$Type}(self, method);
}
