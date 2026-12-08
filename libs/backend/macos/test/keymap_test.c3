module qbui_macos @test;
import qbui, std::collections::list;

fn void arrows_and_function_keys_map_by_key_code() {
	test::eq(key_for(0x7B, 0xF702), Key.LEFT);
	test::eq(key_for(0x7A, 0xF704), Key.F1);
	test::eq(key_for(0x4C, 3), Key.ENTER);
}

fn void letters_map_to_lowercase_characters() {
	test::eq(key_for(0x00, 'A'), (Key)'a');
	test::eq(key_for(0x00, 'a'), (Key)'a');
	test::eq(key_for(0x12, '1'), (Key)'1');
}

fn void modifier_flags_map_to_modifiers() {
	Modifiers mods = modifiers((1 << 17) | (1 << 20));
	test::@check(mods.shift && mods.cmd && !mods.ctrl && !mods.alt);
}

fn void menu_items_that_send_messages_give_their_chords_to_the_app() {
	MenuItem[] edit = { { .label = "Copy", .keys = "cmd+c", .id = 2 }, { .label = "Shown only", .keys = "cmd+x" } };
	MenuItem[] bar = { { .label = "Edit", .items = edit }, { .label = "Save", .keys = "cmd+s", .id = 1 } };
	List{Chord} chords;
	chords.init(mem);
	defer chords.free();

	add_menu_chords(&chords, bar);
	test::eq(chords.len(), 2);
	test::eq(chords[0].key, (Key)'c');
	test::eq(chords[1].key, (Key)'s');
}
