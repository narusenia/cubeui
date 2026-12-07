// The system's dialogs for choosing files to open, a path to save to and folders.
module qbui;

<* Whether a file dialog picks files to open, a path to save to or folders. *>
enum FileDialogKind {
	OPEN,
	SAVE,
	FOLDER, // folders, such as a project to open; without `extensions`
}

<* What a file dialog asks for, as a struct literal: `{ .kind = SAVE, .name = "untitled.txt" }`. *>
struct FileDialog {
	FileDialogKind kind;
	String title; // empty = the system's
	String directory; // where it starts; empty = where the system chooses
	String name; // SAVE: the file name it suggests
	String[] extensions; // the files it offers, without dots: { "txt", "md" }; empty = any
	bool multiple; // OPEN, FOLDER: more than one; Windows picks one folder
}

<*
 Show the system's dialog for `dialog` over the window and wait until it closes. Returns the chosen paths, the array
 and each path in `allocator`; empty when it was cancelled or the platform has none. Nothing draws meanwhile.
*>
fn String[] Cx.choose_files(&self, FileDialog dialog, Allocator allocator = tmem) {
	Window* w = self.window();
	if (!w.surface) return { };
	return w.surface.choose_files(dialog, allocator);
}
