// The part of Xlib the backend uses, mirroring X11/Xlib.h, X11/Xutil.h, X11/X.h and X11/XKBlib.h. The functions are
// loaded at run time from libX11, so an app starts (and reports that Xlib is missing) where there is none.
module qbui_linux::x11;
import std::os, qbui_linux::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* libX11 or one of its functions is missing; what was logged. *>
excuse MISSING_X11;
// c3fmt on

alias Display = void;
alias XWindow = CULong;
alias Atom = CULong;
alias Time = CULong;
alias KeySym = CULong;
alias Colormap = CULong;
alias XCursor = CULong;
alias Pixmap = CULong;
alias Visual = void;
alias Xim = void*;
alias Xic = void*;
alias XimStyle = CULong;
alias XimFeedback = CULong;

// event types
const int KEY_PRESS = 2;
const int KEY_RELEASE = 3;
const int BUTTON_PRESS = 4;
const int BUTTON_RELEASE = 5;
const int MOTION_NOTIFY = 6;
const int FOCUS_IN = 9;
const int FOCUS_OUT = 10;
const int EXPOSE = 12;
const int CONFIGURE_NOTIFY = 22;
const int PROPERTY_NOTIFY = 28;
const int SELECTION_CLEAR = 29;
const int SELECTION_REQUEST = 30;
const int SELECTION_NOTIFY = 31;
const int CLIENT_MESSAGE = 33;

// event masks
const CLong KEY_PRESS_MASK = 1 << 0;
const CLong KEY_RELEASE_MASK = 1 << 1;
const CLong BUTTON_PRESS_MASK = 1 << 2;
const CLong BUTTON_RELEASE_MASK = 1 << 3;
const CLong POINTER_MOTION_MASK = 1 << 6;
const CLong EXPOSURE_MASK = 1 << 15;
const CLong STRUCTURE_NOTIFY_MASK = 1 << 17;
const CLong SUBSTRUCTURE_NOTIFY_MASK = 1 << 19;
const CLong SUBSTRUCTURE_REDIRECT_MASK = 1 << 20;
const CLong FOCUS_CHANGE_MASK = 1 << 21;
const CLong PROPERTY_CHANGE_MASK = 1 << 22;

// key and button masks of `state`
const uint SHIFT_MASK = 1 << 0;
const uint CONTROL_MASK = 1 << 2;
const uint MOD1_MASK = 1 << 3;
const uint MOD4_MASK = 1 << 6;

// window attribute masks
const CULong CW_BACK_PIXEL = 1 << 1;
const CULong CW_BORDER_PIXEL = 1 << 3;
const CULong CW_EVENT_MASK = 1 << 11;
const CULong CW_COLORMAP = 1 << 13;

const uint INPUT_OUTPUT = 1;
const uint INPUT_ONLY = 2;
const int TRUE_COLOR = 4;
const int ALLOC_NONE = 0;
const int PROP_MODE_REPLACE = 0;
const int PROPERTY_NEW_VALUE = 0;
const Atom XA_ATOM = 4;
const Atom XA_CARDINAL = 6;
const Atom XA_STRING = 31;
const Atom ANY_PROPERTY_TYPE = 0;
const Time CURRENT_TIME = 0;
const CLong P_MIN_SIZE = 1 << 4;
const CLong P_MAX_SIZE = 1 << 5;

// input method styles, lookup results and feedback
const XimStyle XIM_PREEDIT_CALLBACKS = 0x0002;
const XimStyle XIM_PREEDIT_NOTHING = 0x0008;
const XimStyle XIM_STATUS_NOTHING = 0x0400;
const int LOOKUP_BUFFER_OVERFLOW = -1;
const int LOOKUP_CHARS = 2;
const int LOOKUP_BOTH = 4;
const XimFeedback XIM_REVERSE = 1;
const XimFeedback XIM_HIGHLIGHT = 4;
const ZString XN_INPUT_STYLE = "inputStyle";
const ZString XN_CLIENT_WINDOW = "clientWindow";
const ZString XN_FOCUS_WINDOW = "focusWindow";
const ZString XN_QUERY_INPUT_STYLE = "queryInputStyle";
const ZString XN_PREEDIT_ATTRIBUTES = "preeditAttributes";
const ZString XN_SPOT_LOCATION = "spotLocation";
const ZString XN_PREEDIT_START_CALLBACK = "preeditStartCallback";
const ZString XN_PREEDIT_DONE_CALLBACK = "preeditDoneCallback";
const ZString XN_PREEDIT_DRAW_CALLBACK = "preeditDrawCallback";
const ZString XN_PREEDIT_CARET_CALLBACK = "preeditCaretCallback";
const ZString XN_DESTROY_CALLBACK = "destroyCallback";

// cursorfont.h
const uint XC_X_CURSOR = 0;
const uint XC_BOTTOM_LEFT_CORNER = 12;
const uint XC_BOTTOM_RIGHT_CORNER = 14;
const uint XC_CROSSHAIR = 34;
const uint XC_FLEUR = 52;
const uint XC_HAND2 = 60;
const uint XC_LEFT_PTR = 68;
const uint XC_SB_H_DOUBLE_ARROW = 108;
const uint XC_SB_V_DOUBLE_ARROW = 116;
const uint XC_WATCH = 150;
const uint XC_XTERM = 152;

struct XAnyEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
}

struct XKeyEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
	XWindow root;
	XWindow subwindow;
	Time time;
	int x, y;
	int x_root, y_root;
	uint state;
	uint keycode;
	int same_screen;
}

struct XButtonEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
	XWindow root;
	XWindow subwindow;
	Time time;
	int x, y;
	int x_root, y_root;
	uint state;
	uint button;
	int same_screen;
}

struct XMotionEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
	XWindow root;
	XWindow subwindow;
	Time time;
	int x, y;
	int x_root, y_root;
	uint state;
	char is_hint;
	int same_screen;
}

struct XConfigureEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow event;
	XWindow window;
	int x, y, width, height;
	int border_width;
	XWindow above;
	int override_redirect;
}

struct XClientMessageEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
	Atom message_type;
	int format;
	CLong[5] data;
}

struct XSelectionRequestEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow owner;
	XWindow requestor;
	Atom selection;
	Atom target;
	Atom property;
	Time time;
}

struct XSelectionEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow requestor;
	Atom selection;
	Atom target;
	Atom property;
	Time time;
}

struct XPropertyEvent {
	int type;
	CULong serial;
	int send_event;
	Display* display;
	XWindow window;
	Atom atom;
	Time time;
	int state;
}

struct XErrorEvent {
	int type;
	Display* display;
	CULong resource_id;
	CULong serial;
	char error_code;
	char request_code;
	char minor_code;
}

union XEvent {
	int type;
	XAnyEvent xany;
	XKeyEvent xkey;
	XButtonEvent xbutton;
	XMotionEvent xmotion;
	XConfigureEvent xconfigure;
	XClientMessageEvent xclient;
	XSelectionRequestEvent xselectionrequest;
	XSelectionEvent xselection;
	XPropertyEvent xproperty;
	CLong[24] pad;
}

struct XSetWindowAttributes {
	CULong background_pixmap;
	CULong background_pixel;
	CULong border_pixmap;
	CULong border_pixel;
	int bit_gravity;
	int win_gravity;
	int backing_store;
	CULong backing_planes;
	CULong backing_pixel;
	int save_under;
	CLong event_mask;
	CLong do_not_propagate_mask;
	int override_redirect;
	Colormap colormap;
	XCursor cursor;
}

struct XVisualInfo {
	Visual* visual;
	CULong visualid;
	int screen;
	int depth;
	int c_class;
	CULong red_mask, green_mask, blue_mask;
	int colormap_size;
	int bits_per_rgb;
}

struct XSizeHints {
	CLong flags;
	int x, y, width, height;
	int min_width, min_height;
	int max_width, max_height;
	int width_inc, height_inc;
	int[4] aspect; // min_aspect, max_aspect
	int base_width, base_height;
	int win_gravity;
}

struct XClassHint {
	ZString res_name;
	ZString res_class;
}

struct XPoint {
	short x, y;
}

struct XimStyles {
	ushort count_styles;
	XimStyle* supported_styles;
}

<* XIMCallback; `callback` is called as fn(Xic or Xim, client_data, call_data). *>
struct XimCallback {
	void* client_data;
	void* callback;
}

<* XIMText; `string` is UTF-8 in a UTF-8 locale, or wchar_t (UTF-32) when `encoding_is_wchar`. *>
struct XimText {
	ushort length;
	XimFeedback* feedback;
	int encoding_is_wchar;
	void* string;
}

struct XimPreeditDrawCallbackStruct {
	int caret;
	int chg_first;
	int chg_length;
	XimText* text;
}

alias PfnOpenDisplay = fn Display*(ZString);
alias PfnCloseDisplay = fn int(Display*);
alias PfnDefaultScreen = fn int(Display*);
alias PfnRootWindow = fn XWindow(Display*, int);
alias PfnDefaultVisual = fn Visual*(Display*, int);
alias PfnDefaultDepth = fn int(Display*, int);
alias PfnMatchVisualInfo = fn int(Display*, int, int, int, XVisualInfo*);
alias PfnCreateColormap = fn Colormap(Display*, XWindow, Visual*, int);
alias PfnFreeColormap = fn int(Display*, Colormap);
alias PfnCreateWindow = fn XWindow(
	Display*,
	XWindow,
	int,
	int,
	uint,
	uint,
	uint,
	int,
	uint,
	Visual*,
	CULong,
	XSetWindowAttributes*
);
alias PfnDestroyWindow = fn int(Display*, XWindow);
alias PfnMapWindow = fn int(Display*, XWindow);
alias PfnChangeProperty = fn int(Display*, XWindow, Atom, Atom, int, int, void*, int);
alias PfnGetWindowProperty = fn int(
	Display*,
	XWindow,
	Atom,
	CLong,
	CLong,
	int,
	Atom,
	Atom*,
	int*,
	CULong*,
	CULong*,
	char**
);
alias PfnInternAtom = fn Atom(Display*, ZString, int);
alias PfnSetWMProtocols = fn int(Display*, XWindow, Atom*, int);
alias PfnSetWMNormalHints = fn void(Display*, XWindow, XSizeHints*);
alias PfnSetClassHint = fn int(Display*, XWindow, XClassHint*);
alias PfnFlush = fn int(Display*);
alias PfnIconifyWindow = fn int(Display*, XWindow, int);
alias PfnSelectInput = fn int(Display*, XWindow, CLong);
alias PfnPending = fn int(Display*);
alias PfnNextEvent = fn int(Display*, XEvent*);
alias PfnConnectionNumber = fn int(Display*);
alias PfnFilterEvent = fn int(XEvent*, XWindow);
alias PfnSendEvent = fn int(Display*, XWindow, int, CLong, XEvent*);
alias PfnCheckTypedWindowEvent = fn int(Display*, XWindow, int, XEvent*);
alias PfnFree = fn int(void*);
alias PfnUngrabPointer = fn int(Display*, Time);
alias PfnDefineCursor = fn int(Display*, XWindow, XCursor);
alias PfnCreateFontCursor = fn XCursor(Display*, uint);
alias PfnFreeCursor = fn int(Display*, XCursor);
alias PfnWarpPointer = fn int(Display*, XWindow, XWindow, int, int, uint, uint, int, int);
alias PfnCreateBitmapFromData = fn Pixmap(Display*, XWindow, char*, uint, uint);
alias PfnCreatePixmapCursor = fn XCursor(Display*, Pixmap, Pixmap, XColor*, XColor*, uint, uint);
alias PfnFreePixmap = fn int(Display*, Pixmap);

struct XColor {
	CULong pixel;
	ushort red, green, blue;
	char flags;
	char pad;
}
alias PfnLookupKeysym = fn KeySym(XKeyEvent*, int);
alias PfnkbSetDetectableAutoRepeat = fn int(Display*, int, int*);
alias PfnSetSelectionOwner = fn int(Display*, Atom, XWindow, Time);
alias PfnGetSelectionOwner = fn XWindow(Display*, Atom);
alias PfnConvertSelection = fn int(Display*, Atom, Atom, Atom, XWindow, Time);
alias PfnTranslateCoordinates = fn int(Display*, XWindow, XWindow, int, int, int*, int*, XWindow*);
alias PfnSetErrorHandler = fn void*(void*);
alias PfnSupportsLocale = fn int();
alias PfnSetLocaleModifiers = fn ZString(ZString);
alias PfnOpenIM = fn Xim(Display*, void*, ZString, ZString);
alias PfnCloseIM = fn int(Xim);
alias PfnGetIMValues = fn ZString(Xim, ...);
alias PfnCreateIC = fn Xic(Xim, ...);
alias PfnDestroyIC = fn void(Xic);
alias PfnSetICFocus = fn void(Xic);
alias PfnUnsetICFocus = fn void(Xic);
alias PfnSetICValues = fn ZString(Xic, ...);
alias PfnVaCreateNestedList = fn void*(int, ...);
alias PfnUtf8LookupString = fn int(Xic, XKeyEvent*, char*, int, KeySym*, int*);
alias PfnUtf8ResetIC = fn char*(Xic);
alias PfnUtf8SetWMProperties = fn void(Display*, XWindow, ZString, ZString, ZString*, int, void*, void*, void*);

DylibHandle library @private;
bool loaded @private; // every function was found; a load that failed halfway is tried again
PfnOpenDisplay open_display;
PfnCloseDisplay close_display;
PfnDefaultScreen default_screen;
PfnRootWindow root_window;
PfnDefaultVisual default_visual;
PfnDefaultDepth default_depth;
PfnMatchVisualInfo match_visual_info;
PfnCreateColormap create_colormap;
PfnFreeColormap free_colormap;
PfnCreateWindow create_window;
PfnDestroyWindow destroy_window;
PfnMapWindow map_window;
PfnChangeProperty change_property;
PfnGetWindowProperty get_window_property;
PfnInternAtom intern_atom;
PfnSetWMProtocols set_wm_protocols;
PfnSetWMNormalHints set_wm_normal_hints;
PfnSetClassHint set_class_hint;
PfnFlush flush;
PfnIconifyWindow iconify_window;
PfnSelectInput select_input;
PfnPending pending;
PfnNextEvent next_event;
PfnConnectionNumber connection_number;
PfnFilterEvent filter_event;
PfnSendEvent send_event;
PfnCheckTypedWindowEvent check_typed_window_event;
PfnFree free;
PfnUngrabPointer ungrab_pointer;
PfnDefineCursor define_cursor;
PfnCreateFontCursor create_font_cursor;
PfnFreeCursor free_cursor;
PfnWarpPointer warp_pointer;
PfnCreateBitmapFromData create_bitmap_from_data;
PfnCreatePixmapCursor create_pixmap_cursor;
PfnFreePixmap free_pixmap;
PfnLookupKeysym lookup_keysym;
PfnkbSetDetectableAutoRepeat xkb_set_detectable_auto_repeat;
PfnSetSelectionOwner set_selection_owner;
PfnGetSelectionOwner get_selection_owner;
PfnConvertSelection convert_selection;
PfnTranslateCoordinates translate_coordinates;
PfnSetErrorHandler set_error_handler;
PfnSupportsLocale supports_locale;
PfnSetLocaleModifiers set_locale_modifiers;
PfnOpenIM open_im;
PfnCloseIM close_im;
PfnGetIMValues get_im_values;
PfnCreateIC create_ic;
PfnDestroyIC destroy_ic;
PfnSetICFocus set_ic_focus;
PfnUnsetICFocus unset_ic_focus;
PfnSetICValues set_ic_values;
PfnVaCreateNestedList va_create_nested_list;
PfnUtf8LookupString utf8_lookup_string;
PfnUtf8ResetIC utf8_reset_ic;
PfnUtf8SetWMProperties utf8_set_wm_properties;

<* Open libX11 and get its functions, once per process. Logs and fails when it or a function is missing. *>
fn void? load() {
	if (loaded) return;
	DylibHandle? handle = os::dlopen_try("libX11.so.6");
	if (catch handle) {
		logging::error("no libX11.so.6 on this system");
		return MISSING_X11~;
	}
	library = handle;
	@load(open_display, "XOpenDisplay")!;
	@load(close_display, "XCloseDisplay")!;
	@load(default_screen, "XDefaultScreen")!;
	@load(root_window, "XRootWindow")!;
	@load(default_visual, "XDefaultVisual")!;
	@load(default_depth, "XDefaultDepth")!;
	@load(match_visual_info, "XMatchVisualInfo")!;
	@load(create_colormap, "XCreateColormap")!;
	@load(free_colormap, "XFreeColormap")!;
	@load(create_window, "XCreateWindow")!;
	@load(destroy_window, "XDestroyWindow")!;
	@load(map_window, "XMapWindow")!;
	@load(change_property, "XChangeProperty")!;
	@load(get_window_property, "XGetWindowProperty")!;
	@load(intern_atom, "XInternAtom")!;
	@load(set_wm_protocols, "XSetWMProtocols")!;
	@load(set_wm_normal_hints, "XSetWMNormalHints")!;
	@load(set_class_hint, "XSetClassHint")!;
	@load(flush, "XFlush")!;
	@load(iconify_window, "XIconifyWindow")!;
	@load(select_input, "XSelectInput")!;
	@load(pending, "XPending")!;
	@load(next_event, "XNextEvent")!;
	@load(connection_number, "XConnectionNumber")!;
	@load(filter_event, "XFilterEvent")!;
	@load(send_event, "XSendEvent")!;
	@load(check_typed_window_event, "XCheckTypedWindowEvent")!;
	@load(free, "XFree")!;
	@load(ungrab_pointer, "XUngrabPointer")!;
	@load(define_cursor, "XDefineCursor")!;
	@load(create_font_cursor, "XCreateFontCursor")!;
	@load(free_cursor, "XFreeCursor")!;
	@load(warp_pointer, "XWarpPointer")!;
	@load(create_bitmap_from_data, "XCreateBitmapFromData")!;
	@load(create_pixmap_cursor, "XCreatePixmapCursor")!;
	@load(free_pixmap, "XFreePixmap")!;
	@load(lookup_keysym, "XLookupKeysym")!;
	@load(xkb_set_detectable_auto_repeat, "XkbSetDetectableAutoRepeat")!;
	@load(set_selection_owner, "XSetSelectionOwner")!;
	@load(get_selection_owner, "XGetSelectionOwner")!;
	@load(convert_selection, "XConvertSelection")!;
	@load(translate_coordinates, "XTranslateCoordinates")!;
	@load(set_error_handler, "XSetErrorHandler")!;
	@load(supports_locale, "XSupportsLocale")!;
	@load(set_locale_modifiers, "XSetLocaleModifiers")!;
	@load(open_im, "XOpenIM")!;
	@load(close_im, "XCloseIM")!;
	@load(get_im_values, "XGetIMValues")!;
	@load(create_ic, "XCreateIC")!;
	@load(destroy_ic, "XDestroyIC")!;
	@load(set_ic_focus, "XSetICFocus")!;
	@load(unset_ic_focus, "XUnsetICFocus")!;
	@load(set_ic_values, "XSetICValues")!;
	@load(va_create_nested_list, "XVaCreateNestedList")!;
	@load(utf8_lookup_string, "Xutf8LookupString")!;
	@load(utf8_reset_ic, "Xutf8ResetIC")!;
	@load(utf8_set_wm_properties, "Xutf8SetWMProperties")!;
	loaded = true;
}

macro void? @load(#function, ZString name) @private {
	void* address = os::dlsym(library, name);
	if (!address) {
		logging::error("libX11 has no %s", name);
		return MISSING_X11~;
	}
	#function = ($Typeof(#function))address;
}
