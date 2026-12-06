// Log calls of the Vulkan renderer, through std::core::log under the category "vulkan"; CUBEUI_LOG sets the level.
module cubeui_vulkan::logging;
import std::core::log, text::logging;

<* The category of the backend's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the backend runs on the main thread
	static LogCategory vulkan_category;
	static bool registered;
	if (!registered) {
		vulkan_category = text::logging::register("vulkan");
		registered = true;
	}
	return vulkan_category;
}

<* Log at DEBUG, prefixed with "vulkan: ". *>
macro void debug(String $fmt, ...) => log::debug("vulkan: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "vulkan: ". *>
macro void info(String $fmt, ...) => log::info("vulkan: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "vulkan: ". *>
macro void warn(String $fmt, ...) => log::warn("vulkan: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "vulkan: ". *>
macro void error(String $fmt, ...) => log::error("vulkan: " +++ $fmt, ...$vaarg, category: category());
