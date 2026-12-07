// Log calls of qbui, through std::core::log under the category "qbui"; QBUI_LOG sets the level.
module qbui::logging;
import std::core::log, text::logging;

<* The category of qbui's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while the App runs on one thread
	static LogCategory qbui_category;
	static bool registered;
	if (!registered) {
		qbui_category = text::logging::register("qbui");
		registered = true;
	}
	return qbui_category;
}

<* Log at ERROR, prefixed with "qbui: ". *>
macro void error(String $fmt, ...) => log::error("qbui: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "qbui: ". *>
macro void warn(String $fmt, ...) => log::warn("qbui: " +++ $fmt, ...$vaarg, category: category());
