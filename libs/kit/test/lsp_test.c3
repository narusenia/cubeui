// An entity that runs a language server and keeps the events of its client; a module of its own, since every function
// of a @test module is a test.
module qbui::kit::lsp_test_support;
import qbui, qbui::entity, qbui::kit::lsp, std::collections::list, std::thread;

struct Server {
	lsp::LspClient* client;
	List{lsp::LspEvent} events;
}

// outputs can still arrive after a test stopped the client and cleared it
fn void Server.output(&self, Cx* cx, ProcessOutput output) {
	if (self.client) (void)self.client.receive(output, &self.events);
}

fn void Server.free(&self) {
	foreach (&e : self.events) e.free(mem);
	self.events.free();
}

alias ServerHandle = entity::Handle{Server};

// A Server running `command`, or null when it cannot start.
fn ServerHandle? run(App* app, String[] command, String root) {
	Server server;
	server.events.init(mem);
	ServerHandle h = entity::create(app, server);
	h.@update(app ; Cx* cx, Server* s) {
		s.client = lsp::run(cx, command, root, &Server.output) ?? null;
	};
	if (!h.get(app)!!.client) return NOT_FOUND~;
	return h;
}

// The event of `kind` answering `id` (0: any), or null.
fn lsp::LspEvent* find(App* app, ServerHandle h, lsp::LspEventKind kind, long id = 0) {
	foreach (&e : h.get(app)!!.events) if (e.kind == kind && (!id || e.request_id == id)) return e;
	return null;
}

// Frame until an event of `kind` answering `id` came, or about ten seconds passed.
fn lsp::LspEvent* wait_for(App* app, ServerHandle h, lsp::LspEventKind kind, long id = 0) {
	for (int i = 0; i < 1000 && !find(app, h, kind, id); i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
	return find(app, h, kind, id);
}

module qbui::kit::lsp_test @test;
import qbui, qbui::kit::lsp, qbui::kit::lsp_test_support, std::collections::list, std::io::file, std::io::path, std::time, std::thread;

fn void uri_conversions_round_trip_posix_windows_and_spaces() {
	String u1 = lsp::path_to_uri(mem, "/Users/test/my project/main.c3");
	defer u1.free(mem);
	test::eq(u1, "file:///Users/test/my%20project/main.c3");

	String p1 = lsp::uri_to_path(mem, u1);
	defer p1.free(mem);
	test::eq(p1, "/Users/test/my project/main.c3");

	String u2 = lsp::path_to_uri(mem, `C:\work\my app\a.c3`);
	defer u2.free(mem);
	test::eq(u2, "file:///C:/work/my%20app/a.c3");

	String p2 = lsp::uri_to_path(mem, u2);
	defer p2.free(mem);
	test::eq(p2, "C:/work/my app/a.c3");
}

fn void utf16_and_utf8_column_conversions_handle_bmp_and_surrogate_pairs() {
	// 'a' (1 byte, 1 UTF-16), U+3042 'あ' (3 bytes, 1 UTF-16), U+1F600 emoji (4 bytes, 2 UTF-16), 'z' (1 byte, 1 UTF-16)
	String line = "a\u3042\U0001F600z";
	test::eq(lsp::utf16_col_to_byte(line, 0), 0);
	test::eq(lsp::utf16_col_to_byte(line, 1), 1);
	test::eq(lsp::utf16_col_to_byte(line, 2), 4);
	test::eq(lsp::utf16_col_to_byte(line, 4), 8);
	test::eq(lsp::utf16_col_to_byte(line, 5), 9);

	test::eq(lsp::byte_to_utf16_col(line, 0), 0);
	test::eq(lsp::byte_to_utf16_col(line, 1), 1);
	test::eq(lsp::byte_to_utf16_col(line, 4), 2);
	test::eq(lsp::byte_to_utf16_col(line, 8), 4);
	test::eq(lsp::byte_to_utf16_col(line, 9), 5);
}

fn void decode_lsp_messages_handles_diagnostics_completion_definition_and_hover() {
	String diag_json = `{"jsonrpc":"2.0","method":"textDocument/publishDiagnostics","params":{"uri":"file:///a.c3","diagnostics":[{"range":{"start":{"line":2,"character":4},"end":{"line":2,"character":9}},"severity":1,"source":"c3c","message":"bad type"}]}}`;
	lsp::LspEvent diag_ev = lsp::decode_lsp_message(mem, diag_json)!!;
	defer diag_ev.free(mem);
	test::eq(diag_ev.kind, lsp::LspEventKind.DIAGNOSTICS);
	test::eq(diag_ev.uri, "file:///a.c3");
	test::eq(diag_ev.diagnostics.len(), 1);
	test::eq(diag_ev.diagnostics[0].severity, lsp::DiagnosticSeverity.ERROR);
	test::eq(diag_ev.diagnostics[0].range.start.line, 2);
	test::eq(diag_ev.diagnostics[0].message, "bad type");

	String comp_json = `{"jsonrpc":"2.0","id":7,"result":{"isIncomplete":false,"items":[{"label":"alpha","kind":3,"detail":"fn void alpha()","insertText":"alpha"}]}}`;
	lsp::LspEvent comp_ev = lsp::decode_lsp_message(mem, comp_json, COMPLETION)!!;
	defer comp_ev.free(mem);
	test::eq(comp_ev.kind, lsp::LspEventKind.COMPLETION);
	test::eq(comp_ev.request_id, 7);
	test::eq(comp_ev.completions.len(), 1);
	test::eq(comp_ev.completions[0].label, "alpha");
	test::eq(comp_ev.completions[0].detail, "fn void alpha()");

	String def_json = `{"jsonrpc":"2.0","id":8,"result":[{"targetUri":"file:///b.c3","targetSelectionRange":{"start":{"line":10,"character":2},"end":{"line":10,"character":6}}}]}`;
	lsp::LspEvent def_ev = lsp::decode_lsp_message(mem, def_json, DEFINITION)!!;
	defer def_ev.free(mem);
	test::eq(def_ev.kind, lsp::LspEventKind.DEFINITION);
	test::eq(def_ev.locations.len(), 1);
	test::eq(def_ev.locations[0].uri, "file:///b.c3");
	test::eq(def_ev.locations[0].range.start.line, 10);

	String hover_json = `{"jsonrpc":"2.0","id":9,"result":{"contents":{"kind":"markdown","value":"fn int add(int a, int b)"}}}`;
	lsp::LspEvent hover_ev = lsp::decode_lsp_message(mem, hover_json, HOVER)!!;
	defer hover_ev.free(mem);
	test::eq(hover_ev.kind, lsp::LspEventKind.HOVER);
	test::eq(hover_ev.hover.contents, "fn int add(int a, int b)");
}

fn void decode_lsp_messages_handles_references_rename_code_actions_and_signature_help() {
	String refs_json = `{"jsonrpc":"2.0","id":3,"result":[{"uri":"file:///a.c3","range":{"start":{"line":1,"character":2},"end":{"line":1,"character":5}}},{"uri":"file:///b.c3","range":{"start":{"line":4,"character":0},"end":{"line":4,"character":3}}}]}`;
	lsp::LspEvent refs = lsp::decode_lsp_message(mem, refs_json, REFERENCES)!!;
	defer refs.free(mem);
	test::eq(refs.kind, lsp::LspEventKind.REFERENCES);
	test::eq(refs.locations.len(), 2);
	test::eq(refs.locations[1].uri, "file:///b.c3");
	test::eq(refs.locations[1].range.start.line, 4);

	String rename_json = `{"jsonrpc":"2.0","id":4,"result":{"changes":{"file:///a.c3":[{"range":{"start":{"line":1,"character":2},"end":{"line":1,"character":5}},"newText":"bar"}]}}}`;
	lsp::LspEvent rename = lsp::decode_lsp_message(mem, rename_json, RENAME)!!;
	defer rename.free(mem);
	test::eq(rename.kind, lsp::LspEventKind.RENAME);
	test::eq(rename.edits.len(), 1);
	test::eq(rename.edits[0].uri, "file:///a.c3");
	test::eq(rename.edits[0].new_text, "bar");
	test::eq(rename.edits[0].range.end.character, 5);

	String doc_changes_json = `{"jsonrpc":"2.0","id":5,"result":{"documentChanges":[{"textDocument":{"uri":"file:///b.c3","version":2},"edits":[{"range":{"start":{"line":0,"character":0},"end":{"line":0,"character":3}},"newText":"baz"}]}]}}`;
	lsp::LspEvent doc_changes = lsp::decode_lsp_message(mem, doc_changes_json, RENAME)!!;
	defer doc_changes.free(mem);
	test::eq(doc_changes.edits.len(), 1);
	test::eq(doc_changes.edits[0].uri, "file:///b.c3");

	String actions_json = `{"jsonrpc":"2.0","id":6,"result":[{"title":"Add import","kind":"quickfix","isPreferred":true,"edit":{"changes":{"file:///a.c3":[{"range":{"start":{"line":0,"character":0},"end":{"line":0,"character":0}},"newText":"import std::io;\n"}]}}},{"title":"Run","command":"x.run"}]}`;
	lsp::LspEvent actions = lsp::decode_lsp_message(mem, actions_json, CODE_ACTION)!!;
	defer actions.free(mem);
	test::eq(actions.kind, lsp::LspEventKind.CODE_ACTION);
	test::eq(actions.actions.len(), 1); // the command-only action is left out
	test::eq(actions.actions[0].title, "Add import");
	test::eq(actions.actions[0].kind, "quickfix");
	test::@check(actions.actions[0].preferred);
	test::eq(actions.actions[0].edits[0].new_text, "import std::io;\n");

	String sig_json = `{"jsonrpc":"2.0","id":7,"result":{"signatures":[{"label":"fn int add(int a, int b)","documentation":"Adds.","parameters":[{"label":[11,16]},{"label":"int b"}]}],"activeSignature":0,"activeParameter":1}}`;
	lsp::LspEvent sig = lsp::decode_lsp_message(mem, sig_json, SIGNATURE_HELP)!!;
	defer sig.free(mem);
	test::eq(sig.kind, lsp::LspEventKind.SIGNATURE_HELP);
	test::eq(sig.signature_help.active_parameter, 1);
	test::eq(sig.signature_help.signatures.len(), 1);
	test::eq(sig.signature_help.signatures[0].documentation, "Adds.");
	test::eq(sig.signature_help.signatures[0].parameters[0], "int a");
	test::eq(sig.signature_help.signatures[0].parameters[1], "int b");
}

fn void request_builders_put_the_new_parameters_in_the_params() {
	@pool() {
		String refs = lsp::build_references_request(tmem, 3, "file:///a.c3", { 1, 2 }, false);
		test::@check(
			refs.ends_with(`"position":{"line":1,"character":2},"context":{"includeDeclaration":false}}}`),
			"%s",
			refs
		);
		String rename = lsp::build_rename_request(tmem, 4, "file:///a.c3", { 1, 2 }, "new \"name\"");
		test::@check(rename.ends_with(`"character":2},"newName":"new \"name\""}}`), "%s", rename);
		lsp::Diagnostic[1] diags = { { .range = { { 0, 1 }, { 0, 4 } }, .severity = WARNING, .message = "unused" } };
		String action = lsp::build_code_action_request(tmem, 5, "file:///a.c3", { { 0, 0 }, { 0, 4 } }, &diags);
		test::@check(
			action.contains(`"context":{"diagnostics":[{"range":{"start":{"line":0,"character":1}`),
			"%s",
			action
		);
		test::@check(action.ends_with(`"severity":2,"message":"unused"}]}}}`), "%s", action);
	};
}

fn void a_server_runs_as_a_child_process_and_its_answers_and_standard_error_arrive() {
	$if env::WIN32:
		return; // cat echoes the client's own messages back; Windows has no program that echoes bytes as they come
	$endif
	App app;
	app.init(mem);
	defer app.free();
	// an echo "server": each request comes back, the client answers it with null, and that answer comes back too
	ServerHandle h = lsp_test_support::run(&app, { "sh", "-c", "echo starting >&2; exec cat" }, "")!!;
	lsp::LspClient* client = h.get(&app)!!.client;

	test::@check(lsp_test_support::wait_for(&app, h, STDERR) != null, "no standard error");
	test::eq(lsp_test_support::find(&app, h, STDERR).line, "starting");
	test::@check(lsp_test_support::wait_for(&app, h, INITIALIZED) != null, "not initialized");
	test::@check(client.is_ready());
	long id = client.request_references("file:///a.c3", { 1, 2 })!!;
	lsp::LspEvent* refs = lsp_test_support::wait_for(&app, h, REFERENCES, id);
	test::@check(refs != null, "no answer to references");
	test::eq(refs.locations.len(), 0);

	client.stop();
	h.get(&app)!!.client = null;
	for (int i = 0; i < 20; i++) {
		thread::sleep_ms(10);
		if (app.needs_frame()) app.frame();
	}
	test::@check(lsp_test_support::find(&app, h, SERVER_EXITED) == null, "events after stop");
}

fn void stopping_a_client_does_not_wait_for_the_server() {
	App app;
	app.init(mem);
	defer app.free();
	String[] command = env::WIN32 ? (String[]) { "cmd", "/c", "ping -n 30 127.0.0.1 > nul" }
		: (String[]) { "sh", "-c", "sleep 30" };
	ServerHandle h = lsp_test_support::run(&app, command, "")!!;

	Clock started = clock::now();
	h.get(&app)!!.client.stop();
	h.get(&app)!!.client = null;
	test::@check(started.mark().to_duration() < 100 * time::MS, "stop waited for the server");
	app.free(); // kills it
	test::@check(started.mark().to_duration() < 2 * time::SEC, "free waited for the grace");
	app = { };
	app.init(mem); // for the deferred free
}

fn void live_ccu_lsp_reports_diagnostics_completion_hover_and_cross_file_definition() {
	App app;
	app.init(mem);
	defer app.free();
	@pool() {
		path::Path base = path::temp_directory(tmem)!!;
		path::Path root = base.tappend("qbui_kit_lsp_live_test")!!;
		if (path::exists(root)) (void)path::rmtree(root);
		(void)path::mkdir(root, recursive: true);
		defer (void)path::rmtree(root);

		path::Path src_dir = root.tappend("src")!!;
		(void)path::mkdir(src_dir, recursive: true);
		String proj_json = `{"langrev":"1","version":"0.1.0","sources":["src/**"],"targets":{"demo":{"type":"executable"}}}`;
		file::save(root.tappend("project.json")!!, proj_json)!!;

		path::Path helper_path = src_dir.tappend("helper.c3")!!;
		String helper_code = "module demo;\n\n<* Adds one to n. *>\nfn int add_one(int n) => n + 1;\n";
		file::save(helper_path, helper_code)!!;

		path::Path main_path = src_dir.tappend("main.c3")!!;
		String main_code = "module demo;\n\nfn int main() {\n\treturn add_one(41);\n}\n";
		file::save(main_path, main_code)!!;

		ServerHandle? h = lsp_test_support::run(&app, { "ccu-lsp" }, root);
		if (catch h) return; // skip cleanly if ccu-lsp is not on PATH
		lsp::LspClient* client = h.get(&app)!!.client;
		defer client.stop();
		test::@check(lsp_test_support::wait_for(&app, h, INITIALIZED) != null, "ccu-lsp failed to initialize");

		String main_uri = lsp::path_to_uri(tmem, main_path);
		client.did_open(main_uri, "c3", 1, main_code)!!;

		// Line 3: "\treturn add_one(41);" -> character 10 is inside `add_one`
		long def_id = client.request_definition(main_uri, { 3, 10 })!!;
		long hover_id = client.request_hover(main_uri, { 3, 10 })!!;
		long comp_id = client.request_completion(main_uri, { 3, 12 })!!;

		lsp::LspEvent* def = lsp_test_support::wait_for(&app, h, DEFINITION, def_id);
		test::@check(def != null, "no definition");
		test::@check(def.locations.len() >= 1, "expected definition location");
		test::@check(def.locations[0].uri.ends_with("helper.c3"), "expected helper.c3");
		test::eq(def.locations[0].range.start.line, 3);
		lsp::LspEvent* hover = lsp_test_support::wait_for(&app, h, HOVER, hover_id);
		test::@check(hover != null && hover.hover.contents.contains("add_one"), "expected add_one in hover");
		lsp::LspEvent* comp = lsp_test_support::wait_for(&app, h, COMPLETION, comp_id);
		test::@check(comp != null, "no completion");
		bool found = false;
		foreach (&ci : comp.completions) {
			if (ci.label == "add_one") found = true;
		}
		test::@check(found, "expected add_one in completion items");

		long refs_id = client.request_references(main_uri, { 3, 10 })!!;
		long sig_id = client.request_signature_help(main_uri, { 3, 17 })!!;
		lsp::LspEvent* refs = lsp_test_support::wait_for(&app, h, REFERENCES, refs_id);
		test::@check(refs != null, "no references");
		test::@check(refs.locations.len() >= 1, "expected a reference to add_one");
		lsp::LspEvent* sig = lsp_test_support::wait_for(&app, h, SIGNATURE_HELP, sig_id);
		test::@check(sig != null, "no signature help");
		test::@check(sig.signature_help.signatures.len() >= 1, "expected the signature of add_one");
		test::@check(
			sig.signature_help.signatures[0].label.contains("add_one"),
			"%s",
			sig.signature_help.signatures[0].label
		);

		// Introduce a type error, save to disk, notify didChange + didSave, and expect diagnostics.
		String bad_code = "module demo;\n\nfn int main() {\n\tint x = \"oops\";\n\treturn x;\n}\n";
		file::save(main_path, bad_code)!!;
		client.did_change(main_uri, 2, bad_code)!!;
		client.did_save(main_uri)!!;

		lsp::LspEvent* diag;
		for (int i = 0; i < 1000 && !diag; i++) {
			lsp::LspEvent* e = lsp_test_support::wait_for(&app, h, DIAGNOSTICS);
			if (e && e.diagnostics.len()) diag = e;
			if (e && !diag) {
				// an empty report: drop it and wait for the next
				e.free(mem);
				e.kind = ERROR;
			}
		}
		test::@check(diag != null, "expected c3c error diagnostic from ccu-lsp after save");
		test::eq(diag.diagnostics[0].severity, lsp::DiagnosticSeverity.ERROR);
		test::eq(diag.diagnostics[0].range.start.line, 3);
	};
}
