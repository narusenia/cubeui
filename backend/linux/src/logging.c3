// Log calls of the Linux backend, through std::core::log under the category "linux"; CUBEUI_LOG sets the level.
module cubeui_linux::logging;
import std::core::log, text::logging;

<* The category of the backend's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the backend runs on the main thread
	static LogCategory linux_category;
	static bool registered;
	if (!registered) {
		linux_category = text::logging::register("linux");
		registered = true;
	}
	return linux_category;
}

<* Log at DEBUG, prefixed with "linux: ". *>
macro void debug(String $fmt, ...) => log::debug("linux: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "linux: ". *>
macro void info(String $fmt, ...) => log::info("linux: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "linux: ". *>
macro void warn(String $fmt, ...) => log::warn("linux: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "linux: ". *>
macro void error(String $fmt, ...) => log::error("linux: " +++ $fmt, ...$vaarg, category: category());
