// The window of the platform's default backend, so applications depend on cubeui alone.
module cubeui;
import cubeui_sdl3;

<* A window of the default backend: SDL3 for now. Pass it to `App.run`; `close` it when done. *>
alias Window = cubeui_sdl3::Window;

<*
 Open a window as `options` says, with the default backend. Returns `window`; fails when the platform refuses a
 step, after logging why. Call `window.close()` either way.
*>
fn Window*? open_window(Window* window, WindowOptions options) => cubeui_sdl3::open(window, options);
