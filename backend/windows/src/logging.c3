// Log calls of the Windows backend, through std::core::log under the category "windows"; CUBEUI_LOG sets the level.
module cubeui_windows::logging;
import std::core::log, text::logging;

<* The category of the backend's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the backend runs on the main thread
	static LogCategory windows_category;
	static bool registered;
	if (!registered) {
		windows_category = text::logging::register("windows");
		registered = true;
	}
	return windows_category;
}

<* Log at DEBUG, prefixed with "windows: ". *>
macro void debug(String $fmt, ...) => log::debug("windows: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "windows: ". *>
macro void info(String $fmt, ...) => log::info("windows: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "windows: ". *>
macro void warn(String $fmt, ...) => log::warn("windows: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "windows: ". *>
macro void error(String $fmt, ...) => log::error("windows: " +++ $fmt, ...$vaarg, category: category());
