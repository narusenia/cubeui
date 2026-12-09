// A chat with a scripted agent: it thinks, reads a file with a tool and streams its reply, to show the kit's
// components for agents. Nothing leaves the app; the agent's words are fixed.
module agent_chat;
import qbui, qbui::kit, qbui::entity, markdown, std::time, std::collections::list;

const String REASONING = "The user asked a question. Reading the project's README first will ground the answer.";
const String REPLY = "qbui draws its interface on the **GPU** and lays it out with *flexbox*. Views are entities that render an "
	"element tree each frame they change, so state lives in plain structs.\n\n"
	"## What this chat uses\n\n"
	"- a `kit::@transcript` that follows the newest message\n"
	"- a prompt that grows with its lines\n"
	"- [x] collapsible reasoning and a card for each tool call\n"
	"- [ ] your own agent behind it\n\n"
	"```c3\n"
	"kit::@markdown(cx, &reply.doc; sz block) {\n"
	"\tkit::icon_button(cx, copy, cx.on_click(&Chat.copy, block));\n"
	"};\n"
	"```\n\n"
	"| Part | Where |\n"
	"|------|-------|\n"
	"| Parser | `libs/markdown` |\n"
	"| View | `kit::@markdown` |\n";

<* How many characters of the reply arrive at each step of the stream, and how often. *>
const int STREAM_CHARS = 3;
const Duration STREAM_STEP = 30 * time::MS;
const Duration THINK_TIME = 900 * time::MS;
const Duration TOOL_TIME = 1100 * time::MS;

<* The part of README.md the agent proposes to change, and what it proposes. *>
const String EDIT_BEFORE = "# qbui\n\n"
	"A GPU-accelerated UI library for C3.\n\n"
	"## Examples\n\n"
	"- hello\n"
	"- counter\n"
	"- components\n"
	"- editor\n"
	"- tasks\n"
	"- chart\n\n"
	"Run one with `c3ro run -p hello`.\n";
const String EDIT_AFTER = "# qbui\n\n"
	"A GPU-accelerated UI library for C3, in the spirit of gpui.\n\n"
	"## Examples\n\n"
	"- hello\n"
	"- counter\n"
	"- components\n"
	"- editor\n"
	"- tasks\n"
	"- chart\n"
	"- agent_chat: a chat with a scripted agent\n\n"
	"Run one with `c3ro run -p hello`.\n";

<* Fonts tried in turn for code, one for each system. *>
const String[*] MONOSPACE = { "Menlo", "DejaVu Sans Mono", "Consolas" };

<* A model's context, in characters, for the meter in the header. *>
const float CONTEXT_LIMIT = 4000;

enum Role {
	USER,
	AGENT,
}

<* Where the agent's reply stands. *>
enum Stage {
	THINKING,
	READING, // its tool call runs
	WRITING, // the reply streams in
	FINISHED,
}

<* One message of the transcript. *>
struct Message {
	Role role;
	DString text; // the user's
	markdown::Document doc; // the agent's, appended to as it streams
	Stage stage; // of an agent's reply
	bool reasoning_open;
	Measure reasoning;
	bool tool_open;
	Measure tool;
	Duration tool_took;
	bool proposed; // the agent proposed `edit`
	entity::Handle{kit::DiffView} edit;
	bool edit_open;
	Measure edit_size;
}

<* What the agent's timers tell the chat. *>
enum AgentMsg {
	THOUGHT,
	READ,
	STREAM,
}

<* The chat: its messages, the transcript and prompt components, and the agent's progress through its reply. *>
struct Chat {
	List{Message} messages;
	entity::Handle{kit::Transcript} transcript;
	entity::Handle{kit::PromptInput} prompt;
	sz streamed; // bytes of REPLY shown so far
	TimerId timer; // the agent's next step, 0 when it rests
	sz used; // characters in the conversation, for the context meter
	FontId mono; // for code; 0 when none of MONOSPACE is installed
}

fn Chat new_chat(App* app) {
	Chat c = {
		.transcript = entity::create(app, kit::transcript(60)),
		.prompt = entity::create(app, kit::prompt_input(app, "Ask the agent about qbui")),
	};
	c.messages.init(mem);
	foreach (name : MONOSPACE) {
		if (try id = app.add_system_font(name)) {
			c.mono = id;
			break;
		}
	}
	return c;
}

fn void Chat.free(&self) {
	foreach (&m : self.messages) {
		m.text.free();
		m.doc.free();
	}
	self.messages.free();
}

fn Message* Chat.reply(&self) => &self.messages[self.messages.len() - 1];

fn void Chat.set_running(&self, Cx* cx, bool running) {
	self.prompt.get(cx)!!.running = running;
	self.prompt.notify(cx);
}

// The user sent a prompt: show it, and start the agent's reply.
fn void Chat.sent(&self, Cx* cx) {
	kit::PromptInput* p = self.prompt.get(cx)!!;
	Message asked = { .role = USER };
	asked.text.init(mem);
	asked.doc = markdown::document();
	asked.text.append(p.sent);
	foreach (path : p.sent_attachments) asked.text.appendf("\n📎 %s", path);
	self.used += asked.text.len();
	self.messages.push(asked);

	Message reply = { .role = AGENT, .stage = THINKING, .doc = markdown::document() };
	reply.text.init(mem);
	self.messages.push(reply);
	self.streamed = 0;
	self.set_running(cx, true);
	self.timer = entity::current{Chat}(cx).send_after(cx, THINK_TIME, AgentMsg.THOUGHT);
}

// The user pressed stop: end the reply where it is.
fn void Chat.stop(&self, Cx* cx) {
	if ((ulong)self.timer) cx.cancel_timer(self.timer);
	self.timer = (TimerId)0;
	Message* reply = self.reply();
	if (reply.stage != WRITING || self.streamed == 0) reply.doc.append("*Stopped.*");
	reply.stage = FINISHED;
	self.set_running(cx, false);
}

fn void Chat.update(&self, Cx* cx, AgentMsg msg) {
	Message* reply = self.reply();
	switch (msg) {
		case THOUGHT:
			reply.stage = READING;
			self.timer = entity::current{Chat}(cx).send_after(cx, TOOL_TIME, AgentMsg.READ);
		case READ:
			reply.stage = WRITING;
			reply.tool_took = TOOL_TIME;
			self.timer = entity::current{Chat}(cx).send_every(cx, STREAM_STEP, AgentMsg.STREAM);
		case STREAM:
			sz end = self.streamed;
			for (int i = 0; i < STREAM_CHARS && end < REPLY.len; i++) {
				end++;
				while (end < REPLY.len && (REPLY[end] & 0xC0) == 0x80) end++; // whole UTF-8 characters
			}
			reply.doc.append(REPLY[self.streamed:end - self.streamed]);
			self.used += end - self.streamed;
			self.streamed = end;
			if (end < REPLY.len) return;
			cx.cancel_timer(self.timer);
			self.timer = (TimerId)0;
			reply.stage = FINISHED;
			reply.proposed = true;
			reply.edit = entity::create(cx, kit::diff_view(EDIT_BEFORE, EDIT_AFTER, context: 2, font: self.mono));
			reply.edit_open = true;
			self.set_running(cx, false);
	}
}

// A change of the proposed edit was accepted or rejected: its card shows the state.
fn void Chat.decided(&self, Cx* cx) {
}

// How the proposed edit stands: waiting while a change is undecided, then done if any was accepted.
fn kit::ToolState edit_state(kit::DiffView* view) {
	bool accepted = false;
	foreach (h : view.diff.hunks) {
		if (h.state == PENDING) return WAITING;
		accepted = accepted || h.state == ACCEPTED;
	}
	return accepted ? DONE : FAILED;
}

fn void Chat.toggle_edit(&self, Cx* cx, sz row) {
	Message* m = &self.messages[row];
	m.edit_open = !m.edit_open;
}

<* A code block of a message: the message's row and the block's index in its document. *>
struct CodeBlock {
	sz row;
	sz block;
}

fn void Chat.copy(&self, Cx* cx, CodeBlock code) {
	cx.copy(self.messages[code.row].doc.blocks[code.block].content.text);
}

fn void Chat.toggle_reasoning(&self, Cx* cx, sz row) {
	Message* m = &self.messages[row];
	m.reasoning_open = !m.reasoning_open;
}

fn void Chat.toggle_tool(&self, Cx* cx, sz row) {
	Message* m = &self.messages[row];
	m.tool_open = !m.tool_open;
}

fn void Chat.message(&self, Cx* cx, sz row) {
	Theme* t = cx.theme();
	Message* m = &self.messages[row];
	if (m.role == USER) {
		cx.@div({ .flex = ROW, .justify = END, .pt = t.space * 4, .pl = t.space * 16 }) {
			Style bubble = { .px = t.space * 3, .py = t.space * 2, .rounded = t.radius.lg, .bg = t.hover };
			cx.@div(bubble) {
				cx.text(m.text.str_view(), { .color = t.text });
			};
		};
		return;
	}
	cx.@div({ .flex = COLUMN, .gap = t.space * 3, .pt = t.space * 4 }) {
		if (m.stage == THINKING) {
			kit::shimmer(cx, "Thinking…");
			return;
		}
		kit::@collapsible(
			cx,
			"Thought for 1 second",
			m.reasoning_open,
			cx.on_click(&Chat.toggle_reasoning, row),
			&m.reasoning,
			muted: true
		) {
			cx.text(REASONING, { .color = t.muted, .pl = t.space * 5 });
		};
		kit::ToolCall call = { "read_file", "README.md", m.stage == READING ? RUNNING : DONE, m.tool_took };
		kit::@tool_call(cx, call, m.tool_open, cx.on_click(&Chat.toggle_tool, row), &m.tool) {
			cx.text("{ \"path\": \"README.md\" }", { .color = t.muted, .font_size = t.font_size.sm });
			cx.text("128 lines", { .color = t.muted, .font_size = t.font_size.sm });
		};
		kit::@markdown(cx, &m.doc, { .mono = self.mono } ; sz block) {
			kit::icon_button(
				cx,
				qbui::icon(Lucide.COPY),
				cx.on_click(&Chat.copy, (CodeBlock) { row, block }),
				tip: "Copy"
			);
		};
		if (m.stage == WRITING) kit::pulse_dots(cx);
		if (!m.proposed) return;
		m.edit.on_decide(cx, cx.handler(&Chat.decided));
		kit::ToolCall edit = { "edit_file", "README.md", edit_state(m.edit.get(cx)!!), (Duration)0 };
		kit::@tool_call(cx, edit, m.edit_open, cx.on_click(&Chat.toggle_edit, row), &m.edit_size) {
			cx.view(m.edit);
		};
	};
}

fn void Chat.render(&self, Cx* cx) {
	Theme* t = cx.theme();
	self.prompt.on_submit(cx, cx.handler(&Chat.sent));
	self.prompt.on_stop(cx, cx.handler(&Chat.stop));
	cx.@div({ .flex = COLUMN, .grow = 1, .bg = t.background }) {
		Style header = { .flex = ROW, .align = CENTER, .gap = t.space * 2, .px = t.space * 6, .py = t.space * 3 };
		cx.@div(header) {
			cx.text("agent_chat", { .color = t.text, .grow = 1 });
			kit::progress_ring(cx, (float)self.used / CONTEXT_LIMIT, 16);
			cx.textf(
				"%d%% of context",
				(int)((float)self.used / CONTEXT_LIMIT * 100),
				style: { .color = t.muted, .font_size = t.font_size.sm }
			);
		};
		cx.box({ .h = 1, .bg = t.border });
		kit::@transcript(cx, self.transcript, self.messages.len(), { .px = t.space * 6, .pb = t.space * 4 } ; sz row) {
			self.message(cx, row);
		};
		cx.@div({ .flex = COLUMN, .px = t.space * 6, .pb = t.space * 6 }) {
			cx.view(self.prompt);
		};
	};
}

fn int main() {
	App app;
	app.init(mem);
	defer app.free();
	Chat chat = new_chat(&app);
	if (catch app.open_window({ .title = "agent_chat", .width = 720, .height = 760 }, chat)) return 1;
	app.focus(chat.prompt.get(&app)!!.editor);
	app.run();
	return 0;
}
