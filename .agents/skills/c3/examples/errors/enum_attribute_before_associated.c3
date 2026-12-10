// Wrong habit: put an attribute right after an enum's name when it has associated values.
// Correct: enum Tab : (String label) @private { ... } (the attribute goes after the `: (...)` part).
// error: Expected '{'.
enum Tab @private : (String label) {
	FIRST { "first" },
}
