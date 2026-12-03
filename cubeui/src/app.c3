module cubeui;
import cubeui::entity, cubeui::message, std::core::mem::allocators, std::collections::list;

const sz ELEMENT_ARENA_PAGE = 4096;
const sz MESSAGE_ARENA_PAGE = 4096;

struct App
{
	entity::Store entities;
	List{Envelope} messages;
	DynamicArenaAllocator message_arena;
}

// The one context type: what render and update get.
struct Cx
{
	App* app;
	uint entity;        // slot index of the entity being rendered or updated
	Allocator elements; // the element tree of this render goes here
	Element* root;      // first element opened in this render
	Element* parent;    // element that new elements go into
}

fn App* App.init(&self, Allocator allocator)
{
	self.entities.init(allocator);
	self.messages.init(allocator);
	self.message_arena.init(allocator, MESSAGE_ARENA_PAGE);
	return self;
}

fn void App.free(&self)
{
	self.entities.free();
	self.messages.free();
	self.message_arena.free();
}

<* Deliver queued messages in send order, including those sent while delivering. *>
fn void App.deliver_messages(&self)
{
	for (sz i = 0; i < self.messages.len(); i++)
	{
		Envelope e = self.messages[i]; // a copy: delivering may grow the list
		entity::Slot*? slot = self.entities.slot(e.index, e.generation, e.type);
		if (catch slot) continue; // the entity was released after the send
		Cx cx = { .app = self, .entity = e.index };
		e.deliver(slot.value.ptr, &cx, e.msg);
	}
	self.messages.clear();
	self.message_arena.reset();
}

<* Render every dirty entity that has a render method; the others keep their last element tree. *>
fn void App.frame(&self)
{
	self.deliver_messages();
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
		Cx cx = { .app = self, .entity = (uint)i, .elements = slot.arena };
		slot.render(slot.value.ptr, &cx);
		slot.tree = cx.root;
	}
}

fn bool App.needs_frame(&self)
{
	if (self.messages.len()) return true;
	foreach (&slot : self.entities.slots) if (slot.live && slot.dirty && slot.render) return true;
	return false;
}

<* Run until the window is closed. Waits for events while nothing needs drawing. *>
fn void App.run(&self, Backend backend)
{
	bool redraw = true;
	while (true)
	{
		Event event;
		bool wait = !redraw && !self.needs_frame();
		while (backend.next_event(&event, wait))
		{
			switch (event.kind)
			{
				case QUIT: return;
				case RESIZE:
				case REDRAW: redraw = true;
				default: break;
			}
			wait = false;
		}
		if (!redraw && !self.needs_frame()) continue;
		self.frame();
		backend.draw(self.background());
		redraw = false;
	}
}

// shortcut: the root element's background stands in for drawing until the renderer exists
fn Color App.background(&self)
{
	foreach (&slot : self.entities.slots) if (slot.live && slot.tree) return slot.tree.style.bg;
	return {};
}

fn void Cx.notify(&self) => self.app.entities.slots[self.entity].dirty = true;
