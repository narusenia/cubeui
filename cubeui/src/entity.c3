// Entities live in a store and are reached through generational handles, not pointers (ADR-0002).
module cubeui::entity;

excuse STALE_HANDLE;

module cubeui::entity <Type>;
import std::collections::list;

struct Handle
{
	uint index;
	uint generation; // 0 is never live, so a zero Handle is always stale
}

struct Slot @private
{
	Type value;
	uint generation;
	bool live;
}

struct Store
{
	List{Slot} slots;
	List{uint} free_slots;
}

fn Store* Store.init(&self, Allocator allocator)
{
	self.slots.init(allocator);
	self.free_slots.init(allocator);
	return self;
}

fn void Store.free(&self)
{
	self.slots.free();
	self.free_slots.free();
}

fn Handle Store.create(&self, Type value)
{
	if (try index = self.free_slots.pop())
	{
		Slot* slot = &self.slots[index];
		slot.value = value;
		slot.live = true;
		return { index, slot.generation };
	}
	self.slots.push({ value, 1, true });
	return { (uint)self.slots.len() - 1, 1 };
}

<* The pointer is valid until the next create. *>
fn Type*? Store.get(&self, Handle handle)
{
	Slot* slot = self.slot(handle)!;
	return &slot.value;
}

fn void? Store.release(&self, Handle handle)
{
	Slot* slot = self.slot(handle)!;
	slot.live = false;
	slot.generation++; // handles to the old entity no longer match
	self.free_slots.push(handle.index);
}

fn Slot*? Store.slot(&self, Handle handle)
{
	if (handle.index >= self.slots.len()) return entity::STALE_HANDLE~;
	Slot* slot = &self.slots[handle.index];
	if (!slot.live || slot.generation != handle.generation) return entity::STALE_HANDLE~;
	return slot;
}
