// The system's dialogs for choosing files to open and a path to save to.
module qbui;

<* Whether a file dialog picks files to open or a path to save to. *>
enum FileDialogKind {
	OPEN,
	SAVE,
}

<* What a file dialog asks for, as a struct literal: `{ .kind = SAVE, .name = "untitled.txt" }`. *>
struct FileDialog {
	FileDialogKind kind;
	String title; // empty = the system's
	String directory; // where it starts; empty = where the system chooses
	String name; // SAVE: the file name it suggests
	String[] extensions; // the files it offers, without dots: { "txt", "md" }; empty = any
	bool multiple; // OPEN: more than one file
}

<*
 Show the system's dialog for `dialog` over the window and wait until it closes. Returns the chosen paths, the array
 and each path in `allocator`; empty when it was cancelled or the platform has none. Nothing draws meanwhile.
*>
fn String[] Cx.choose_files(&self, FileDialog dialog, Allocator allocator) {
	Window* w = self.window();
	if (!w.surface) return { };
	return w.surface.choose_files(dialog, allocator);
}
