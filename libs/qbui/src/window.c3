// Windows of the platform's default backend, so applications depend on qbui alone.
module qbui;

// The start of the qualified name of every `Handle{T}`, which `open_window` takes as an existing view; taken
// from a real handle type so that it follows renames.
const String HANDLE_PREFIX @private = Handle{Probe}::qname[:Handle{Probe}::qname.len - Probe::name.len - 1];

struct Probe @private {
	int unused;
}

<*
 Open a window as `options` says that shows `view`, with the default backend: Cocoa and Metal on macOS, X11 and Vulkan
 on Linux. `view` is the handle of an entity, or a value that becomes a new entity, as `app.open_window(options,
 (Counter) { })`, which the App releases when the window closes (and frees with its `free` method when the window cannot
 open). The first call starts the backend. Fails when the platform refuses a step, after logging why.
*>
macro void? App.open_window(&self, WindowOptions options, view) {
	Surface? surface = open_surface(self, options);
	$if $Typeof(view)::kind == STRUCT &&& $Typeof(view)::qname.len > HANDLE_PREFIX.len
		&&& $Typeof(view)::qname[:HANDLE_PREFIX.len] == HANDLE_PREFIX:
		Window* w = self.add_window(surface!, view.index, view.generation);
	$else
		var value = view;
		if (catch err = surface) {
			$if $defined(value.free):
				value.free();
			$endif
			return err~;
		}
		Handle{$Typeof(view)} handle = qbui::create(self, value);
		Window* w = self.add_window(surface, handle.index, handle.generation);
		w.owns_root = true;
	$endif
	w.transparent = options.transparent;
}

<*
 Run an app of one window: set up an App in `allocator`, open a window as `options` says that shows `view`, a value
 that becomes its root entity, run until it closes, and free the App. Returns 0, or 1 when the window cannot open, so
 `fn int main() => qbui::run({ .title = "hello" }, (Hello) { });`. An app that needs the App before its window opens,
 to load a font or make entities, sets one up itself.
*>
macro int run(WindowOptions options, view, Allocator allocator = mem) {
	App app;
	app.init(allocator);
	defer app.free();
	if (catch app.open_window(options, view)) return 1;
	app.run();
	return 0;
}
