// Files dropped from Explorer and other apps, as WM_DROPFILES.
module qbui_windows @feat(WIN32);
import qbui, std::os::win32, qbui_windows::shell;

<* Queue the files of `drop`, a WM_DROPFILES handle, as FILE_DROP events and a FILE_DROP_END, then free it. *>
fn void take_drop(Win32Window* self, Win32_HANDLE drop) {
	Win32_POINT at;
	shell::drag_query_point(drop, &at);
	float x = at.x / self.pixel_scale;
	float y = at.y / self.pixel_scale;
	Win32_UINT count = shell::drag_query_file_w(drop, shell::ALL_FILES, null, 0);
	for (Win32_UINT i = 0; i < count; i++) {
		@pool() {
			Win32_UINT length = shell::drag_query_file_w(drop, i, null, 0);
			Char16[] name = alloc::new_array(tmem, Char16, (sz)length + 1);
			shell::drag_query_file_w(drop, i, name.ptr, length + 1);
			String path = string::tfrom_utf16(name[:length]) ?? "";
			if (path.len) self.platform.push(
				{ .kind = FILE_DROP, .window = self.window_id, .x = x, .y = y, .text = path }
			);
		};
	}
	if (count) self.platform.push({ .kind = FILE_DROP_END, .window = self.window_id, .x = x, .y = y });
	shell::drag_finish(drop);
}
