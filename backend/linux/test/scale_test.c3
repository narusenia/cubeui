// Another client's view of the root window's resources, in a section without @test, where functions may take
// parameters.
module cubeui_linux_resources @feat(LINUX);
import cubeui_linux::x11;

fn String read(x11::Display* d, XWindow root, Atom resources) {
	Atom type;
	int format;
	CULong count;
	CULong after;
	char* data;
	x11::get_window_property(
		d,
		root,
		resources,
		0,
		CLong::max / 4,
		0,
		x11::XA_STRING,
		&type,
		&format,
		&count,
		&after,
		&data
	);
	if (!data) return "";
	defer x11::free(data);
	return ((String)data[:count]).tcopy();
}

fn void write(x11::Display* d, XWindow root, Atom resources, String text) {
	x11::change_property(d, root, resources, x11::XA_STRING, 8, x11::PROP_MODE_REPLACE, text.ptr, (int)text.len);
	x11::flush(d);
}

module cubeui_linux_scale_test @test @feat(LINUX);
import std::os::env, cubeui, cubeui_linux, cubeui_linux::x11, cubeui_linux_resources;

fn void xft_dpi_sets_the_scale() {
	test::eq(cubeui_linux::dpi_scale("Xft.antialias:\t1\nXft.dpi:\t192\nXft.hinting:\t1\n"), 2f);
	test::eq(cubeui_linux::dpi_scale("Xft.dpi: 144"), 1.5f);
	test::eq(cubeui_linux::dpi_scale("Xft.hinting:\t1\n"), 1f);
	test::eq(cubeui_linux::dpi_scale("Xft.dpi:\t12\n"), 1f);
}

// Needs an X server and a Vulkan driver; passes without a display. Puts the root window's resources back afterwards.
fn void a_new_xft_dpi_comes_as_resize_with_the_new_scale() {
	if (catch env::tget_var("DISPLAY")) return;
	Xlib* platform = cubeui_linux::start(mem)!!;
	defer platform.close();
	Surface window = platform.open_window({ .title = "scale", .width = 320, .height = 200 })!!;
	defer window.close();
	float before = window.scale();
	String dpi = before == 2 ? "Xft.dpi:\t96\n" : "Xft.dpi:\t192\n";

	x11::Display* d = x11::open_display(null);
	defer x11::close_display(d);
	XWindow root = x11::root_window(d, x11::default_screen(d));
	Atom resources = x11::intern_atom(d, "RESOURCE_MANAGER", 0);
	String saved = cubeui_linux_resources::read(d, root, resources);
	cubeui_linux_resources::write(d, root, resources, dpi);
	defer cubeui_linux_resources::write(d, root, resources, saved);

	Event e;
	for (int i = 0; i < 200; i++) {
		if (platform.next_event(&e, 10) && e.kind == RESIZE && window.scale() != before) break;
	}
	test::eq(window.scale(), before == 2 ? 1f : 2f);
}
