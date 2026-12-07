// File dialogs: NSOpenPanel (files or folders) and NSSavePanel, run as modal windows.
module qbui_macos;
import qbui, std::os::darwin::objc;

<* NSModalResponseOK. *>
const long MODAL_OK = 1;

<* Run an open or save panel for `dialog` until it closes; the chosen paths in `allocator`, or none. *>
fn String[] MacWindow.choose_files(&self, FileDialog dialog, Allocator allocator) @dynamic {
	void* pool = objc::pool_push();
	defer objc::pool_pop(pool);
	bool save = dialog.kind == SAVE;
	ObjId panel = save ? objc::@class("NSSavePanel")
		.send(ObjId, "savePanel") : objc::@class("NSOpenPanel").send(ObjId, "openPanel");
	if (dialog.title.len) panel.send_void("setTitle:", nsstring(dialog.title));
	if (dialog.directory.len) {
		ObjId url = objc::@class("NSURL").send(ObjId, "fileURLWithPath:", nsstring(dialog.directory));
		panel.send_void("setDirectoryURL:", url);
	}
	if (dialog.extensions.len) {
		// shortcut: allowedFileTypes is deprecated since macOS 12; move to allowedContentTypes with UTType when it goes
		ObjId types = objc::@class("NSMutableArray").send(ObjId, "array");
		foreach (extension : dialog.extensions) types.send_void("addObject:", nsstring(extension));
		panel.send_void("setAllowedFileTypes:", types);
	}
	if (save) {
		if (dialog.name.len) panel.send_void("setNameFieldStringValue:", nsstring(dialog.name));
	} else {
		bool folders = dialog.kind == FOLDER;
		panel.send_void("setCanChooseFiles:", !folders);
		panel.send_void("setCanChooseDirectories:", folders);
		panel.send_void("setCanCreateDirectories:", folders);
		panel.send_void("setAllowsMultipleSelection:", dialog.multiple);
	}

	long result = panel.send(long, "runModal");
	self.window.send_void("makeKeyAndOrderFront:", (ObjId)null);
	if (result != MODAL_OK) return { };
	if (save) {
		String[] paths = alloc::new_array(allocator, String, 1);
		paths[0] = utf8(panel.send(ObjId, "URL").send(ObjId, "path")).copy(allocator);
		return paths;
	}
	ObjId urls = panel.send(ObjId, "URLs");
	ulong count = urls.send(ulong, "count");
	String[] paths = alloc::new_array(allocator, String, (sz)count);
	for (ulong i = 0; i < count; i++) {
		paths[i] = utf8(urls.send(ObjId, "objectAtIndex:", i).send(ObjId, "path")).copy(allocator);
	}
	return paths;
}
