// Windows of the platform's default backend, so applications depend on cubeui alone.
module cubeui;
import cubeui_sdl3, std::collections::list;

<*
 Open a window as `options` says that shows the entity of `handle`, with the default backend: SDL3 for now. The first
 call starts the backend. Fails when the platform refuses a step, after logging why.
*>
macro void? App.open_window(&self, WindowOptions options, handle) {
	if (!self.platform) self.set_platform(cubeui_sdl3::start(self.allocator)!);
	self.add_window(self.platform.open_window(options)!, handle.index, handle.generation);
}

<*
 The App's root view drawn offscreen with the default backend at `width` x `height` logical pixels and `scale` physical
 pixels per logical pixel, as RGBA bytes (straight alpha) from `allocator`, for tests that compare renders with
 reference images. Renders what changed first, as a frame would. Fails when there is no root view or the GPU refuses.
*>
fn char[]? App.render_offscreen(&self, uint width, uint height, float scale, Allocator allocator) {
	cubeui_sdl3::Headless target;
	cubeui_sdl3::open_headless(&target, width, height, scale)!;
	defer target.close();
	self.frame();
	Element* root = self.root_tree();
	if (!root) return NOT_FOUND~;

	@pool() {
		layout(root, width, height, tmem, &self.fonts);
		List{Quad} quads;
		quads.tinit();
		draw_list(root, &quads, null, &self.fonts, scale);
		return target.render(
			clear_color(root),
			quads.array_view(),
			allocator,
			&self.fonts.atlas,
			self.images.pixels.len ? &self.images : null
		);
	};
}
