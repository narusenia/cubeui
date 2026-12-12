// The default backend on Windows: Win32 windows drawn with Vulkan.
module qbui @feat(WIN32);
import qbui_windows, qbui_vulkan, std::collections::list;

// A surface of the default backend, which starts with the first one.
fn Surface? open_surface(App* self, WindowOptions options) @private {
	if (!self.platform) self.set_platform(
		qbui_windows::start(self.allocator, (qbui_vulkan::ExternalGpu*)self.external_device)!
	);
	return self.platform.open_window(options);
}

<*
 The App's root view drawn offscreen with the default backend at `width` x `height` logical pixels and `scale` physical
 pixels per logical pixel, as RGBA bytes (straight alpha) from `allocator`, for tests that compare renders with
 reference images. Renders what changed first, as a frame would, with text in the system interface font when no font
 is loaded. Fails when there is no root view or the GPU refuses.
*>
fn char[]? App.render_offscreen(&self, uint width, uint height, float scale, Allocator allocator = tmem) {
	qbui_vulkan::Headless target;
	qbui_vulkan::open_headless(&target, width, height, scale)!;
	defer target.close();
	load_default_font(self);
	self.frame();
	Element* root = self.root_tree();
	if (!root) return NOT_FOUND~;

	@pool() {
		layout(root, width, height, &self.fonts);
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
