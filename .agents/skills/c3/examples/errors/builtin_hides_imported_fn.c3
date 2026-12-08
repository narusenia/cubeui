// An unqualified call picks std::sort's builtin `is_sorted` over an imported module's function of the same name.
// Fix: qualify it, `ui::is_sorted(runs)`.
// error: @require "$defined(a < b) ||| $defined(a.less(b)) ||| $defined(a.compare_to(b))" violated.
module ui;

struct Run {
	int start, end;
}

fn bool is_sorted(Run[] runs) {
	for (int i = 1; i < runs.len; i++) if (runs[i].start < runs[i - 1].end) return false;
	return true;
}

module app;
import ui, std::sort;

fn bool check(ui::Run[] runs) => is_sorted(runs);
