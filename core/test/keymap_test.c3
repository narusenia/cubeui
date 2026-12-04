module cubeui::keymap_test @test;
import cubeui, cubeui::keymap;

enum Edit {
	COPY,
	PASTE,
	UNDO,
	REDO,
	MINE,
}

alias EditKeymap = keymap::Keymap{Edit};

fn void actions_are_looked_up_by_chord() {
	EditKeymap map;
	map.init(mem);
	defer map.free();
	map.bind("cmd+c", COPY)!!;
	map.bind("cmd+shift+z", REDO)!!;
	map.bind("ctrl+F5", UNDO)!!;

	test::eq(map.lookup({ .key = (Key)'c', .mods = { .cmd = true }, .down = true })!!, Edit.COPY);
	test::eq(map.lookup({ .key = (Key)'z', .mods = { .cmd = true, .shift = true }, .down = true })!!, Edit.REDO);
	test::eq(map.lookup({ .key = F5, .mods = { .ctrl = true }, .down = true })!!, Edit.UNDO);
}

fn void only_presses_with_exactly_the_modifiers_match() {
	EditKeymap map;
	map.init(mem);
	defer map.free();
	map.bind("cmd+c", COPY)!!;

	test::eq(@catch(map.lookup({ .key = (Key)'c', .mods = { .cmd = true } })), NOT_FOUND); // a release
	test::eq(@catch(map.lookup({ .key = (Key)'c', .mods = { .cmd = true, .shift = true }, .down = true })), NOT_FOUND);
	test::eq(@catch(map.lookup({ .key = (Key)'c', .down = true })), NOT_FOUND);
}

fn void a_later_binding_wins() {
	EditKeymap map;
	map.init(mem);
	defer map.free();
	map.bind("primary+v", PASTE)!!;
	map.bind("primary+v", MINE)!!;

	Modifiers primary = env::DARWIN ? { .cmd = true } : { .ctrl = true };
	test::eq(map.lookup({ .key = (Key)'v', .mods = primary, .down = true })!!, Edit.MINE);
}

fn void chords_name_keys_and_modifiers() {
	test::eq(cubeui::chord("shift+tab")!!.key, Key.TAB);
	test::@check(cubeui::chord("Option+Left")!!.mods.alt);
	test::eq(cubeui::chord("ctrl++")!!.key, (Key)'+');
	test::eq(cubeui::chord("A")!!.key, (Key)'a');
	test::eq(@catch(cubeui::chord("hyper+a")), cubeui::BAD_CHORD);
	test::eq(@catch(cubeui::chord("cmd+f13")), cubeui::BAD_CHORD);
	test::eq(@catch(cubeui::chord("")), cubeui::BAD_CHORD);
}
