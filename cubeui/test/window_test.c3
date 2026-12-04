module cubeui::window_test @test;
import cubeui;

// Applications hand the default backend's window to App.run without naming the backend.
fn void the_window_is_a_backend() {
	Window window;
	Backend backend = &window;
	test::@check(backend.ptr == &window);
}
