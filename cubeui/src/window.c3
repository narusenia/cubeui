// Windows of the platform's default backend, so applications depend on cubeui alone.
module cubeui;
import cubeui_sdl3;

<*
 Open a window as `options` says that shows the entity of `handle`, with the default backend: SDL3 for now. The first
 call starts the backend. Fails when the platform refuses a step, after logging why.
*>
macro void? App.open_window(&self, WindowOptions options, handle) {
	if (!self.platform) self.set_platform(cubeui_sdl3::start(self.allocator)!);
	self.add_window(self.platform.open_window(options)!, handle.index, handle.generation);
}
