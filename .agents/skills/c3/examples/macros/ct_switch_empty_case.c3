// An empty `$case` shares the next case's body: to do nothing for one value, leave it to `$default`.
module ct_switch_empty_case;
import std::io;

enum Mode : char { QUIET, LOUD, SILENT }

macro void say($mode) {
	$switch $mode:
		$case QUIET: // empty: runs LOUD's body too
		$case LOUD:
			io::printfn("%s speaks", $mode);
		$default: // SILENT: nothing
	$endswitch
}

fn void main() {
	say(Mode.QUIET);
	say(Mode.SILENT);
}
// expect: QUIET speaks
