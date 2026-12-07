// Input methods on Win32 through IMM: the composition is drawn by qbui from COMPOSE events, and the candidate window
// is placed by the caret the app gives.
module qbui_windows @feat(WIN32);
import qbui, std::os::win32, qbui_windows::imm;

// Turn the window's input method on or off with text input; ending text input drops a composition in progress.
fn void enable_input_method(Win32Window* self, bool on) @private {
	if (!on && self.composing) {
		void* context = imm::get_context(self.hwnd);
		if (context) {
			imm::notify_ime(context, imm::NI_COMPOSITIONSTR, imm::CPS_CANCEL, 0);
			imm::release_context(self.hwnd, context);
		}
		end_composition(self);
	}
	imm::associate_context_ex(self.hwnd, null, on ? imm::IACE_DEFAULT : 0);
}

// Put the input method's windows by the caret: the candidates below it, kept off the caret's box.
fn void place_candidates(Win32Window* self) @private {
	void* context = imm::get_context(self.hwnd);
	if (!context) return;
	defer imm::release_context(self.hwnd, context);
	float s = self.pixel_scale;
	Win32_RECT box = {
		(CInt)(self.caret[0] * s),
		(CInt)(self.caret[1] * s),
		(CInt)((self.caret[0] + self.caret[2]) * s),
		(CInt)((self.caret[1] + self.caret[3]) * s)
	};
	imm::CompositionForm composition = { imm::CFS_FORCE_POSITION, { box.left, box.top }, box };
	imm::set_composition_window(context, &composition);
	imm::CandidateForm candidates = { 0, imm::CFS_EXCLUDE, { box.left, box.bottom }, box };
	imm::set_candidate_window(context, &candidates);
}

// What changed in the composition: committed text first, as input methods send it with the next composition.
fn void composition_changed(Win32Window* self, Win32_LPARAM flags) @private {
	void* context = imm::get_context(self.hwnd);
	if (!context) return;
	defer imm::release_context(self.hwnd, context);

	@pool() {
		if (flags & imm::GCS_RESULTSTR) {
			String committed = string::tfrom_utf16(read_units(context, imm::GCS_RESULTSTR)) ?? "";
			end_composition(self);
			if (committed.len) self.platform.push({ .kind = TEXT, .window = self.window_id, .text = committed });
		}
		if (flags & imm::GCS_COMPSTR) {
			Char16[] text = read_units(context, imm::GCS_COMPSTR);
			if (!text.len) {
				end_composition(self);
			} else {
				int[2] selection = selection_of(text, read_bytes(context, imm::GCS_COMPATTR));
				self.composing = true;
				self.platform.push(
					{
						.kind = COMPOSE,
						.window = self.window_id,
						.text = string::tfrom_utf16(text) ?? "",
						.selection_start = selection[0],
						.selection_length = selection[1]
					}
				);
			}
		}
	};
	place_candidates(self);
}

<* Tell the app the composition ended, when there was one. *>
fn void end_composition(Win32Window* self) @private {
	if (!self.composing) return;
	self.composing = false;
	self.platform.push({ .kind = COMPOSE, .window = self.window_id, .selection_start = -1 });
}

fn Char16[] read_units(void* context, Win32_DWORD index) @private {
	char[] bytes = read_bytes(context, index);
	return ((Char16*)bytes.ptr)[:bytes.len / Char16::size];
}

fn char[] read_bytes(void* context, Win32_DWORD index) @private {
	Win32_LONG size = imm::get_composition_string(context, index, null, 0);
	if (size <= 0) return { };
	char[] bytes = mem::temp_array(char, (sz)size);
	imm::get_composition_string(context, index, bytes.ptr, (Win32_DWORD)size);
	return bytes;
}

<*
 The part of the composition `text` the input method is converting, as UTF-8 byte offset and length: the first run of
 target attributes in `attributes`, one per UTF-16 unit. { -1, 0 } when there is none.
*>
fn int[2] selection_of(Char16[] text, char[] attributes) => @pool() {
	sz start = -1;
	sz end = attributes.len;
	foreach (i, a : attributes) {
		bool target = a == imm::ATTR_TARGET_CONVERTED || a == imm::ATTR_TARGET_NOTCONVERTED;
		if (target && start < 0) start = i;
		if (!target && start >= 0) {
			end = i;
			break;
		}
	}
	if (start < 0 || end > text.len) return { -1, 0 };
	sz before = (string::tfrom_utf16(text[:start]) ?? "").len;
	sz run = (string::tfrom_utf16(text[start:end - start]) ?? "").len;
	return { (int)before, (int)run };
}
