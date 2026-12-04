// Log calls of text, through std::core::log under the category "text"; CUBEUI_LOG sets the level.
module text::logging;
import std::core::log, std::os::env;

<*
 The level that the CUBEUI_LOG environment variable names: verbose, debug, info, warn or error.
 WARN when it is unset or names something else.
*>
fn LogPriority level_from_env() {
	@pool() {
		String? name = env::tget_var("CUBEUI_LOG");
		if (catch name) return WARN;
		switch (name) {
			case "verbose": return VERBOSE;
			case "debug": return DEBUG;
			case "info": return INFO;
			case "error": return ERROR;
			default: return WARN;
		}
	};
}

<*
 Register a log category called `name` at the level from `level_from_env`. Falls back to the application category
 when std::core::log has no dynamic category left.
*>
fn LogCategory register(
	String name
) => log::register_dynamic_category(name, level_from_env()) ?? log::CATEGORY_APPLICATION;

<* The category of text's log calls, registered on first use. *>
fn LogCategory category() {
	// shortcut: registration is not thread safe, fine while fonts are used from one thread; register at startup when that changes
	static LogCategory text_category;
	static bool registered;
	if (!registered) {
		text_category = register("text");
		registered = true;
	}
	return text_category;
}

<* Log at DEBUG, prefixed with "text: ". *>
macro void debug(String $fmt, ...) => log::debug("text: " +++ $fmt, ...$vaarg, category: category());

<* Log at INFO, prefixed with "text: ". *>
macro void info(String $fmt, ...) => log::info("text: " +++ $fmt, ...$vaarg, category: category());

<* Log at WARN, prefixed with "text: ". *>
macro void warn(String $fmt, ...) => log::warn("text: " +++ $fmt, ...$vaarg, category: category());

<* Log at ERROR, prefixed with "text: ". *>
macro void error(String $fmt, ...) => log::error("text: " +++ $fmt, ...$vaarg, category: category());
