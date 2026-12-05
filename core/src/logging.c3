// Log calls of cubeui, through std::core::log under the category "cubeui"; CUBEUI_LOG sets the level.
module cubeui::logging;
import std::core::log, text::logging;

<* The category of cubeui's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the App runs on one thread
	static LogCategory cubeui_category;
	static bool registered;
	if (!registered) {
		cubeui_category = text::logging::register("cubeui");
		registered = true;
	}
	return cubeui_category;
}

<* Log at ERROR, prefixed with "cubeui: ". *>
macro void error(String $fmt, ...) => log::error("cubeui: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "cubeui: ". *>
macro void warn(String $fmt, ...) => log::warn("cubeui: " +++ $fmt, ...$vaarg, category: category());
