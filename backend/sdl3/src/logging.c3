// Log calls of the SDL3 backend, through std::core::log under the category "sdl3"; CUBEUI_LOG sets the level.
module cubeui_sdl3::logging;
import std::core::log, text::logging;

<* The category of the backend's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the backend runs on the main thread
	static LogCategory sdl3_category;
	static bool registered;
	if (!registered) {
		sdl3_category = text::logging::register("sdl3");
		registered = true;
	}
	return sdl3_category;
}

<* Log at DEBUG, prefixed with "sdl3: ". *>
macro void debug(String $fmt, ...) => log::debug("sdl3: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "sdl3: ". *>
macro void info(String $fmt, ...) => log::info("sdl3: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "sdl3: ". *>
macro void warn(String $fmt, ...) => log::warn("sdl3: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "sdl3: ". *>
macro void error(String $fmt, ...) => log::error("sdl3: " +++ $fmt, ...$vaarg, category: category());
