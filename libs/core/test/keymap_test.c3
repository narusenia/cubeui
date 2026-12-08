module qbui::keymap_test @test;
import qbui, qbui::keymap;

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

fn void chords_are_equal_with_the_same_key_and_modifiers() {
	test::@check(qbui::chord("Cmd+Shift+Z")!! == qbui::chord("shift+cmd+z")!!);
	test::@check(!(qbui::chord("cmd+z")!! == qbui::chord("cmd+shift+z")!!));
	test::@check(!(qbui::chord("cmd+z")!! == qbui::chord("cmd+y")!!));
}

fn void unbinding_removes_a_chord_or_one_of_its_actions() {
	EditKeymap map;
	map.init(mem);
	defer map.free();
	map.bind("cmd+c", COPY)!!;
	map.bind("cmd+v", PASTE)!!;
	map.bind("cmd+v", MINE)!!;
	KeyEvent paste = { .key = (Key)'v', .mods = { .cmd = true }, .down = true };

	map.unbind_action(qbui::chord("cmd+v")!!, MINE);
	test::eq(map.lookup(paste)!!, Edit.PASTE);
	map.unbind(qbui::chord("cmd+v")!!);
	test::eq(@catch(map.lookup(paste)), NOT_FOUND);
	test::eq(map.lookup({ .key = (Key)'c', .mods = { .cmd = true }, .down = true })!!, Edit.COPY);
	map.clear();
	test::eq(map.bindings.len(), 0);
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
	test::eq(qbui::chord("shift+tab")!!.key, Key.TAB);
	test::@check(qbui::chord("Option+Left")!!.mods.alt);
	test::eq(qbui::chord("ctrl++")!!.key, (Key)'+');
	test::eq(qbui::chord("A")!!.key, (Key)'a');
	test::eq(@catch(qbui::chord("hyper+a")), qbui::BAD_CHORD);
	test::eq(@catch(qbui::chord("cmd+f13")), qbui::BAD_CHORD);
	test::eq(@catch(qbui::chord("")), qbui::BAD_CHORD);
}
