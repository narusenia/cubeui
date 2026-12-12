// The part of the Win32 API the backend uses that std::os::win32 lacks, mirroring winuser.h, wingdi.h, winbase.h,
// shellapi.h, commdlg.h and dwmapi.h.
module qbui_windows::winapi @link("user32") @feat(WIN32);
import std::os::win32;

const Win32_UINT WM_SETFOCUS = 0x0007;
const Win32_UINT WM_KILLFOCUS = 0x0008;
const Win32_UINT WM_ERASEBKGND = 0x0014;
const Win32_UINT WM_SETTINGCHANGE = 0x001A;
const Win32_UINT WM_SETCURSOR = 0x0020;
const Win32_UINT WM_NCCALCSIZE = 0x0083;
const Win32_UINT WM_APP = 0x8000;

const Win32_DWORD WS_OVERLAPPEDWINDOW = 0x00CF0000;
const Win32_DWORD WS_THICKFRAME = 0x00040000;
const Win32_DWORD WS_MAXIMIZEBOX = 0x00010000;
const CInt SW_MAXIMIZE = 3;
const CInt SW_MINIMIZE = 6;
const CInt SW_RESTORE = 9;
const Win32_DWORD WS_POPUP = 0x80000000;
const Win32_DWORD WS_EX_TOPMOST = 0x00000008;
const Win32_DWORD WS_EX_APPWINDOW = 0x00040000;
const Win32_UINT CS_HREDRAW = 0x0002;
const Win32_UINT CS_VREDRAW = 0x0001;
const Win32_UINT CS_OWNDC = 0x0020;
const Win32_UINT SWP_NOZORDER = 0x0004;
const Win32_UINT SWP_NOACTIVATE = 0x0010;
const Win32_UINT SWP_NOMOVE = 0x0002;
const Win32_UINT SWP_FRAMECHANGED = 0x0020;
const Win32_DWORD QS_ALLINPUT = 0x04FF;
const Win32_DWORD INFINITE = 0xFFFFFFFF;
const Win32_UINT CF_UNICODETEXT = 13;
const Win32_UINT GMEM_MOVEABLE = 0x0002;
const CInt CW_USEDEFAULT = (CInt)0x80000000;
const Win32_HWND HWND_MESSAGE = (Win32_HWND)(uptr::max - 2);
const Win32_HANDLE DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2 = (Win32_HANDLE)(uptr::max - 3);
const Win32_UINT USER_DEFAULT_SCREEN_DPI = 96;

const Win32_LRESULT HTCLIENT = 1;
const Win32_LRESULT HTCAPTION = 2;
const Win32_LRESULT HTLEFT = 10;
const Win32_LRESULT HTRIGHT = 11;
const Win32_LRESULT HTTOP = 12;
const Win32_LRESULT HTTOPLEFT = 13;
const Win32_LRESULT HTTOPRIGHT = 14;
const Win32_LRESULT HTBOTTOM = 15;
const Win32_LRESULT HTBOTTOMLEFT = 16;
const Win32_LRESULT HTBOTTOMRIGHT = 17;

const Win32_WPARAM MK_SHIFT = 0x0004;
const Win32_WPARAM MK_CONTROL = 0x0008;
const Win32_WPARAM MK_LBUTTON = 0x0001;
const Win32_WPARAM MK_RBUTTON = 0x0002;
const Win32_WPARAM MK_MBUTTON = 0x0010;

const CInt VK_BACK = 0x08;
const CInt VK_TAB = 0x09;
const CInt VK_RETURN = 0x0D;
const CInt VK_SHIFT = 0x10;
const CInt VK_CONTROL = 0x11;
const CInt VK_MENU = 0x12;
const CInt VK_ESCAPE = 0x1B;
const CInt VK_SPACE = 0x20;
const CInt VK_PRIOR = 0x21;
const CInt VK_NEXT = 0x22;
const CInt VK_END = 0x23;
const CInt VK_HOME = 0x24;
const CInt VK_LEFT = 0x25;
const CInt VK_UP = 0x26;
const CInt VK_RIGHT = 0x27;
const CInt VK_DOWN = 0x28;
const CInt VK_INSERT = 0x2D;
const CInt VK_DELETE = 0x2E;
const CInt VK_LWIN = 0x5B;
const CInt VK_RWIN = 0x5C;
const CInt VK_F1 = 0x70;
const CInt VK_F12 = 0x7B;
const Win32_UINT MAPVK_VK_TO_CHAR = 2;

const Win32_DWORD DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
const Win32_DWORD RRF_RT_REG_DWORD = 0x00000010;
// (HKEY)(LONG)0x80000001, sign-extended to the pointer
const Win32_HKEY HKEY_CURRENT_USER = (Win32_HKEY)(uptr::max - 0x7FFFFFFE);

struct CreateStruct {
	void* create_params;
	Win32_HINSTANCE instance;
	Win32_HMENU menu;
	Win32_HWND parent;
	CInt cy, cx, y, x;
	Win32_LONG style;
	Win32_LPCWSTR name;
	Win32_LPCWSTR class_name;
	Win32_DWORD ex_style;
}

struct MinMaxInfo {
	Win32_POINT reserved, max_size, max_position, min_track_size, max_track_size;
}

extern fn Win32_BOOL set_process_dpi_awareness_context(Win32_HANDLE context) @cname("SetProcessDpiAwarenessContext");
extern fn Win32_UINT get_dpi_for_window(Win32_HWND window) @cname("GetDpiForWindow");
extern fn Win32_UINT get_dpi_for_system() @cname("GetDpiForSystem");
extern fn CInt get_system_metrics_for_dpi(CInt index, Win32_UINT dpi) @cname("GetSystemMetricsForDpi");
extern fn Win32_BOOL adjust_window_rect_ex_for_dpi(
	Win32_RECT* rect,
	Win32_DWORD style,
	Win32_BOOL menu,
	Win32_DWORD ex_style,
	Win32_UINT dpi
) @cname("AdjustWindowRectExForDpi");
extern fn Win32_HWND set_capture(Win32_HWND window) @cname("SetCapture");
extern fn Win32_BOOL release_capture() @cname("ReleaseCapture");
extern fn Win32_LONG get_message_time() @cname("GetMessageTime");
extern fn Win32_UINT get_double_click_time() @cname("GetDoubleClickTime");
extern fn Win32_BOOL validate_rect(Win32_HWND window, Win32_RECT* rect) @cname("ValidateRect");

// imm.h: the input method manager.

const Win32_UINT WM_COMMAND = 0x0111;
const Win32_UINT MF_STRING = 0x0000;
const Win32_UINT MF_GRAYED = 0x0001;
const Win32_UINT MF_CHECKED = 0x0008;
const Win32_UINT MF_POPUP = 0x0010;
const Win32_UINT MF_SEPARATOR = 0x0800;
const Win32_UINT TPM_RIGHTBUTTON = 0x0002;
const Win32_UINT TPM_RETURNCMD = 0x0100;

extern fn Win32_LRESULT send_message_w(
	Win32_HWND window,
	Win32_UINT msg,
	Win32_WPARAM wparam,
	Win32_LPARAM lparam
) @cname("SendMessageW");
extern fn Win32_BOOL is_zoomed(Win32_HWND window) @cname("IsZoomed");
extern fn Win32_HMENU create_menu() @cname("CreateMenu");
extern fn Win32_HMENU create_popup_menu() @cname("CreatePopupMenu");
extern fn Win32_BOOL append_menu_w(
	Win32_HMENU menu,
	Win32_UINT flags,
	uptr id,
	Win32_LPCWSTR text
) @cname("AppendMenuW");
extern fn Win32_BOOL set_menu(Win32_HWND window, Win32_HMENU menu) @cname("SetMenu");
extern fn Win32_HMENU get_menu(Win32_HWND window) @cname("GetMenu");
extern fn Win32_BOOL destroy_menu(Win32_HMENU menu) @cname("DestroyMenu");
extern fn Win32_BOOL draw_menu_bar(Win32_HWND window) @cname("DrawMenuBar");
extern fn Win32_BOOL track_popup_menu(
	Win32_HMENU menu,
	Win32_UINT flags,
	CInt x,
	CInt y,
	CInt reserved,
	Win32_HWND window,
	void* rect
) @cname("TrackPopupMenu");

module qbui_windows::imm @link("imm32") @feat(WIN32);
import std::os::win32;

const Win32_UINT WM_IME_STARTCOMPOSITION = 0x010D;
const Win32_UINT WM_IME_ENDCOMPOSITION = 0x010E;
const Win32_UINT WM_IME_COMPOSITION = 0x010F;
const Win32_UINT WM_IME_SETCONTEXT = 0x0281;
const Win32_LPARAM ISC_SHOWUICOMPOSITIONWINDOW = 0x80000000;
const Win32_DWORD GCS_COMPSTR = 0x0008;
const Win32_DWORD GCS_COMPATTR = 0x0010;
const Win32_DWORD GCS_RESULTSTR = 0x0800;
const char ATTR_TARGET_CONVERTED = 1;
const char ATTR_TARGET_NOTCONVERTED = 3;
const Win32_DWORD CFS_FORCE_POSITION = 0x0020;
const Win32_DWORD CFS_EXCLUDE = 0x0080;
const Win32_DWORD IACE_DEFAULT = 0x0010;
const Win32_DWORD NI_COMPOSITIONSTR = 0x0015;
const Win32_DWORD CPS_CANCEL = 0x0004;

struct CompositionForm {
	Win32_DWORD style;
	Win32_POINT current_pos;
	Win32_RECT area;
}

struct CandidateForm {
	Win32_DWORD index;
	Win32_DWORD style;
	Win32_POINT current_pos;
	Win32_RECT area;
}

extern fn void* get_context(Win32_HWND window) @cname("ImmGetContext");
extern fn Win32_BOOL release_context(Win32_HWND window, void* context) @cname("ImmReleaseContext");
extern fn Win32_LONG get_composition_string(
	void* context,
	Win32_DWORD index,
	void* buffer,
	Win32_DWORD length
) @cname("ImmGetCompositionStringW");
extern fn Win32_BOOL set_composition_window(void* context, CompositionForm* form) @cname("ImmSetCompositionWindow");
extern fn Win32_BOOL set_candidate_window(void* context, CandidateForm* form) @cname("ImmSetCandidateWindow");
extern fn Win32_BOOL associate_context_ex(
	Win32_HWND window,
	void* context,
	Win32_DWORD flags
) @cname("ImmAssociateContextEx");
extern fn Win32_BOOL notify_ime(
	void* context,
	Win32_DWORD action,
	Win32_DWORD index,
	Win32_DWORD value
) @cname("ImmNotifyIME");

module qbui_windows::shell @link("shell32") @feat(WIN32);
import std::os::win32;

const Win32_UINT WM_DROPFILES = 0x0233;
const Win32_UINT ALL_FILES = 0xFFFFFFFF; // DragQueryFileW's index for the number of files

extern fn void drag_accept_files(Win32_HWND window, Win32_BOOL accept) @cname("DragAcceptFiles");
extern fn Win32_UINT drag_query_file_w(
	Win32_HANDLE drop,
	Win32_UINT index,
	Char16* file,
	Win32_UINT length
) @cname("DragQueryFileW");
extern fn Win32_BOOL drag_query_point(Win32_HANDLE drop, Win32_POINT* point) @cname("DragQueryPoint");
extern fn void drag_finish(Win32_HANDLE drop) @cname("DragFinish");

const Win32_UINT BIF_RETURNONLYFSDIRS = 0x0001;
const Win32_UINT BIF_NEWDIALOGSTYLE = 0x0040;
const Win32_UINT BFFM_INITIALIZED = 1;
const Win32_UINT BFFM_SETSELECTIONW = 0x0400 + 103;

<* SHBrowseForFolderW's callback: told when the dialog is up, to select its first folder. *>
alias BrowseCallback = fn CInt(Win32_HWND window, Win32_UINT msg, Win32_LPARAM param, Win32_LPARAM data);

<* BROWSEINFOW. *>
struct BrowseInfo {
	Win32_HWND owner;
	void* root; // null = the desktop
	Char16* display_name; // MAX_PATH units for the chosen folder's name, or null
	Char16* title; // the text over the folders
	Win32_UINT flags;
	BrowseCallback callback;
	Win32_LPARAM data;
	CInt image;
}

extern fn void* browse_for_folder_w(BrowseInfo* info) @cname("SHBrowseForFolderW");
extern fn Win32_BOOL get_path_from_id_list_w(void* list, Char16* path) @cname("SHGetPathFromIDListW");

module qbui_windows::ole @link("ole32") @feat(WIN32);
import std::os::win32;

const Win32_DWORD COINIT_APARTMENTTHREADED = 0x2;

extern fn Win32_HRESULT co_initialize_ex(void* reserved, Win32_DWORD flags) @cname("CoInitializeEx");
extern fn void co_uninitialize() @cname("CoUninitialize");
extern fn void co_task_mem_free(void* memory) @cname("CoTaskMemFree");

module qbui_windows::dwm @link("dwmapi") @feat(WIN32);
import std::os::win32;

const Win32_DWORD DWMWA_WINDOW_CORNER_PREFERENCE = 33;
const Win32_DWORD DWMWCP_ROUND = 2;

struct Margins {
	CInt left, right, top, bottom;
}

extern fn Win32_HRESULT extend_frame_into_client_area(
	Win32_HWND hwnd,
	Margins* margins
) @cname("DwmExtendFrameIntoClientArea");

module qbui_windows::comdlg @link("comdlg32") @feat(WIN32);
import std::os::win32;

const Win32_DWORD OFN_OVERWRITEPROMPT = 0x00000002;
const Win32_DWORD OFN_NOCHANGEDIR = 0x00000008;
const Win32_DWORD OFN_ALLOWMULTISELECT = 0x00000200;
const Win32_DWORD OFN_PATHMUSTEXIST = 0x00000800;
const Win32_DWORD OFN_FILEMUSTEXIST = 0x00001000;
const Win32_DWORD OFN_EXPLORER = 0x00080000;

struct OpenFileName {
	Win32_DWORD struct_size;
	Win32_HWND owner;
	Win32_HINSTANCE instance;
	Char16* filter;
	Char16* custom_filter;
	Win32_DWORD max_custom_filter;
	Win32_DWORD filter_index;
	Char16* file;
	Win32_DWORD max_file;
	Char16* file_title;
	Win32_DWORD max_file_title;
	Char16* initial_dir;
	Char16* title;
	Win32_DWORD flags;
	ushort file_offset;
	ushort file_extension;
	Char16* default_extension;
	Win32_LPARAM custom_data;
	void* hook;
	Char16* template_name;
	void* reserved;
	Win32_DWORD reserved_2;
	Win32_DWORD flags_ex;
}

extern fn Win32_BOOL get_open_file_name_w(OpenFileName* dialog) @cname("GetOpenFileNameW");
extern fn Win32_BOOL get_save_file_name_w(OpenFileName* dialog) @cname("GetSaveFileNameW");
