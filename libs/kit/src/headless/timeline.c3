// Tracks of clips over time, and the edits a timeline makes to them: moving and trimming with snapping, without
// letting clips on a track overlap.
module qbui::kit::headless;
import qbui, std::math, std::collections::list, std::core::string;

<* A span of time on a track, such as a layer that shows from `start` to `end`. *>
struct TimelineClip {
	double start, end; // seconds, start < end
	String name; // not owned
	Color color;
	bool selected;
	float[] samples; // audio drawn as a waveform behind the name, from the clip's start; the app's, not owned
	double sample_rate; // samples a second
}

<* A row of clips that do not overlap, in order of time, with a name and switches that the app reads. *>
struct TimelineTrack {
	String name; // not owned
	List{TimelineClip} clips;
	bool muted; // the app leaves it out of what it plays
	bool locked; // its clips cannot be selected, moved or trimmed
}

<* The first and one past the last index of the clips of `self` that reach into `from` to `to`, by halving. *>
fn sz[2] TimelineTrack.visible(&self, double from, double to) {
	// clips do not overlap, so their ends are in order too
	sz lo = 0;
	sz hi = self.clips.len();
	while (lo < hi) {
		sz mid = (lo + hi) / 2;
		if (self.clips[mid].end <= from) {
			lo = mid + 1;
		} else {
			hi = mid;
		}
	}
	sz last = lo;
	while (last < self.clips.len() && self.clips[last].start < to) last++;
	return { lo, last };
}

<* What a drag on a timeline changes. *>
enum TimelineDrag {
	NONE,
	MOVE, // the selected clips
	TRIM_START, // the start of the held clip
	TRIM_END,
	BOX, // a box that selects the clips in it
	SEEK, // the playhead
}

<*
 The tracks of a timeline and the edits made to them. A drag starts with `press_clip`, goes on with `drag_to` and
 ends with `release`. Times snap to the playhead and to the edges of the clips that do not move when they are within
 `snap` seconds of them, and otherwise to multiples of `frame`.
*>
struct TimelineEdit {
	List{TimelineTrack} tracks;
	double frame; // seconds per frame, such as 1.0 / 30; 0 = no frame snapping
	double snap; // how near an edge must be to snap to it, in seconds; the timeline sets it from pixels and the zoom
	double playhead; // seconds
	TimelineDrag drag;
	sz track, clip; // the clip the drag holds
	double moved; // how far the drag has moved the clips or the edge
}

<* Free the tracks. *>
fn void TimelineEdit.free(&self) {
	foreach (&t : self.tracks) t.clips.free();
	self.tracks.free();
}

<* Add a track of `clips`, in order of time and not overlapping; returns its index. *>
fn sz TimelineEdit.add(&self, String name, TimelineClip ...clips) {
	if (!self.tracks.allocator) self.tracks.init(mem);
	TimelineTrack t = { .name = name };
	t.clips.init(mem);
	foreach (c : clips) t.clips.push(c);
	self.tracks.push(t);
	return self.tracks.len() - 1;
}

<* Unselect every clip. *>
fn void TimelineEdit.select_none(&self) {
	foreach (&t : self.tracks) {
		foreach (&c : t.clips) c.selected = false;
	}
}

<* How many clips are selected. *>
fn sz TimelineEdit.selected(&self) {
	sz n = 0;
	foreach (&t : self.tracks) {
		foreach (&c : t.clips) if (c.selected) n++;
	}
	return n;
}

<*
 Select the clips of the tracks `first` to `last` that reach into `from` to `to`, in any order; `add` keeps the
 others. Locked tracks are skipped.
*>
fn void TimelineEdit.select_box(&self, double from, double to, sz first, sz last, bool add = false) {
	if (!add) self.select_none();
	double a = math::min(from, to);
	double b = math::max(from, to);
	for (sz i = math::min(first, last); i <= math::max(first, last) && i < self.tracks.len(); i++) {
		TimelineTrack* t = &self.tracks[i];
		if (t.locked) continue;
		sz[2] seen = t.visible(a, b);
		for (sz c = seen[0]; c < seen[1]; c++) t.clips[c].selected = true;
	}
}

<*
 Start a drag on clip `clip` of track `track`: `MOVE` the selection, or `TRIM_START` or `TRIM_END` of that clip. An
 unselected clip becomes the selection, or joins it with `add`; with `add` a selected clip leaves it and nothing moves.
 Nothing happens on a locked track.
*>
fn void TimelineEdit.press_clip(&self, sz track, sz clip, TimelineDrag drag = MOVE, bool add = false) {
	TimelineTrack* t = &self.tracks[track];
	if (t.locked) return;
	TimelineClip* c = &t.clips[clip];
	if (add && c.selected) {
		c.selected = false;
		return;
	}
	if (!c.selected && !add) self.select_none();
	c.selected = true;
	self.drag = drag;
	self.track = track;
	self.clip = clip;
	self.moved = 0;
}

// The edge nearest to `at` within `snap` seconds: the playhead, or an edge of a clip that does not move.
fn double? nearest_edge(TimelineEdit* self, double at) @private {
	double? best = NOT_FOUND~;
	double least = self.snap;
	if (math::abs(self.playhead - at) <= least) {
		least = math::abs(self.playhead - at);
		best = self.playhead;
	}
	foreach (&t : self.tracks) {
		sz[2] near = t.visible(at - self.snap, at + self.snap);
		for (sz i = near[0]; i < near[1]; i++) {
			TimelineClip* c = &t.clips[i];
			if (c.selected) continue;
			foreach (edge : (double[2]) { c.start, c.end }) {
				if (math::abs(edge - at) > least) continue;
				least = math::abs(edge - at);
				best = edge;
			}
		}
	}
	return best;
}

// How far `by` moves `at` when it snaps to an edge near where it lands.
fn double? edge_delta(TimelineEdit* self, double at, double by) @private => nearest_edge(self, at + by)! - at;

// How far `by` moves `at`, snapped to an edge or else to a frame.
fn double snapped(TimelineEdit* self, double at, double by) @private {
	return edge_delta(self, at, by) ?? (snap(at + by, self.frame) - at);
}

// The most the selected clips of `t` can move left (into [0]) and right ([1]) before they meet a clip that stays or
// the start of time.
fn double[2] room(TimelineTrack* t) @private {
	double[2] r = { -double::max, double::max };
	foreach (i, &c : t.clips) {
		if (!c.selected) continue;
		double before = 0; // a selected clip before it moves with it and has its own limit
		if (i > 0) before = t.clips[i - 1].selected ? -double::max : t.clips[i - 1].end;
		double after = i + 1 < t.clips.len() && !t.clips[i + 1].selected ? t.clips[i + 1].start : double::max;
		r[0] = math::max(r[0], before - c.start);
		r[1] = math::min(r[1], after - c.end);
	}
	return r;
}

<*
 Go on with the drag, `by` seconds from where it started: move the selected clips together, or move the held clip's
 edge. A move snaps by the held clip's start or end, whichever is nearer an edge, and stops where a clip would meet
 another; an edge stops at its neighbor and keeps a clip at least a frame long. Returns whether anything moved.
*>
fn bool TimelineEdit.drag_to(&self, double by) {
	if (self.drag != MOVE && self.drag != TRIM_START && self.drag != TRIM_END) return false;
	TimelineTrack* t = &self.tracks[self.track];
	TimelineClip* held = &t.clips[self.clip];
	double shortest = self.frame > 0 ? self.frame : 1e-6;
	double delta;
	switch (self.drag) {
		case MOVE:
			double start = held.start - self.moved;
			double end = held.end - self.moved;
			// an edge that either end lands near wins over the frames
			delta = snap(start + by, self.frame) - start;
			double? by_start = edge_delta(self, start, by);
			double? by_end = edge_delta(self, end, by);
			if (try a = by_start) delta = a;
			if (try b = by_end) {
				if (@catch(by_start) || math::abs(b - by) < math::abs(by_start!! - by)) delta = b;
			}
			// the move so far is undone in `room`'s numbers, which see the clips where they are now
			foreach (&track : self.tracks) {
				double[2] r = room(track);
				delta = math::clamp(delta, r[0] + self.moved, r[1] + self.moved);
			}
			if (delta == self.moved) return false;
			foreach (&track : self.tracks) {
				foreach (&c : track.clips) {
					if (!c.selected) continue;
					c.start += delta - self.moved;
					c.end += delta - self.moved;
				}
			}
		case TRIM_START:
			double start = held.start - self.moved;
			delta = snapped(self, start, by);
			double least = self.clip > 0 ? t.clips[self.clip - 1].end : 0;
			delta = math::clamp(start + delta, least, held.end - shortest) - start;
			if (delta == self.moved) return false;
			held.start = start + delta;
		case TRIM_END:
			double end = held.end - self.moved;
			delta = snapped(self, end, by);
			double most = self.clip + 1 < t.clips.len() ? t.clips[self.clip + 1].start : double::max;
			delta = math::clamp(end + delta, held.start + shortest, most) - end;
			if (delta == self.moved) return false;
			held.end = end + delta;
		default:
			return false;
	}
	self.moved = delta;
	return true;
}

<* End the drag. *>
fn void TimelineEdit.release(&self) => self.drag = NONE;

<* Put the playhead at `time`, snapped to a frame and not before 0. *>
fn void TimelineEdit.seek(&self, double time) => self.playhead = math::max(snap(time, self.frame), 0.0);

<*
 `seconds` as a time code: minutes and seconds, `1:05`, and with `fps` above 0 the frame within the second,
 `1:05:12`. A negative time gets a minus sign. Temporary memory.
*>
fn String timecode(double seconds, double fps = 0) {
	String sign = seconds < 0 ? "-" : "";
	seconds = math::abs(seconds);
	if (fps <= 0) {
		long whole = (long)math::floor(seconds + 1e-9);
		return string::tformat("%s%d:%02d", sign, whole / 60, whole % 60);
	}
	long frames = (long)math::round(seconds * fps);
	long per_second = math::max((long)math::round(fps), 1L);
	long whole = frames / per_second;
	return string::tformat("%s%d:%02d:%02d", sign, whole / 60, whole % 60, frames % per_second);
}
