module cubeui;
import cubeui::entity, std::core::mem::allocators;

const sz ELEMENT_ARENA_PAGE = 4096;

struct App
{
	entity::Store entities;
}

// The one context type: what render and update get.
struct Cx
{
	App* app;
	uint entity;        // slot index of the entity being rendered or updated
	Allocator elements; // the element tree of this render goes here
}

fn App* App.init(&self, Allocator allocator)
{
	self.entities.init(allocator);
	return self;
}

fn void App.free(&self) => self.entities.free();

<* Render every dirty entity that has a render method; the others keep their last element tree. *>
fn void App.frame(&self)
{
	entity::Store* store = &self.entities;
	foreach (i, &slot : store.slots)
	{
		if (!slot.live || !slot.dirty || !slot.render) continue;
		if (!slot.arena)
		{
			slot.arena = alloc::new(store.allocator, DynamicArenaAllocator);
			slot.arena.init(store.allocator, ELEMENT_ARENA_PAGE);
		}
		slot.arena.reset();
		slot.dirty = false; // before render, so a notify during render asks for another frame
		Cx cx = { self, (uint)i, slot.arena };
		slot.render(slot.value.ptr, &cx);
	}
}

fn void Cx.notify(&self) => self.app.entities.slots[self.entity].dirty = true;
