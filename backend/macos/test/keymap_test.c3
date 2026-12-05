module cubeui_macos @test;
import cubeui;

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
