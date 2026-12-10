module qbui::kit::timeline_test;
import qbui, qbui::kit::headless;

// TimelineTrack 0 has clips at 0 to 2 and 3 to 5, track 1 one at 1 to 4; frames of 0.1 s, snapping within 0.15 s.
fn headless::TimelineEdit two_tracks() {
	headless::TimelineEdit e = { .frame = 0.1, .snap = 0.15, .playhead = 2.55 };
	e.add("a", { .start = 0, .end = 2 }, { .start = 3, .end = 5 });
	e.add("b", { .start = 1, .end = 4 });
	return e;
}

// Whether no two clips of a track overlap and each is in order.
fn bool apart(headless::TimelineEdit* e) {
	foreach (&t : e.tracks) {
		foreach (i, &c : t.clips) {
			if (c.start >= c.end) return false;
			if (i > 0 && t.clips[i - 1].end > c.start + 1e-9) return false;
		}
	}
	return true;
}

module qbui::kit::timeline_test @test;
import qbui, qbui::kit::headless;

fn void moves_snap_to_edges_and_frames_and_stop_where_clips_would_overlap() {
	headless::TimelineEdit e = two_tracks();
	defer e.free();

	e.press_clip(0, 0);
	test::eq(e.drag_to(0.42), true); // the end lands 0.13 from the playhead
	test::eq_approx(e.tracks[0].clips[0].start, 0.55, delta: 1e-9);
	test::eq_approx(e.tracks[0].clips[0].end, 2.55, delta: 1e-9);
	e.drag_to(1.53); // to a frame, then stopped by the next clip at 3
	test::eq_approx(e.tracks[0].clips[0].end, 3, delta: 1e-9);
	e.drag_to(-5); // stopped by the start of time
	test::eq_approx(e.tracks[0].clips[0].start, 0, delta: 1e-9);
	test::@check(apart(&e));
	e.release();

	// two clips move together; the other track's clip does not stop them
	e.press_clip(0, 1, add: true);
	test::eq(e.selected(), (sz)2);
	e.drag_to(1.04);
	test::eq_approx(e.tracks[0].clips[0].start, 1, delta: 1e-9);
	test::eq_approx(e.tracks[0].clips[1].start, 4, delta: 1e-9);
	test::eq_approx(e.tracks[1].clips[0].start, 1, delta: 1e-9);
	test::@check(apart(&e));
}

fn void trims_snap_and_keep_clips_apart_and_at_least_a_frame_long() {
	headless::TimelineEdit e = two_tracks();
	defer e.free();

	e.press_clip(0, 1, TRIM_START);
	e.drag_to(-0.93); // 2.07 snaps to the end of the clip before
	test::eq_approx(e.tracks[0].clips[1].start, 2, delta: 1e-9);
	e.drag_to(-2); // and stops there
	test::eq_approx(e.tracks[0].clips[1].start, 2, delta: 1e-9);
	e.release();

	e.press_clip(1, 0, TRIM_END);
	test::eq(e.drag_to(0.04), false); // 4.04 snaps back to the frame at 4
	e.drag_to(0.97); // 4.97 snaps to the other track's end at 5
	test::eq_approx(e.tracks[1].clips[0].end, 5, delta: 1e-9);
	e.drag_to(-10);
	test::eq_approx(e.tracks[1].clips[0].end, 1.1, delta: 1e-9); // a frame long
	e.release();
	test::@check(apart(&e));

	e.tracks[0].locked = true;
	e.select_none();
	e.press_clip(0, 0);
	test::eq(e.selected(), (sz)0);
	test::eq(e.drag_to(1), false);
}

fn void a_box_selects_the_clips_it_reaches_and_visible_finds_them_by_halving() {
	headless::TimelineEdit e = two_tracks();
	defer e.free();

	e.select_box(2.5, 1.5, 0, 1); // reaches the first clip of track 0 and the clip of track 1
	test::eq(e.selected(), (sz)2);
	test::eq(e.tracks[0].clips[1].selected, false);

	headless::TimelineEdit many = { };
	defer many.free();
	many.add("many");
	for (int i = 0; i < 5000; i++) many.tracks[0].clips.push({ .start = i * 1.5, .end = i * 1.5 + 1 });
	sz[2] seen = many.tracks[0].visible(100, 110); // clip 66 ends at 100 and clip 74 starts at 111
	test::eq(seen[0], (sz)67);
	test::eq(seen[1], (sz)74);
}

fn void time_codes_count_minutes_seconds_and_frames() {
	test::eq(headless::timecode(65.4), "1:05");
	test::eq(headless::timecode(65.4, 30), "1:05:12");
	test::eq(headless::timecode(2.999, 30), "0:03:00"); // rounds to the nearest frame
	test::eq(headless::timecode(-0.5, 30), "-0:00:15");
}
