// The inspector's data: the message log, picking an element, and the window that shows them, in debug builds only.
module cubeui @feat(SAFE_MODE); // DEBUG_TOOLS
import cubeui::entity, cubeui::message;

<* How many delivered messages the log keeps; older ones are dropped. *>
const sz MESSAGE_LOG_SIZE = 200;

<* Start or stop logging delivered messages; stopping clears the log. *>
fn void App.log_messages(&self, bool on) {
	self.logging = on;
	if (!on) free_log(self);
}

<* The `i`th newest logged message; `i` below `app.logged_count()`. *>
fn LogEntry* App.logged(&self, sz i) {
	sz n = self.log.len();
	return &self.log[(self.log_next + n - 1 - i) % n];
}

<* How many messages the log holds. *>
fn sz App.logged_count(&self) => self.log.len();

// Note that `e` goes to the entity in `slot`, before it is delivered, while its message is valid.
fn void log_message(App* self, Envelope* e, entity::Slot* slot) @private {
	LogEntry entry = { .entity = e.index, .type = slot.name, .label = e.label };
	if (e.describe) {
		@pool() {
			DString value;
			value.tinit();
			e.describe(&value, e.msg);
			entry.value = value.str_view().copy(self.allocator); // a DString's view cannot be freed on its own
		};
	}
	if (!self.log.allocator) self.log.init(self.allocator);
	if (self.log.len() < MESSAGE_LOG_SIZE) {
		self.log.push(entry);
		self.log_next = self.log.len() % MESSAGE_LOG_SIZE;
		return;
	}
	self.log[self.log_next].value.free(self.allocator);
	self.log[self.log_next] = entry;
	self.log_next = (self.log_next + 1) % MESSAGE_LOG_SIZE;
}

fn void free_log(App* self) @private {
	foreach (entry : self.log) entry.value.free(self.allocator);
	self.log.free();
	self.log_next = 0;
}
