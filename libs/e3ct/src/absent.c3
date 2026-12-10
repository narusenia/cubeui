// Absent values: optionals, such as a handle's lookup, worked on without forcing them, and what to do when one is absent.
module e3ct;
import std::core::log;

<* What `@with` does when the value is absent. *>
enum OnAbsent : char {
	SKIP, // nothing: an absent value is normal, as a stale handle is in a UI
	LOG, // warn on the log in builds with safety checks, else nothing
	FAULT, // return the fault: write `!` after the call to pass it on
	STOP, // stop the program with the fault, as `!!` does
}

<*
 Run the body with the value of `#optional` when it has one: `e3ct::@with(h.try_get(cx); Doc* doc) { ... };`.
 When it is absent, do what `$on_absent` says; with FAULT the call is an optional that carries the fault.
*>
macro @with(#optional, OnAbsent $on_absent = SKIP; @body(value)) {
	var value = #optional;
	if (catch err = value) {
		$switch $on_absent:
			$case LOG:
				$if env::COMPILER_SAFE_MODE:
					log::warn("e3ct: absent value: %s", err);
				$endif
			$case FAULT:
				return err~;
			$case STOP:
				abort("absent value: %s", err);
			$default:
		$endswitch
	} else {
		@body(value);
	}
}

<* The value of `#optional`, or `#fallback`, which is evaluated only when the value is absent. *>
macro @or_else(#optional, #fallback) => #optional ?? #fallback;

<*
 `f` called with the value of `#optional`, or its fault when it is absent:
 `int? size = e3ct::@map(find(id), fn int(Doc* d) => d.size);`
*>
macro @map(#optional, f) {
	var value = #optional;
	if (catch err = value) return err~;
	return f(value);
}
