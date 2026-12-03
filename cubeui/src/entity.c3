// Entities live on the heap in one store and are reached through generational handles, not pointers.
module cubeui::entity;
import std::collections::list, std::core::mem::allocators, cubeui;

excuse STALE_HANDLE;

alias RenderFn = fn void(void* entity, Cx* cx);

struct Slot
{
	any value;                       // heap copy; its address never moves
	uint generation;                 // 0 is never live, so a zero Handle is always stale
	bool live;
	bool dirty;                      // render again on the next frame
	RenderFn render;                 // null when the type has no render method
	DynamicArenaAllocator* arena;    // the element tree of the last render; reset only when rendering again
}

struct Store
{
	Allocator allocator;
	List{Slot} slots;
	List{uint} free_slots;
}

fn Store* Store.init(&self, Allocator allocator)
{
	self.allocator = allocator;
	self.slots.init(allocator);
	self.free_slots.init(allocator);
	return self;
}

fn void Store.free(&self)
{
	foreach (&slot : self.slots) if (slot.live) self.drop(slot);
	self.slots.free();
	self.free_slots.free();
}

fn uint Store.insert(&self, any value, RenderFn render)
{
	Slot fresh = { .value = value, .generation = 1, .live = true, .dirty = true, .render = render };
	if (try index = self.free_slots.pop())
	{
		fresh.generation = self.slots[index].generation;
		self.slots[index] = fresh;
		return index;
	}
	self.slots.push(fresh);
	return (uint)self.slots.len() - 1;
}

fn Slot*? Store.slot(&self, uint index, uint generation, typeid type)
{
	if (index >= self.slots.len()) return STALE_HANDLE~;
	Slot* slot = &self.slots[index];
	if (!slot.live || slot.generation != generation || slot.value.type != type) return STALE_HANDLE~;
	return slot;
}

fn void Store.remove(&self, uint index)
{
	Slot* slot = &self.slots[index];
	self.drop(slot);
	slot.live = false;
	slot.generation++; // handles to the old entity no longer match
	self.free_slots.push(index);
}

fn void Store.drop(&self, Slot* slot)
{
	alloc::free(self.allocator, slot.value.ptr);
	if (slot.arena)
	{
		slot.arena.free();
		alloc::free(self.allocator, slot.arena);
		slot.arena = null;
	}
}

module cubeui::entity <Type>;
import cubeui;

struct Handle
{
	uint index;
	uint generation;
}

fn Handle create(Store* store, Type value)
{
	Type* copy = alloc::new(store.allocator, Type, value);
	RenderFn render = null;
	$if $defined(Type.render):
		render = &render_of;
	$endif
	uint index = store.insert(copy, render);
	return { index, store.slots[index].generation };
}

fn Type*? Handle.get(self, Store* store) => (Type*)store.slot(self.index, self.generation, Type::typeid)!.value.ptr;

fn void? Handle.release(self, Store* store)
{
	store.slot(self.index, self.generation, Type::typeid)!;
	store.remove(self.index);
}

fn void? Handle.notify(self, Store* store)
{
	Slot* slot = store.slot(self.index, self.generation, Type::typeid)!;
	slot.dirty = true;
}

fn void render_of(void* entity, Cx* cx) @if($defined(Type.render)) => ((Type*)entity).render(cx);
