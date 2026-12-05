// Windows of the platform's default backend, so applications depend on cubeui alone.
module cubeui;
import cubeui_macos, cubeui::entity, std::collections::list;

<*
 Open a window as `options` says that shows `view`, with the default backend: Cocoa and Metal on macOS. `view` is the
 handle of an
 entity, or a value that becomes a new entity, as `app.open_window(options, (Counter) { })`, which the App releases
 when the window closes (and frees with its `free` method when the window cannot open). The first call starts the
 backend. Fails when the platform refuses a step, after logging why.
*>
macro void? App.open_window(&self, WindowOptions options, view) {
	Surface? surface = open_surface(self, options);
	$if $Typeof(view)::kind == STRUCT &&& $Typeof(view)::qname.len > 23
		&&& $Typeof(view)::qname[:23] == "cubeui::entity::Handle{":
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

// A surface of the default backend, which starts with the first one.
fn Surface? open_surface(App* self, WindowOptions options) @private {
	if (!self.platform) self.set_platform(cubeui_macos::start(self.allocator)!);
	return self.platform.open_window(options);
}

<*
 The App's root view drawn offscreen with the default backend at `width` x `height` logical pixels and `scale` physical
 pixels per logical pixel, as RGBA bytes (straight alpha) from `allocator`, for tests that compare renders with
 reference images. Renders what changed first, as a frame would, with text in the system interface font when no font
 is loaded. Fails when there is no root view or the GPU refuses.
*>
fn char[]? App.render_offscreen(&self, uint width, uint height, float scale, Allocator allocator) {
	cubeui_macos::Headless target;
	cubeui_macos::open_headless(&target, width, height, scale)!;
	defer target.close();
	load_default_font(self);
	self.frame();
	Element* root = self.root_tree();
	if (!root) return NOT_FOUND~;

	@pool() {
		layout(root, width, height, tmem, &self.fonts);
		List{Quad} quads;
		quads.tinit();
		draw_list(root, &quads, null, &self.fonts, scale);
		return target.render(
			clear_color(root, self.theme.background),
			quads.array_view(),
			allocator,
			&self.fonts.atlas,
			self.images.pixels.len ? &self.images : null,
			self.shaders.array_view()
		);
	};
}
