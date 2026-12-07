module text::logging_test @test;
import text::logging, std::os::env;

fn void level_comes_from_qbui_log() {
	env::set_var("QBUI_LOG", "debug");
	test::@check(logging::level_from_env() == DEBUG);

	env::set_var("QBUI_LOG", "nonsense");
	test::@check(logging::level_from_env() == WARN);

	env::clear_var("QBUI_LOG");
	test::@check(logging::level_from_env() == WARN);
}
