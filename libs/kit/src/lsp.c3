// Generic Language Server Protocol (LSP) client over stdio, built on qbui::kit::jsonrpc.
module qbui::kit::lsp;
import qbui, qbui::kit::jsonrpc, qbui::logging, std::collections::list, std::collections::map, std::collections::object, std::core::mem::allocators, std::encoding::json, std::io, std::math, std::os::process, std::thread, std::time;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* Faults returned when starting or talking to a language server process. *>
excuse START_FAILED, WRITE_FAILED;
// c3fmt on

<* Zero-based line and UTF-16 code unit column position in a document. *>
struct LspPosition {
	sz line;
	sz character;
}

<* Half-open text range `[start, end)` in LSP coordinates. *>
struct LspRange {
	LspPosition start;
	LspPosition end;
}

<* A target file URI and range returned by navigation requests such as `textDocument/definition`. *>
struct LspLocation {
	String uri;
	LspRange range;
}

<* Severity level of a language server diagnostic, ordered from most severe to least severe. *>
enum DiagnosticSeverity {
	ERROR,
	WARNING,
	INFORMATION,
	HINT,
}

<* One diagnostic reported by `textDocument/publishDiagnostics`; strings are owned by the enclosing event or list. *>
struct Diagnostic {
	LspRange range;
	DiagnosticSeverity severity;
	String source;
	String message;
}

<* One completion candidate returned by `textDocument/completion`; strings are owned by the enclosing event or list. *>
struct CompletionItem {
	String label;
	String detail;
	String documentation;
	String insert_text;
	int kind; // LSP CompletionItemKind (0 when unspecified)
	bool has_text_edit;
	LspRange text_edit_range;
	String text_edit_new_text;
}

<* Hover response payload returned by `textDocument/hover`; `contents` is empty when the server returned null. *>
struct HoverInfo {
	String contents;
	bool has_range;
	LspRange range;
}

<* One change of a workspace edit: replace `range` of the document `uri` with `new_text`. *>
struct TextEdit {
	String uri;
	LspRange range;
	String new_text;
}

<*
 A fix or refactoring offered by `textDocument/codeAction`: its `title`, its `kind` (such as "quickfix"), whether the
 server prefers it, and the `edits` that apply it.
*>
struct CodeAction {
	String title;
	String kind;
	bool preferred;
	List{TextEdit} edits;
}

<* One signature of `textDocument/signatureHelp`: its label, documentation, and the label of each parameter. *>
struct Signature {
	String label;
	String documentation;
	List{String} parameters;
}

<* The answer to `textDocument/signatureHelp`: the signatures, and which one and which parameter are active. *>
struct SignatureHelp {
	List{Signature} signatures;
	sz active_signature;
	sz active_parameter;
}

<* Kind of pending client-to-server LSP request tracked by `LspClient`. *>
enum RequestKind {
	INITIALIZE,
	COMPLETION,
	DEFINITION,
	HOVER,
	SHUTDOWN,
	REFERENCES,
	RENAME,
	CODE_ACTION,
	SIGNATURE_HELP,
}

<* Kind of event delivered by `LspClient.receive`. *>
enum LspEventKind {
	INITIALIZED,
	DIAGNOSTICS,
	COMPLETION,
	DEFINITION,
	HOVER,
	SERVER_EXITED,
	ERROR,
	REFERENCES,
	RENAME,
	CODE_ACTION,
	SIGNATURE_HELP,
	STDERR,
}

<*
 One decoded response or notification from an `LspClient`.
 Caller owns all memory in `allocator` and must call `free(allocator)` on every event.
*>
struct LspEvent {
	LspEventKind kind;
	long request_id; // non-zero for responses to requests; 0 for notifications
	String uri; // populated for DIAGNOSTICS
	List{Diagnostic} diagnostics; // populated for DIAGNOSTICS
	List{CompletionItem} completions; // populated for COMPLETION
	List{LspLocation} locations; // populated for DEFINITION and REFERENCES
	HoverInfo hover; // populated for HOVER
	String error_message; // populated for ERROR
	List{TextEdit} edits; // populated for RENAME
	List{CodeAction} actions; // populated for CODE_ACTION
	SignatureHelp signature_help; // populated for SIGNATURE_HELP
	String line; // populated for STDERR: a line the server wrote to its standard error
}

<* Free heap memory owned by this diagnostic in `allocator`. *>
fn void Diagnostic.free(&self, Allocator allocator) {
	if (self.source.ptr) self.source.free(allocator);
	if (self.message.ptr) self.message.free(allocator);
	*self = { };
}

<* Return a deep copy of this diagnostic allocated in `allocator`. *>
fn Diagnostic Diagnostic.clone(&self, Allocator allocator) {
	return {
		.range = self.range,
		.severity = self.severity,
		.source = copy_str(allocator, self.source),
		.message = copy_str(allocator, self.message),
	};
}

<* Free heap memory owned by this completion item in `allocator`. *>
fn void CompletionItem.free(&self, Allocator allocator) {
	if (self.label.ptr) self.label.free(allocator);
	if (self.detail.ptr) self.detail.free(allocator);
	if (self.documentation.ptr) self.documentation.free(allocator);
	if (self.insert_text.ptr) self.insert_text.free(allocator);
	if (self.text_edit_new_text.ptr) self.text_edit_new_text.free(allocator);
	*self = { };
}

<* Return a deep copy of this completion item allocated in `allocator`. *>
fn CompletionItem CompletionItem.clone(&self, Allocator allocator) {
	return {
		.label = copy_str(allocator, self.label),
		.detail = copy_str(allocator, self.detail),
		.documentation = copy_str(allocator, self.documentation),
		.insert_text = copy_str(allocator, self.insert_text),
		.kind = self.kind,
		.has_text_edit = self.has_text_edit,
		.text_edit_range = self.text_edit_range,
		.text_edit_new_text = copy_str(allocator, self.text_edit_new_text),
	};
}

<* Free heap memory owned by this location in `allocator`. *>
fn void LspLocation.free(&self, Allocator allocator) {
	if (self.uri.ptr) self.uri.free(allocator);
	*self = { };
}

<* Free heap memory owned by this hover info in `allocator`. *>
fn void HoverInfo.free(&self, Allocator allocator) {
	if (self.contents.ptr) self.contents.free(allocator);
	*self = { };
}

<* Free heap memory owned by this edit in `allocator`. *>
fn void TextEdit.free(&self, Allocator allocator) {
	if (self.uri.ptr) self.uri.free(allocator);
	if (self.new_text.ptr) self.new_text.free(allocator);
	*self = { };
}

<* Free heap memory owned by this code action in `allocator`. *>
fn void CodeAction.free(&self, Allocator allocator) {
	if (self.title.ptr) self.title.free(allocator);
	if (self.kind.ptr) self.kind.free(allocator);
	foreach (&e : self.edits) e.free(allocator);
	self.edits.free();
	*self = { };
}

<* Free heap memory owned by this signature in `allocator`. *>
fn void Signature.free(&self, Allocator allocator) {
	if (self.label.ptr) self.label.free(allocator);
	if (self.documentation.ptr) self.documentation.free(allocator);
	foreach (p : self.parameters) if (p.ptr) p.free(allocator);
	self.parameters.free();
	*self = { };
}

<* Free heap memory owned by this signature help in `allocator`. *>
fn void SignatureHelp.free(&self, Allocator allocator) {
	foreach (&sig : self.signatures) sig.free(allocator);
	self.signatures.free();
	*self = { };
}

<* Free all lists and strings owned by this event in `allocator`. *>
fn void LspEvent.free(&self, Allocator allocator) {
	if (self.uri.ptr) self.uri.free(allocator);
	foreach (&d : self.diagnostics) d.free(allocator);
	self.diagnostics.free();
	foreach (&c : self.completions) c.free(allocator);
	self.completions.free();
	foreach (&l : self.locations) l.free(allocator);
	self.locations.free();
	self.hover.free(allocator);
	if (self.error_message.ptr) self.error_message.free(allocator);
	foreach (&e : self.edits) e.free(allocator);
	self.edits.free();
	foreach (&a : self.actions) a.free(allocator);
	self.actions.free();
	self.signature_help.free(allocator);
	if (self.line.ptr) self.line.free(allocator);
	*self = { };
}

<*
 Heap-allocated LSP client connected to a child language server process over stdio pipes. Start it with `run`, which
 runs the server as a child process of an entity; write requests (`did_open`, `request_completion`, ...), hand each
 output of the process to `receive`, which decodes it into events, and shut down with `stop`. The older `start`,
 `read_next_frame` and `process_frame` drive the process from the app's own worker instead.
*>
struct LspClient {
	Allocator allocator; // owner thread allocator for decoded events and metadata
	LibcAllocator wire_alloc; // thread-safe libc allocator for raw frames handed from worker to owner
	App* app; // the App that runs the server for `run`; null for `start`
	ProcessId process_id; // the server's process in `app`
	Process process; // the server's process for `start`
	jsonrpc::FrameReader reader; // owned by the single in-flight `read_next_frame` worker
	Thread stderr_thread; // drains stderr so the child cannot block on a full pipe buffer
	bool stderr_started;
	Mutex read_lock; // guards `reading` and `stopping` between `read_next_frame` and `stop`
	ConditionVariable read_done; // signaled when an in-flight `read_next_frame` exits
	bool reading;
	bool stopping;
	bool exit_reported;
	bool initialized;
	long next_id;
	HashMap{long, RequestKind} pending;
	String root_uri;
	List{String} trigger_chars;
}

<* Free a raw frame string returned by `LspClient.read_next_frame` without passing it to `process_frame`. *>
fn void free_raw_frame(String raw_frame) {
	if (!raw_frame.ptr) return;
	LibcAllocator wire;
	raw_frame.free(&wire);
}

<*
 Convert a local file system path to a `file://` URI in `allocator` (percent-encoding spaces and reserved bytes).
 Handles both POSIX paths (`/a/b.c3`) and Windows drive paths (`C:\a\b.c3`).
*>
fn String path_to_uri(Allocator allocator, String file_path) {
	DString out;
	out.init(allocator);
	out.append("file://");
	bool win_drive = file_path.len >= 2 && file_path[1] == ':' && is_ascii_alpha(file_path[0]);
	if (win_drive) {
		out.append_char('/');
	} else if (!file_path.len || (file_path[0] != '/' && file_path[0] != '\\')) {
		out.append_char('/');
	}
	foreach (i, char c : file_path) {
		if (c == '\\') c = '/';
		if (win_drive && i == 1 && c == ':') {
			out.append_char(':');
		} else if (is_uri_unreserved(c) || c == '/') {
			out.append_char(c);
		} else {
			out.appendf("%%%02X", (uint)c);
		}
	}
	String uri = out.copy_str(allocator);
	out.free();
	return uri;
}

<*
 Convert a `file://` URI back into a local file path in `allocator` (percent-decoding `%XX` escapes).
 Non-`file://` inputs are copied verbatim.
*>
fn String uri_to_path(Allocator allocator, String uri) {
	String rest = uri;
	if (rest.starts_with("file://localhost/")) {
		rest = rest[16..];
	} else if (rest.starts_with("file://")) {
		rest = rest[7..];
	} else {
		return uri.copy(allocator);
	}

	DString decoded;
	decoded.init(allocator);
	for (sz i = 0; i < rest.len; i++) {
		if (rest[i] == '%' && i + 2 < rest.len) {
			int hi = hex_digit(rest[i + 1]);
			int lo = hex_digit(rest[i + 2]);
			if (hi >= 0 && lo >= 0) {
				decoded.append_char((char)((hi << 4) | lo));
				i += 2;
				continue;
			}
		}
		decoded.append_char(rest[i]);
	}
	String view = decoded.str_view();
	// Strip leading slash before Windows drive letter (`/C:/...` -> `C:/...`).
	if (view.len >= 3 && view[0] == '/' && is_ascii_alpha(view[1]) && view[2] == ':') {
		view = view[1..];
	}
	String result = view.copy(allocator);
	decoded.free();
	return result;
}

<* Convert a 0-based LSP UTF-16 code unit offset in UTF-8 `line` to a byte offset clamped to `[0, line.len]`. *>
fn sz utf16_col_to_byte(String line, sz utf16_col) {
	if (utf16_col <= 0) return 0;
	sz units = 0;
	sz at = 0;
	while (at < line.len && units < utf16_col) {
		sz n = line.len - at;
		Char32 cp = conv::utf8_to_char32(&line[at], &n) ?? 0xFFFD;
		if (n < 1) n = 1;
		units += cp > 0xFFFF ? 2 : 1;
		at += n;
	}
	return at;
}

<* Convert a UTF-8 byte offset inside `line` to a 0-based LSP UTF-16 code unit offset. *>
fn sz byte_to_utf16_col(String line, sz byte_offset) {
	sz limit = math::clamp(byte_offset, (sz)0, line.len);
	sz units = 0;
	sz at = 0;
	while (at < limit) {
		sz n = limit - at;
		Char32 cp = conv::utf8_to_char32(&line[at], &n) ?? 0xFFFD;
		if (n < 1) n = 1;
		units += cp > 0xFFFF ? 2 : 1;
		at += n;
	}
	return units;
}

<* Build an LSP `initialize` JSON-RPC request payload into `allocator`. *>
fn String build_initialize_request(Allocator allocator, long id, String root_uri) {
	DString out;
	out.init(allocator);
	out.appendf(`{"jsonrpc":"2.0","id":%d,"method":"initialize","params":{"processId":null,"rootUri":`, id);
	if (root_uri.len) {
		jsonrpc::append_json_string(&out, root_uri);
	} else {
		out.append("null");
	}
	out.append(
		`,"capabilities":{"workspace":{"workspaceEdit":{"documentChanges":true}},"textDocument":{"synchronization":{"didSave":true},"completion":{"completionItem":{"snippetSupport":false}},"hover":{"contentFormat":["markdown","plaintext"]},"definition":{"linkSupport":true},"references":{},"rename":{"prepareSupport":false},"codeAction":{"codeActionLiteralSupport":{"codeActionKind":{"valueSet":["","quickfix","refactor","refactor.extract","refactor.inline","refactor.rewrite","source","source.organizeImports"]}}},"signatureHelp":{"signatureInformation":{"documentationFormat":["markdown","plaintext"],"parameterInformation":{"labelOffsetSupport":true}}},"publishDiagnostics":{}}}}}`
	);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `initialized` JSON-RPC notification payload into `allocator`. *>
fn String build_initialized_notification(Allocator allocator) {
	return `{"jsonrpc":"2.0","method":"initialized","params":{}}`.copy(allocator);
}

<* Build an LSP `textDocument/didOpen` JSON-RPC notification payload into `allocator`. *>
fn String build_did_open_notification(Allocator allocator, String uri, String language_id, long version, String text) {
	DString out;
	out.init(allocator);
	out.append(`{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":`);
	jsonrpc::append_json_string(&out, uri);
	out.append(`,"languageId":`);
	jsonrpc::append_json_string(&out, language_id);
	out.appendf(`,"version":%d,"text":`, version);
	jsonrpc::append_json_string(&out, text);
	out.append(`}}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build a full-document LSP `textDocument/didChange` JSON-RPC notification payload into `allocator`. *>
fn String build_did_change_notification(Allocator allocator, String uri, long version, String text) {
	DString out;
	out.init(allocator);
	out.append(`{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":`);
	jsonrpc::append_json_string(&out, uri);
	out.appendf(`,"version":%d},"contentChanges":[{"text":`, version);
	jsonrpc::append_json_string(&out, text);
	out.append(`}]}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `textDocument/didSave` JSON-RPC notification payload into `allocator`. *>
fn String build_did_save_notification(Allocator allocator, String uri) {
	DString out;
	out.init(allocator);
	out.append(`{"jsonrpc":"2.0","method":"textDocument/didSave","params":{"textDocument":{"uri":`);
	jsonrpc::append_json_string(&out, uri);
	out.append(`}}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `textDocument/didClose` JSON-RPC notification payload into `allocator`. *>
fn String build_did_close_notification(Allocator allocator, String uri) {
	DString out;
	out.init(allocator);
	out.append(`{"jsonrpc":"2.0","method":"textDocument/didClose","params":{"textDocument":{"uri":`);
	jsonrpc::append_json_string(&out, uri);
	out.append(`}}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `textDocument/completion` JSON-RPC request payload into `allocator`. *>
fn String build_completion_request(
	Allocator allocator,
	long id,
	String uri,
	LspPosition pos,
	String trigger_char = ""
) {
	DString out;
	out.init(allocator);
	out.appendf(`{"jsonrpc":"2.0","id":%d,"method":"textDocument/completion","params":{"textDocument":{"uri":`, id);
	jsonrpc::append_json_string(&out, uri);
	out.appendf(`},"position":{"line":%d,"character":%d}`, pos.line, pos.character);
	if (trigger_char.len) {
		out.append(`,"context":{"triggerKind":2,"triggerCharacter":`);
		jsonrpc::append_json_string(&out, trigger_char);
		out.append(`}`);
	} else {
		out.append(`,"context":{"triggerKind":1}`);
	}
	out.append(`}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `textDocument/definition` JSON-RPC request payload into `allocator`. *>
fn String build_definition_request(Allocator allocator, long id, String uri, LspPosition pos) {
	return build_position_request(allocator, id, "textDocument/definition", uri, pos);
}

<* Build an LSP `textDocument/hover` JSON-RPC request payload into `allocator`. *>
fn String build_hover_request(Allocator allocator, long id, String uri, LspPosition pos) {
	return build_position_request(allocator, id, "textDocument/hover", uri, pos);
}

<* Build an LSP `textDocument/references` JSON-RPC request payload into `allocator`. *>
fn String build_references_request(
	Allocator allocator,
	long id,
	String uri,
	LspPosition pos,
	bool include_declaration
) {
	String request = build_position_request(tmem, id, "textDocument/references", uri, pos);
	// the position request ends with its params' and the message's braces; the context goes inside the params
	return string::format(
		allocator,
		`%s,"context":{"includeDeclaration":%s}}}`,
		request[:^2],
		include_declaration ? "true" : "false"
	);
}

<* Build an LSP `textDocument/rename` JSON-RPC request payload into `allocator`. *>
fn String build_rename_request(Allocator allocator, long id, String uri, LspPosition pos, String new_name) {
	DString out;
	out.init(allocator);
	out.append(build_position_request(tmem, id, "textDocument/rename", uri, pos)[:^2]);
	out.append(`,"newName":`);
	jsonrpc::append_json_string(&out, new_name);
	out.append(`}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<*
 Build an LSP `textDocument/codeAction` JSON-RPC request payload into `allocator`, for `range` of `uri` with the
 `diagnostics` reported there, which servers read to offer quick fixes.
*>
fn String build_code_action_request(
	Allocator allocator,
	long id,
	String uri,
	LspRange range,
	Diagnostic[] diagnostics
) {
	DString out;
	out.init(allocator);
	out.appendf(`{"jsonrpc":"2.0","id":%d,"method":"textDocument/codeAction","params":{"textDocument":{"uri":`, id);
	jsonrpc::append_json_string(&out, uri);
	out.append(`},"range":`);
	append_range(&out, range);
	out.append(`,"context":{"diagnostics":[`);
	foreach (i, d : diagnostics) {
		if (i) out.append(',');
		out.append(`{"range":`);
		append_range(&out, d.range);
		out.appendf(`,"severity":%d,"message":`, d.severity.ordinal + 1);
		jsonrpc::append_json_string(&out, d.message);
		if (d.source.len) {
			out.append(`,"source":`);
			jsonrpc::append_json_string(&out, d.source);
		}
		out.append('}');
	}
	out.append(`]}}}`);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

<* Build an LSP `textDocument/signatureHelp` JSON-RPC request payload into `allocator`. *>
fn String build_signature_help_request(Allocator allocator, long id, String uri, LspPosition pos) {
	return build_position_request(allocator, id, "textDocument/signatureHelp", uri, pos);
}

<* Build an LSP `shutdown` JSON-RPC request payload into `allocator`. *>
fn String build_shutdown_request(Allocator allocator, long id) {
	return string::format(allocator, `{"jsonrpc":"2.0","id":%d,"method":"shutdown","params":null}`, id);
}

<* Build an LSP `exit` JSON-RPC notification payload into `allocator`. *>
fn String build_exit_notification(Allocator allocator) {
	return `{"jsonrpc":"2.0","method":"exit","params":null}`.copy(allocator);
}

<*
 Decode one JSON-RPC message payload into an `LspEvent` allocated in `allocator`.
 `lookup_kind` indicates which client request `id` belongs to when `payload` is a response.
 Returns `NOT_FOUND` for messages that do not map to an `LspEvent` (such as server log notifications).
*>
fn LspEvent? decode_lsp_message(Allocator allocator, String payload, RequestKind lookup_kind = INITIALIZE) => @pool() {
	Object*? root = json::tparse(payload, JSON);
	if (catch root) return NOT_FOUND~;
	if (!root.is_map()) return NOT_FOUND~;

	bool has_method = root.has_key("method");
	bool has_id = root.has_key("id");

	if (has_method && !has_id) {
		String method = root.get_string("method") ?? "";
		if (method == "textDocument/publishDiagnostics") {
			Object*? params = root.get("params");
			if (try params && params.is_map()) return decode_diagnostics_event(allocator, params);
		}
		return NOT_FOUND~;
	}

	if (has_id && !has_method) {
		long req_id = root.get_long("id") ?? 0;
		if (try err_obj = root.get("error") && !err_obj.is_null()) {
			String msg = err_obj.is_map() ? (err_obj.get_string("message") ?? "LSP request error")
				: "LSP request error";
			return { .kind = ERROR, .request_id = req_id, .error_message = msg.copy(allocator) };
		}
		Object*? result = root.get("result");
		Object* res = result ?? object::new_null();
		switch (lookup_kind) {
			case INITIALIZE: return { .kind = INITIALIZED, .request_id = req_id };
			case COMPLETION: return decode_completion_event(allocator, req_id, res);
			case DEFINITION: return decode_definition_event(allocator, req_id, res);
			case HOVER: return decode_hover_event(allocator, req_id, res);
			case REFERENCES: return decode_references_event(allocator, req_id, res);
			case RENAME: return decode_rename_event(allocator, req_id, res);
			case CODE_ACTION: return decode_code_action_event(allocator, req_id, res);
			case SIGNATURE_HELP: return decode_signature_help_event(allocator, req_id, res);
			case SHUTDOWN: return NOT_FOUND~;
		}
	}
	return NOT_FOUND~;
}

<* How long `stop` lets a server run by `run` exit on its own after `exit` before it is killed. *>
const Duration STOP_GRACE = 300 * time::MS;

<*
 Run `command` as a stdio language server for the entity of this context, rooted at `root_dir`, and send `initialize`:
 `self.lsp = lsp::run(cx, { "ccu-lsp" }, root, &Workspace.lsp_output)!`, where
 `fn void Workspace.lsp_output(&self, Cx* cx, ProcessOutput output)` hands each output to `receive`. `cwd` is the
 folder the server runs in (the app's when empty), and `env` holds entries such as "NAME=value" added to the app's
 environment. The server is killed when the entity is released. Release the client with `stop`.
*>
macro LspClient*? run(
	Cx* cx,
	String[] command,
	String root_dir,
	method,
	String cwd = "",
	String[] env = { },
	Allocator allocator = mem
) {
	if (!command.len) return START_FAILED~;
	ProcessId? id = cx.run_process({ .args = command, .cwd = cwd, .env = env, .raw_stdout = true }, method);
	if (catch id) return START_FAILED~;
	return attach(qbui::app_of(cx), id, root_dir, allocator);
}

<*
 Make a client for the language server that `app` runs as `id`, started with `raw_stdout`, and send `initialize`; `run`
 calls it. The process's outputs go to `receive`. Ends the process and fails when `initialize` cannot be sent.
*>
fn LspClient*? attach(App* app, ProcessId id, String root_dir, Allocator allocator = mem) {
	LspClient*? client = new_client(root_dir, allocator);
	if (catch err = client) {
		app.end_process(id);
		return err~;
	}
	client.app = app;
	client.process_id = id;
	if (catch send_initialize(client)) {
		logging::error("cannot send initialize to the language server");
		client.stop();
		return START_FAILED~;
	}
	return client;
}

<*
 Hand one output of the server's process, as the method given to `run` gets it, to the client, and append the events
 it makes to `out`: the server's messages decoded, a STDERR event for each line of its standard error, and
 SERVER_EXITED when it exits. Outputs of other processes are ignored. Returns true when an event was appended.
*>
fn bool LspClient.receive(&self, ProcessOutput output, List{LspEvent}* out) {
	if (!self || !self.app || output.id != self.process_id) return false;
	sz before = out.len();
	switch (output.kind) {
		case STDOUT:
			self.reader.feed(output.text);
			while (true) {
				String? frame = self.reader.next_frame(&self.wire_alloc);
				if (catch err = frame) {
					if (err == NOT_FOUND) break;
					logging::warn("dropped what the language server wrote: %s", err);
					self.reader.free();
					self.reader.init(&self.wire_alloc);
					break;
				}
				handle_incoming_frame(self, frame, out);
				frame.free(&self.wire_alloc);
			}
		case STDERR:
			out.push({ .kind = STDERR, .line = output.text.copy(self.allocator) });
		case EXITED:
			if (!self.exit_reported) out.push({ .kind = SERVER_EXITED });
			self.exit_reported = true;
	}
	return out.len() > before;
}

<*
 Spawn `command` as a stdio language server rooted at `root_dir` and send the initial LSP `initialize` request.
 Caller drives reads via `read_next_frame` (e.g. on a worker thread through `Handle.spawn`) and decodes each
 frame on the owner thread via `process_frame`. Release with `stop`. Its standard error is read and dropped, and
 `stop` waits up to 300 ms for the server to exit: `run` forwards it and does not wait.
*>
fn LspClient*? start(String[] command, String root_dir, Allocator allocator = mem) @deprecated("use lsp::run") {
	if (!command.len) return START_FAILED~;
	Process? proc = process::spawn(
		command,
		options: SpawnOptions.INHERIT_ENV | SpawnOptions.NO_WINDOW,
		in: process::CAPTURE,
		out: process::CAPTURE,
		err: process::CAPTURE
	);
	if (catch err = proc) {
		logging::error("cannot start language server %s: %s", command[0], err);
		return START_FAILED~;
	}

	LspClient*? client = new_client(root_dir, allocator);
	if (catch err = client) {
		(void)proc.terminate();
		(void)proc.destroy();
		return err~;
	}
	client.process = proc;
	if (@ok(client.stderr_thread.create(&stderr_drain_main, client))) {
		client.stderr_started = true;
	}

	if (catch send_initialize(client)) {
		logging::error("cannot send initialize to language server %s", command[0]);
		client.stop();
		return START_FAILED~;
	}
	return client;
}

<*
 Shut down the language server: send `shutdown` and `exit`, and free `self`. A server from `run` is killed by its
 process's thread if it has not exited after STOP_GRACE, and `stop` returns at once. One from `start` is waited for,
 up to 300 ms, with any in-flight `read_next_frame` call. Call on the owner thread. Outputs of the process can still
 arrive after it: drop them instead of passing them to the freed client.
*>
fn void LspClient.stop(&self) {
	if (!self) return;
	self.read_lock.@in_lock() {
		self.stopping = true;
	};
	@pool() {
		long shut_id = self.next_id++;
		String shut = build_shutdown_request(tmem, shut_id);
		(void)send_raw(self, shut);
		String exit_msg = build_exit_notification(tmem);
		(void)send_raw(self, exit_msg);
	};
	if (self.app) {
		self.app.end_process(self.process_id, STOP_GRACE);
	} else {
		end_started_process(self);
	}
	free_client(self);
}

fn LspClient*? new_client(String root_dir, Allocator allocator) @private {
	LspClient* client = alloc::new(allocator, LspClient);
	client.allocator = allocator;
	client.next_id = 1;
	if (catch client.read_lock.init()) {
		alloc::free(allocator, client);
		return START_FAILED~;
	}
	if (catch client.read_done.init()) {
		client.read_lock.destroy();
		alloc::free(allocator, client);
		return START_FAILED~;
	}
	client.reader.init(&client.wire_alloc);
	client.pending.init(allocator);
	client.trigger_chars.init(allocator);
	client.root_uri = root_dir.len ? path_to_uri(allocator, root_dir) : (String) { };
	return client;
}

// Wait up to 300 ms for a server from `start` to exit, kill it if it has not, and wait for the reads in flight.
fn void end_started_process(LspClient* self) @private {
	for (int i = 0; i < 30; i++) {
		bool alive = self.process.is_running() ?? false;
		if (!alive) break;
		thread::sleep_ms(10);
	}
	if (self.process.is_running() ?? false) {
		(void)self.process.terminate();
		(void)self.process.join();
	}

	// Wait until any worker thread inside `read_next_frame` has observed EOF and exited.
	self.read_lock.@in_lock() {
		while (self.reading) (void)self.read_done.wait(&self.read_lock);
	};
	if (self.stderr_started) (void)self.stderr_thread.join();
	(void)self.process.destroy();
}

fn void free_client(LspClient* self) @private {
	self.reader.free();
	self.pending.free();
	foreach (tc : self.trigger_chars) tc.free(self.allocator);
	self.trigger_chars.free();
	if (self.root_uri.ptr) self.root_uri.free(self.allocator);
	(void)self.read_done.destroy();
	self.read_lock.destroy();
	Allocator a = self.allocator;
	alloc::free(a, self);
}

<* Whether the server has replied to `initialize` and is still running. *>
fn bool LspClient.is_ready(&self) => self && self.initialized && !self.exit_reported;

<* Whether `ch` is a completion trigger character advertised by the server (e.g. `.` or `:`). *>
fn bool LspClient.is_trigger_char(&self, String ch) {
	if (!self || !ch.len) return false;
	foreach (tc : self.trigger_chars) {
		if (tc == ch) return true;
	}
	return false;
}

<* Send `textDocument/didOpen` for `uri` with `language_id`, `version` and full `text`. *>
fn void? LspClient.did_open(&self, String uri, String language_id, long version, String text) {
	@pool() {
		String body = build_did_open_notification(tmem, uri, language_id, version, text);
		send_raw(self, body)!;
	};
}

<* Send a full-text `textDocument/didChange` notification for `uri` at `version`. *>
fn void? LspClient.did_change(&self, String uri, long version, String text) {
	@pool() {
		String body = build_did_change_notification(tmem, uri, version, text);
		send_raw(self, body)!;
	};
}

<* Send `textDocument/didSave` for `uri`. *>
fn void? LspClient.did_save(&self, String uri) {
	@pool() {
		String body = build_did_save_notification(tmem, uri);
		send_raw(self, body)!;
	};
}

<* Send `textDocument/didClose` for `uri`. *>
fn void? LspClient.did_close(&self, String uri) {
	@pool() {
		String body = build_did_close_notification(tmem, uri);
		send_raw(self, body)!;
	};
}

<* Send `textDocument/completion` at `pos` in `uri` and return its JSON-RPC request id. *>
fn long? LspClient.request_completion(&self, String uri, LspPosition pos, String trigger_char = "") {
	long id = self.next_id++;
	self.pending.set(id, COMPLETION);
	@pool() {
		String body = build_completion_request(tmem, id, uri, pos, trigger_char);
		if (catch err = send_raw(self, body)) {
			(void)self.pending.remove(id);
			return err~;
		}
	};
	return id;
}

<* Send `textDocument/definition` at `pos` in `uri` and return its JSON-RPC request id. *>
fn long? LspClient.request_definition(&self, String uri, LspPosition pos) {
	long id = self.next_id++;
	self.pending.set(id, DEFINITION);
	@pool() {
		String body = build_definition_request(tmem, id, uri, pos);
		if (catch err = send_raw(self, body)) {
			(void)self.pending.remove(id);
			return err~;
		}
	};
	return id;
}

<* Send `textDocument/hover` at `pos` in `uri` and return its JSON-RPC request id. *>
fn long? LspClient.request_hover(&self, String uri, LspPosition pos) {
	long id = self.next_id++;
	self.pending.set(id, HOVER);
	@pool() {
		String body = build_hover_request(tmem, id, uri, pos);
		if (catch err = send_raw(self, body)) {
			(void)self.pending.remove(id);
			return err~;
		}
	};
	return id;
}

<*
 Send `textDocument/references` for the symbol at `pos` in `uri`, with its declaration when `include_declaration`,
 and return its JSON-RPC request id; the answer is a REFERENCES event with `locations`.
*>
fn long? LspClient.request_references(&self, String uri, LspPosition pos, bool include_declaration = true) {
	@pool() {
		return send_request(
			self,
			REFERENCES,
			build_references_request(tmem, self.next_id, uri, pos, include_declaration)
		);
	};
}

<*
 Send `textDocument/rename` of the symbol at `pos` in `uri` to `new_name` and return its JSON-RPC request id; the
 answer is a RENAME event whose `edits` make the rename, which the app applies.
*>
fn long? LspClient.request_rename(&self, String uri, LspPosition pos, String new_name) {
	@pool() {
		return send_request(self, RENAME, build_rename_request(tmem, self.next_id, uri, pos, new_name));
	};
}

<*
 Send `textDocument/codeAction` for `range` in `uri`, with the `diagnostics` reported there, and return its JSON-RPC
 request id; the answer is a CODE_ACTION event with `actions`.
*>
fn long? LspClient.request_code_action(&self, String uri, LspRange range, Diagnostic[] diagnostics = { }) {
	@pool() {
		return send_request(self, CODE_ACTION, build_code_action_request(tmem, self.next_id, uri, range, diagnostics));
	};
}

<*
 Send `textDocument/signatureHelp` at `pos` in `uri` and return its JSON-RPC request id; the answer is a
 SIGNATURE_HELP event with `signature_help`.
*>
fn long? LspClient.request_signature_help(&self, String uri, LspPosition pos) {
	@pool() {
		return send_request(self, SIGNATURE_HELP, build_signature_help_request(tmem, self.next_id, uri, pos));
	};
}

<*
 Block until one complete `Content-Length` framed JSON payload arrives from the server's stdout, returning it
 allocated in `self.wire_alloc` (consume with `process_frame` or `free_raw_frame`), or empty on EOF / shutdown.
 Intended to run on a worker thread (one call in flight at a time, e.g. via `Handle.spawn`).
*>
fn String LspClient.read_next_frame(&self) @deprecated("use lsp::run and LspClient.receive") {
	bool aborted = false;
	self.read_lock.@in_lock() {
		if (self.stopping) {
			aborted = true;
		} else {
			self.reading = true;
		}
	};
	if (aborted) return (String) { };
	defer {
		self.read_lock.@in_lock() {
			self.reading = false;
			(void)self.read_done.broadcast();
		};
	}

	if (try ready = self.reader.next_frame(&self.wire_alloc)) {
		if (is_stopping(self)) {
			ready.free(&self.wire_alloc);
			return (String) { };
		}
		return ready;
	}

	char[4096] chunk;
	while (!is_stopping(self)) {
		sz? n = self.process.read_stdout(&chunk[0], chunk.len);
		if (catch n) return (String) { };
		if (n <= 0) return (String) { };
		self.reader.feed(chunk[:n]);
		String? frame = self.reader.next_frame(&self.wire_alloc);
		if (try frame) {
			if (is_stopping(self)) {
				frame.free(&self.wire_alloc);
				return (String) { };
			}
			return frame;
		}
		if (@catch(frame) != NOT_FOUND) return (String) { };
	}
	return (String) { };
}

<*
 Decode one raw frame returned by `read_next_frame` on the owner thread, freeing `raw_frame`, updating client
 state (sending `initialized` or replying to server requests), and appending any decoded `LspEvent` to `out`.
 An empty `raw_frame` marks EOF and appends `SERVER_EXITED`. Returns true when an event was appended.
*>
fn bool LspClient.process_frame(
	&self,
	String raw_frame,
	List{LspEvent}* out
) @deprecated("use lsp::run and LspClient.receive") {
	if (!raw_frame.len) {
		free_raw_frame(raw_frame);
		if (!self.exit_reported) {
			self.exit_reported = true;
			out.push({ .kind = SERVER_EXITED });
			return true;
		}
		return false;
	}
	defer free_raw_frame(raw_frame);
	return handle_incoming_frame(self, raw_frame, out);
}

fn bool is_stopping(LspClient* self) @private {
	bool stop = false;
	self.read_lock.@in_lock() {
		stop = self.stopping;
	};
	return stop;
}

fn void? send_initialize(LspClient* self) @private {
	long id = self.next_id++;
	self.pending.set(id, INITIALIZE);
	@pool() {
		String body = build_initialize_request(tmem, id, self.root_uri);
		send_raw(self, body)!;
	};
}

// Send `body`, a request with the next id, and remember its kind for its answer.
fn long? send_request(LspClient* self, RequestKind kind, String body) @private {
	long id = self.next_id++;
	self.pending.set(id, kind);
	if (catch err = send_raw(self, body)) {
		(void)self.pending.remove(id);
		return err~;
	}
	return id;
}

fn void? send_raw(LspClient* self, String body) @private {
	@pool() {
		String wire = jsonrpc::frame_message(tmem, body);
		if (self.app) {
			if (catch self.app.write_process(self.process_id, wire)) return WRITE_FAILED~;
			return;
		}
		sz? written = self.process.write_stdin((char[])wire);
		if (catch written) return WRITE_FAILED~;
		if (written != wire.len) return WRITE_FAILED~;
	};
}

fn bool handle_incoming_frame(LspClient* self, String payload, List{LspEvent}* out) @private {
	@pool() {
		Object*? root = json::tparse(payload, JSON);
		if (catch root) return false;
		if (!root.is_map()) return false;

		bool has_method = root.has_key("method");
		bool has_id = root.has_key("id");

		// Server-to-client request: reply with null result so the server does not stall.
		if (has_method && has_id) {
			long srv_id = root.get_long("id") ?? 0;
			String reply = string::tformat(`{"jsonrpc":"2.0","id":%d,"result":null}`, srv_id);
			(void)send_raw(self, reply);
			return false;
		}

		RequestKind kind = INITIALIZE;
		if (has_id && !has_method) {
			long req_id = root.get_long("id") ?? 0;
			RequestKind? tracked = self.pending.get(req_id);
			if (catch tracked) return false;
			kind = tracked;
			(void)self.pending.remove(req_id);
			if (kind == INITIALIZE) {
				extract_server_capabilities(self, root);
				self.initialized = true;
				String notif = build_initialized_notification(tmem);
				(void)send_raw(self, notif);
			}
		}

		LspEvent? ev = decode_lsp_message(self.allocator, payload, kind);
		if (catch ev) return false;
		out.push(ev);
		return true;
	};
}

fn void extract_server_capabilities(LspClient* self, Object* root) @private {
	Object*? res = root.get("result");
	if (catch res) return;
	if (!res.is_map()) return;
	Object*? caps = res.get("capabilities");
	if (catch caps) return;
	if (!caps.is_map()) return;
	Object*? comp = caps.get("completionProvider");
	if (catch comp) return;
	if (!comp.is_map()) return;
	Object*? chars = comp.get("triggerCharacters");
	if (catch chars) return;
	if (!chars.is_array()) return;

	foreach (tc : self.trigger_chars) tc.free(self.allocator);
	self.trigger_chars.clear();
	for (sz i = 0; i < chars.get_len(); i++) {
		if (try s = chars.get_string_at(i) && s.len) {
			self.trigger_chars.push(s.copy(self.allocator));
		}
	}
}

fn int stderr_drain_main(void* arg) @private {
	LspClient* self = arg;
	char[1024] buf;
	while (true) {
		sz? n = self.process.read_stderr(&buf[0], buf.len);
		if (catch n) break;
		if (n <= 0) break;
	}
	return 0;
}

fn String build_position_request(Allocator allocator, long id, String method, String uri, LspPosition pos) @private {
	DString out;
	out.init(allocator);
	out.appendf(`{"jsonrpc":"2.0","id":%d,"method":"%s","params":{"textDocument":{"uri":`, id, method);
	jsonrpc::append_json_string(&out, uri);
	out.appendf(`},"position":{"line":%d,"character":%d}}}`, pos.line, pos.character);
	String result = out.copy_str(allocator);
	out.free();
	return result;
}

fn LspEvent decode_diagnostics_event(Allocator allocator, Object* params) @private {
	LspEvent ev = { .kind = DIAGNOSTICS, .uri = copy_str(allocator, params.get_string("uri") ?? "") };
	ev.diagnostics.init(allocator);
	Object*? arr = params.get("diagnostics");
	if (try arr && arr.is_array()) {
		for (sz i = 0; i < arr.get_len(); i++) {
			Object* item = arr.get_at(i);
			if (!item || !item.is_map()) continue;
			int sev = item.get_int("severity") ?? 1;
			DiagnosticSeverity severity = DiagnosticSeverity.ERROR;
			switch (sev) {
				case 1: severity = ERROR;
				case 2: severity = WARNING;
				case 3: severity = INFORMATION;
				case 4: severity = HINT;
				default: severity = ERROR;
			}
			LspRange rng;
			if (try r = item.get("range")) rng = parse_range(r);
			ev.diagnostics.push(
				{
					.range = rng,
					.severity = severity,
					.source = copy_str(allocator, item.get_string("source") ?? ""),
					.message = copy_str(allocator, item.get_string("message") ?? ""),
				}
			);
		}
	}
	return ev;
}

fn LspEvent decode_completion_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = COMPLETION, .request_id = req_id };
	ev.completions.init(allocator);
	Object* items = null;
	if (result.is_array()) {
		items = result;
	} else if (result.is_map()) {
		if (try arr = result.get("items") && arr.is_array()) items = arr;
	}
	if (!items) return ev;

	for (sz i = 0; i < items.get_len(); i++) {
		Object* item = items.get_at(i);
		if (!item || !item.is_map()) continue;
		String label = item.get_string("label") ?? "";
		if (!label.len) continue;
		CompletionItem ci = {
			.label = label.copy(allocator),
			.detail = copy_str(allocator, item.get_string("detail") ?? ""),
			.documentation = parse_documentation(allocator, item),
			.insert_text = copy_str(allocator, item.get_string("insertText") ?? ""),
			.kind = item.get_int("kind") ?? 0,
		};
		if (try te = item.get("textEdit") && te.is_map()) {
			if (try new_text = te.get_string("newText")) {
				ci.has_text_edit = true;
				ci.text_edit_new_text = new_text.copy(allocator);
				if (try rng = te.get("range")) {
					ci.text_edit_range = parse_range(rng);
				} else if (try ins = te.get("insert")) {
					ci.text_edit_range = parse_range(ins);
				}
			}
		}
		ev.completions.push(ci);
	}
	return ev;
}

fn LspEvent decode_definition_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = DEFINITION, .request_id = req_id };
	ev.locations.init(allocator);
	if (result.is_null()) return ev;
	if (result.is_map()) {
		push_location(allocator, result, &ev.locations);
		return ev;
	}
	if (result.is_array()) {
		for (sz i = 0; i < result.get_len(); i++) {
			Object* item = result.get_at(i);
			if (item && item.is_map()) push_location(allocator, item, &ev.locations);
		}
	}
	return ev;
}

fn void push_location(Allocator allocator, Object* obj, List{LspLocation}* out) @private {
	if (try uri = obj.get_string("uri")) {
		LspRange rng;
		if (try r = obj.get("range")) rng = parse_range(r);
		out.push({ .uri = uri.copy(allocator), .range = rng });
		return;
	}
	if (try uri = obj.get_string("targetUri")) {
		LspRange rng;
		if (try r = obj.get("targetSelectionRange")) {
			rng = parse_range(r);
		} else if (try r2 = obj.get("targetRange")) {
			rng = parse_range(r2);
		}
		out.push({ .uri = uri.copy(allocator), .range = rng });
	}
}

fn LspEvent decode_hover_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = HOVER, .request_id = req_id };
	if (!result.is_map()) return ev;
	if (try rng = result.get("range") && rng.is_map()) {
		ev.hover.has_range = true;
		ev.hover.range = parse_range(rng);
	}
	if (try contents = result.get("contents")) {
		ev.hover.contents = parse_hover_contents(allocator, contents);
	}
	return ev;
}

fn LspEvent decode_references_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = decode_definition_event(allocator, req_id, result);
	ev.kind = REFERENCES;
	return ev;
}

fn LspEvent decode_rename_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = RENAME, .request_id = req_id };
	ev.edits.init(allocator);
	push_workspace_edit(allocator, result, &ev.edits);
	return ev;
}

// Append the changes of a WorkspaceEdit, given as `changes` or as `documentChanges`, to `out`.
fn void push_workspace_edit(Allocator allocator, Object* edit, List{TextEdit}* out) @private {
	if (!edit || !edit.is_map()) return;
	if (try docs = edit.get("documentChanges") && docs.is_array()) {
		for (sz i = 0; i < docs.get_len(); i++) {
			Object* doc = docs.get_at(i);
			if (!doc || !doc.is_map()) continue;
			// shortcut: creating, renaming and deleting files are left out; add them when an app's rename moves files
			Object*? text_document = doc.get("textDocument");
			if (catch text_document) continue;
			String uri = text_document.get_string("uri") ?? "";
			if (try edits = doc.get("edits")) push_text_edits(allocator, uri, edits, out);
		}
		return;
	}
	if (try changes = edit.get("changes") && changes.is_map()) {
		changes.map.@each(; String uri, Object* edits) {
			push_text_edits(allocator, uri, edits, out);
		};
	}
}

fn void push_text_edits(Allocator allocator, String uri, Object* edits, List{TextEdit}* out) @private {
	if (!uri.len || !edits.is_array()) return;
	for (sz i = 0; i < edits.get_len(); i++) {
		Object* e = edits.get_at(i);
		if (!e || !e.is_map()) continue;
		LspRange rng;
		if (try r = e.get("range")) rng = parse_range(r);
		out.push(
			{ .uri = uri.copy(allocator), .range = rng, .new_text = copy_str(allocator, e.get_string("newText") ?? "") }
		);
	}
}

fn LspEvent decode_code_action_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = CODE_ACTION, .request_id = req_id };
	ev.actions.init(allocator);
	if (!result.is_array()) return ev;
	for (sz i = 0; i < result.get_len(); i++) {
		Object* item = result.get_at(i);
		// shortcut: actions that only run a command on the server, or that need codeAction/resolve for their edit, are
		// left out; add workspace/executeCommand and resolving when an app offers such actions
		if (!item || !item.is_map() || !item.has_key("edit")) continue;
		CodeAction action = {
			.title = copy_str(allocator, item.get_string("title") ?? ""),
			.kind = copy_str(allocator, item.get_string("kind") ?? ""),
			.preferred = item.get_bool("isPreferred") ?? false,
		};
		action.edits.init(allocator);
		push_workspace_edit(allocator, item.get("edit") ?? null, &action.edits);
		ev.actions.push(action);
	}
	return ev;
}

fn LspEvent decode_signature_help_event(Allocator allocator, long req_id, Object* result) @private {
	LspEvent ev = { .kind = SIGNATURE_HELP, .request_id = req_id };
	ev.signature_help.signatures.init(allocator);
	if (!result.is_map()) return ev;
	ev.signature_help.active_signature = (sz)(result.get_long("activeSignature") ?? 0);
	ev.signature_help.active_parameter = (sz)(result.get_long("activeParameter") ?? 0);
	Object*? signatures = result.get("signatures");
	if (catch signatures) return ev;
	if (!signatures.is_array()) return ev;
	for (sz i = 0; i < signatures.get_len(); i++) {
		Object* item = signatures.get_at(i);
		if (!item || !item.is_map()) continue;
		String label = item.get_string("label") ?? "";
		Signature sig = {
			.label = copy_str(allocator, label),
			.documentation = parse_documentation(allocator, item),
		};
		sig.parameters.init(allocator);
		if (try params = item.get("parameters") && params.is_array()) {
			for (sz j = 0; j < params.get_len(); j++) {
				Object* param = params.get_at(j);
				if (param && param.is_map()) sig.parameters.push(parameter_label(allocator, label, param));
			}
		}
		ev.signature_help.signatures.push(sig);
	}
	return ev;
}

// A parameter's label: a string, or UTF-16 offsets [start, end] into the signature's label.
fn String parameter_label(Allocator allocator, String signature, Object* param) @private {
	Object*? label = param.get("label");
	if (catch label) return (String) { };
	if (label.is_string()) return copy_str(allocator, label.s);
	if (!label.is_array() || label.get_len() != 2) return (String) { };
	sz start = utf16_col_to_byte(signature, (sz)(label.get_long_at(0) ?? 0));
	sz end = utf16_col_to_byte(signature, (sz)(label.get_long_at(1) ?? 0));
	return end > start ? signature[start:end - start].copy(allocator) : (String) { };
}

fn void append_range(DString* out, LspRange range) @private {
	out.appendf(
		`{"start":{"line":%d,"character":%d},"end":{"line":%d,"character":%d}}`,
		range.start.line,
		range.start.character,
		range.end.line,
		range.end.character
	);
}

fn String parse_hover_contents(Allocator allocator, Object* contents) @private {
	if (contents.is_string()) return contents.s.copy(allocator);
	if (contents.is_map()) {
		String val = contents.get_string("value") ?? "";
		String lang = contents.get_string("language") ?? "";
		if (lang.len && val.len) return string::format(allocator, "```%s\n%s\n```", lang, val);
		return copy_str(allocator, val);
	}
	if (contents.is_array()) {
		DString out;
		out.init(allocator);
		for (sz i = 0; i < contents.get_len(); i++) {
			Object* part = contents.get_at(i);
			if (!part) continue;
			String piece = parse_hover_contents(tmem, part);
			if (!piece.len) continue;
			if (out.len()) out.append("\n\n");
			out.append(piece);
		}
		String joined = out.len() ? out.copy_str(allocator) : (String) { };
		out.free();
		return joined;
	}
	return (String) { };
}

fn String parse_documentation(Allocator allocator, Object* item) @private {
	Object*? doc = item.get("documentation");
	if (catch doc) return (String) { };
	if (doc.is_string()) return copy_str(allocator, doc.s);
	if (doc.is_map()) return copy_str(allocator, doc.get_string("value") ?? "");
	return (String) { };
}

fn LspRange parse_range(Object* obj) @private {
	LspRange rng;
	if (!obj || !obj.is_map()) return rng;
	if (try s = obj.get("start") && s.is_map()) {
		rng.start.line = (sz)(s.get_long("line") ?? 0);
		rng.start.character = (sz)(s.get_long("character") ?? 0);
	}
	if (try e = obj.get("end") && e.is_map()) {
		rng.end.line = (sz)(e.get_long("line") ?? 0);
		rng.end.character = (sz)(e.get_long("character") ?? 0);
	}
	return rng;
}

fn String copy_str(Allocator allocator, String s) @private => s.len ? s.copy(allocator) : (String) { };

fn bool is_ascii_alpha(char c) @private => (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');

fn bool is_uri_unreserved(char c) @private {
	return is_ascii_alpha(c) || (c >= '0' && c <= '9') || c == '-' || c == '.' || c == '_' || c == '~';
}

fn int hex_digit(char c) @private {
	if (c >= '0' && c <= '9') return (int)(c - '0');
	if (c >= 'a' && c <= 'f') return (int)(c - 'a' + 10);
	if (c >= 'A' && c <= 'F') return (int)(c - 'A' + 10);
	return -1;
}
