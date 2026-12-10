// Timers queue a message for an entity once a delay has passed, or again and again at an interval.
module qbui;
import qbui::message, std::time, std::collections::list;

<* Names a timer for `cancel_timer`; 0 is no timer. *>
typedef TimerId = ulong;

<* A message waiting for its time. The message lives in the App's allocator until the timer ends. *>
struct Timer @private {
	TimerId id;
	Duration due; // since the App started
	Duration interval; // 0: once
	Envelope envelope;
	sz size; // of the message
}

<* Time since the App started, as timers see it. *>
fn Duration App.now(&self) => self.time_fixed ? self.fixed_time : self.started.to_now().to_duration();

<* Time since the App started, as timers see it. *>
fn Duration Cx.now(&self) => self.app.now();

<* `now` when the current frame started: the one time every animation of the frame reads. *>
fn Duration Cx.frame_time(&self) => self.app.time;

<* Make timers and animations see `now` as the time since the App started, from now on; for tests. *>
fn void App.set_time(&self, Duration now) {
	self.time_fixed = true;
	self.fixed_time = now;
	self.time = now; // animations started before the next frame start now
}

<*
 Start a timer for `envelope`, whose message of `size` bytes is in the App's allocator; `Handle.send_after` and
 `Handle.send_every` call it.
 @require (long)delay >= 0 && (long)interval >= 0
*>
fn TimerId App.add_timer(&self, Envelope envelope, sz size, Duration delay, Duration interval) {
	TimerId id = ++self.last_timer;
	self.timers.push({ .id = id, .due = self.now() + delay, .interval = interval, .envelope = envelope, .size = size });
	return id;
}

<* Stop the timer `id`; one that already ended is ignored. *>
fn void App.cancel_timer(&self, TimerId id) {
	foreach (i, t : self.timers) {
		if (t.id != id) continue;
		end_timer(self, i);
		return;
	}
}

<*
 Send `msg` to the entity of this context once `delay` has passed, as `qbui::current{T}(cx).send_after(cx, ...)`
 does. Returns the timer, for `cancel_timer`.
 @require (long)delay >= 0
 @require self.app.entities.slots[self.entity].message == $Typeof(msg)::typeid : "the entity's update takes another type"
*>
macro TimerId Cx.send_after(&self, Duration delay, msg) {
	return self.app.add_timer(envelope_in(self, self.app.allocator, msg), $Typeof(msg)::size, delay, (Duration)0);
}

<*
 Send `msg` to the entity of this context every `interval`, first when one interval has passed, as
 `qbui::current{T}(cx).send_every(cx, ...)` does. Returns the timer, for `cancel_timer`.
 @require (long)interval > 0
 @require self.app.entities.slots[self.entity].message == $Typeof(msg)::typeid : "the entity's update takes another type"
*>
macro TimerId Cx.send_every(&self, Duration interval, msg) {
	return self.app.add_timer(envelope_in(self, self.app.allocator, msg), $Typeof(msg)::size, interval, interval);
}

<* Stop the timer `id`; one that already ended is ignored. *>
fn void Cx.cancel_timer(&self, TimerId id) => self.app.cancel_timer(id);

<* End the timer at index `i` of `timers` and free its message. *>
fn void end_timer(App* self, sz i) @private {
	alloc::free(self.allocator, self.timers[i].envelope.msg);
	self.timers.remove_at(i);
}

<* When the next timer is due, or NOT_FOUND without timers. *>
fn Duration? next_due(App* self) @private {
	if (!self.timers.len()) return NOT_FOUND~;
	Duration due = self.timers[0].due;
	foreach (t : self.timers) if (t.due < due) due = t.due;
	return due;
}

<*
 How long the run loop may wait for events: until the next timer is due or a press held on a scroll bar's track pages
 again, else -1 for as long as it takes.
*>
fn long App.wait_ms(&self) {
	Duration due = next_due(self) ?? (Duration)long::max;
	if (self.coroutines_due < due) due = self.coroutines_due;
	foreach (w : self.windows) if (w.track_hold.held && w.track_hold.next < due) due = w.track_hold.next;
	if (due == (Duration)long::max) return -1;
	Duration left = due - self.now();
	return (long)left <= 0 ? 0 : ((long)left + 999) / 1000;
}

<* Whether a timer is due. *>
fn bool timer_due(App* self) @private => @ok(next_due(self)) && next_due(self)!! <= self.now();

<*
 Queue the messages of the timers that are due, the earliest first. A repeating timer is next due one interval
 after the last time it was due; intervals missed while the app was busy send nothing more. Timers of released
 entities end.
*>
fn void fire_timers(App* self) @private {
	Duration now = self.now();
	while (true) {
		sz first = -1;
		foreach (i, t : self.timers) {
			if (t.due <= now && (first < 0 || t.due < self.timers[first].due)) first = i;
		}
		if (first < 0) return;
		Timer* t = &self.timers[first];
		if (!@ok(self.entities.slot(t.envelope.index, t.envelope.generation, t.envelope.type))) {
			end_timer(self, first);
			continue;
		}
		Envelope e = t.envelope;
		e.msg = alloc::malloc(&self.message_arena, t.size);
		mem::copy(e.msg, t.envelope.msg, t.size);
		self.messages.push(e);
		if (!(long)t.interval) {
			end_timer(self, first);
			continue;
		}
		while (t.due <= now) t.due += t.interval;
	}
}
