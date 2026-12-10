module e3ct::test_helpers;
import libc, std::io, std::os::env, std::os::process, std::os::win32;

const String CHILD = "E3CT_CHILD";

// This test program's own path, to run one of its tests in a child process.
fn String? self_path() {
	$switch:
		$case env::DARWIN:
			return env::executable_path();
		$case env::LINUX:
			char[4096] buffer;
			sz n = libc::readlink("/proc/self/exe", &buffer, buffer.len);
			if (n <= 0) return NOT_FOUND~;
			return ((String)buffer[:n]).tcopy();
		$case env::WIN32:
			char[4096] buffer;
			uint n = win32::getModuleFileNameA(null, (Win32_LPSTR)&buffer, buffer.len);
			if (!n) return NOT_FOUND~;
			return ((String)buffer[:n]).tcopy();
		$default:
			return NOT_FOUND~;
	$endswitch
}

// Whether this process is the child `run_child` started.
fn bool in_child() => env::tget_var(CHILD) ?? "" == "1";

struct ChildRun {
	int status;
	String output; // standard output and error together, in tmem
}

// Run the test `name` of this program in a child process, from inside a `@pool`.
fn ChildRun run_child(String name) {
	String self = self_path()!!;
	env::set_var(CHILD, "1");
	defer env::clear_var(CHILD);
	String[*] command = { self, "--test-filter", name };
	Process p = process::spawn(command[..], INHERIT_ENV | STDERR_TO_STDOUT)!!;
	defer (void)p.destroy();
	DString output;
	output.tinit();
	char[1024] buffer;
	while (try n = p.read_stdout(&buffer, buffer.len)) {
		if (!n) break;
		output.append(buffer[:n]);
	}
	return { p.join()!!, output.str_view() };
}
