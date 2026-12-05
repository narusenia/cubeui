// Log calls of the macOS backend, through std::core::log under the category "macos"; CUBEUI_LOG sets the level.
module cubeui_macos::logging;
import std::core::log, text::logging;

<* The category of the backend's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the backend runs on the main thread
	static LogCategory macos_category;
	static bool registered;
	if (!registered) {
		macos_category = text::logging::register("macos");
		registered = true;
	}
	return macos_category;
}

<* Log at DEBUG, prefixed with "macos: ". *>
macro void debug(String $fmt, ...) => log::debug("macos: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "macos: ". *>
macro void info(String $fmt, ...) => log::info("macos: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "macos: ". *>
macro void warn(String $fmt, ...) => log::warn("macos: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "macos: ". *>
macro void error(String $fmt, ...) => log::error("macos: " +++ $fmt, ...$vaarg, category: category());
