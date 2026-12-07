// File dialogs: the common open and save dialogs of comdlg32 and the shell's folder dialog, run as modal windows.
module qbui_windows @feat(WIN32);
import qbui, std::math, std::collections::list, std::os::win32, qbui_windows::comdlg, qbui_windows::shell;
import qbui_windows::ole, qbui_windows::winapi;

<* Longest list of chosen paths the dialog can return, in UTF-16 units. *>
const uint DIALOG_BUFFER = 32768;

<* Run an open or save dialog for `dialog` until it closes; the chosen paths in `allocator`, or none. *>
fn String[] Win32Window.choose_files(&self, FileDialog dialog, Allocator allocator) @dynamic {
	if (dialog.kind == FOLDER) return choose_folder(self, dialog, allocator);
	// the temp memory lives until the caller's pool ends, so `allocator` may be tmem
	bool save = dialog.kind == SAVE;
	Char16[] buffer = alloc::new_array(tmem, Char16, DIALOG_BUFFER);
	if (save && dialog.name.len) {
		Char16[] name = dialog.name.to_temp_utf16()!!;
		sz n = math::min(name.len, (sz)DIALOG_BUFFER - 1);
		buffer[:n] = name[:n];
	}
	OpenFileName ofn = {
		.struct_size = OpenFileName::size,
		.owner = self.hwnd,
		.filter = filter_of(dialog.extensions),
		.file = buffer.ptr,
		.max_file = DIALOG_BUFFER,
		.initial_dir = dialog.directory.len ? (Char16*)dialog.directory.to_temp_wstring()!! : null,
		.title = dialog.title.len ? (Char16*)dialog.title.to_temp_wstring()!! : null,
		.flags = comdlg::OFN_EXPLORER | comdlg::OFN_NOCHANGEDIR | comdlg::OFN_PATHMUSTEXIST,
		.default_extension = dialog.extensions.len ? (Char16*)dialog.extensions[0].to_temp_wstring()!! : null,
	};
	if (save) {
		ofn.flags |= comdlg::OFN_OVERWRITEPROMPT;
	} else {
		ofn.flags |= comdlg::OFN_FILEMUSTEXIST | (dialog.multiple ? comdlg::OFN_ALLOWMULTISELECT : 0);
	}
	bool chosen = save ? comdlg::get_save_file_name_w(&ofn) != 0 : comdlg::get_open_file_name_w(&ofn) != 0;
	if (!chosen) return { };
	return paths_of(buffer, allocator, !save && dialog.multiple);
}

<* Run the shell's folder dialog for `dialog`; the chosen folder in `allocator`, or none. *>
fn String[] choose_folder(Win32Window* self, FileDialog dialog, Allocator allocator) @private {
	// shortcut: SHBrowseForFolderW shows a tree, picks one folder and paths under MAX_PATH; move to IFileOpenDialog
	// with FOS_PICKFOLDERS when that falls short
	Win32_HRESULT com = ole::co_initialize_ex(null, ole::COINIT_APARTMENTTHREADED); // the new dialog style needs COM
	defer if (com >= 0) ole::co_uninitialize();
	shell::BrowseInfo info = {
		.owner = self.hwnd,
		.title = dialog.title.len ? (Char16*)dialog.title.to_temp_wstring()!! : null,
		.flags = shell::BIF_RETURNONLYFSDIRS | shell::BIF_NEWDIALOGSTYLE,
		.callback = dialog.directory.len ? &select_first : null,
		.data = dialog.directory.len ? (Win32_LPARAM)dialog.directory.to_temp_wstring()!! : 0,
	};
	void* list = shell::browse_for_folder_w(&info);
	if (!list) return { };
	defer ole::co_task_mem_free(list);
	Char16[win32::MAX_PATH] path;
	if (!shell::get_path_from_id_list_w(list, &path)) return { };
	sz len = 0;
	while (len < path.len && path[len]) len++;
	String[] paths = alloc::new_array(allocator, String, 1);
	paths[0] = (string::tfrom_utf16(path[:len]) ?? "").copy(allocator);
	return paths;
}

// Select the folder the dialog starts in, a UTF-16 path in `data`, once the dialog is up.
fn CInt select_first(Win32_HWND window, Win32_UINT msg, Win32_LPARAM param, Win32_LPARAM data) @private {
	if (msg == shell::BFFM_INITIALIZED) winapi::send_message_w(window, shell::BFFM_SETSELECTIONW, 1, data);
	return 0;
}

// "Files (*.txt;*.md)", "*.txt;*.md", "All files", "*.*", as the strings of a filter end to end; null for any file.
fn Char16* filter_of(String[] extensions) @private {
	if (!extensions.len) return null;
	DString patterns;
	patterns.tinit();
	foreach (i, extension : extensions) patterns.appendf(i ? ";*.%s" : "*.%s", extension);
	String filter = string::tformat("Files (%s)\0%s\0All files\0*.*\0", patterns, patterns);
	return (Char16*)filter.to_temp_wstring()!!;
}

<*
 The paths in what the dialog wrote: one path, or with several files (`multiple`) the folder and then each name, every
 string ending in 0 and the list in another 0. Without `multiple` only the first string counts: a save dialog leaves
 the rest of the name it was given after it.
*>
fn String[] paths_of(Char16[] buffer, Allocator allocator, bool multiple = true) {
	List{String} found;
	found.tinit();
	sz i = 0;
	while (i < buffer.len && buffer[i] && (multiple || !found.len())) {
		sz end = i;
		while (end < buffer.len && buffer[end]) end++;
		found.push(string::tfrom_utf16(buffer[i:end - i]) ?? "");
		i = end + 1;
	}
	if (found.len() == 1) {
		String[] one = alloc::new_array(allocator, String, 1);
		one[0] = found[0].copy(allocator);
		return one;
	}
	if (!found.len()) return { };
	String[] paths = alloc::new_array(allocator, String, found.len() - 1);
	String folder = found[0].ends_with("\\") ? found[0][:^1] : found[0]; // a drive root ends in one already
	foreach (k, name : found.array_view()[1..]) paths[k] = string::format(allocator, "%s\\%s", folder, name);
	return paths;
}
