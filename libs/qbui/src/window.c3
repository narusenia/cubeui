// Windows of the platform's default backend, so applications depend on qbui alone.
module qbui;
import qbui::entity;

// The start of the qualified name of every `entity::Handle{T}`, which `open_window` takes as an existing view; taken
// from a real handle type so that it follows renames.
const String HANDLE_PREFIX @private = entity::Handle{Probe}::qname[:entity::Handle{Probe}::qname.len - Probe::name.len
	- 1];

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
		entity::Handle{$Typeof(view)} handle = entity::create(self, value);
		Window* w = self.add_window(surface, handle.index, handle.generation);
		w.owns_root = true;
	$endif
	w.transparent = options.transparent;
}
