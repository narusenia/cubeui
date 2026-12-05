// Fonts installed on macOS, found through CoreText; mirrors CoreText/CTFont.h and CoreFoundation where it is used.
module text::system @feat(DARWIN) @link("CoreText.framework", "CoreFoundation.framework");
import text::logging;

struct CFRange @private {
	long location, length;
}

const uint UTF8 @private = 0x08000100; // kCFStringEncodingUTF8
const uint UI_FONT_SYSTEM @private = 2; // kCTFontUIFontSystem

extern fn void* cf_string_create_with_bytes(
	void* allocator,
	char* bytes,
	long len,
	uint encoding,
	bool external
) @cname("CFStringCreateWithBytes");
extern fn void cf_release(void* obj) @cname("CFRelease");
extern fn long cf_string_get_length(void* s) @cname("CFStringGetLength");
extern fn bool cf_string_get_cstring(void* s, char* buffer, long size, uint encoding) @cname("CFStringGetCString");
extern fn bool cf_url_get_file_system_representation(
	void* url,
	bool resolve,
	char* buffer,
	long max
) @cname("CFURLGetFileSystemRepresentation");
extern fn void* ct_font_create_with_name(void* name, double size, void* matrix) @cname("CTFontCreateWithName");
extern fn void* ct_font_create_ui_font_for_language(
	uint type,
	double size,
	void* language
) @cname("CTFontCreateUIFontForLanguage");
extern fn void* ct_font_create_for_string(void* font, void* s, CFRange range) @cname("CTFontCreateForString");
extern fn void* ct_font_copy_attribute(void* font, void* attribute) @cname("CTFontCopyAttribute");
extern fn void* ct_font_copy_postscript_name(void* font) @cname("CTFontCopyPostScriptName");
extern fn void* ct_font_copy_family_name(void* font) @cname("CTFontCopyFamilyName");
extern fn void* ct_font_copy_full_name(void* font) @cname("CTFontCopyFullName");
extern void* url_attribute @cname("kCTFontURLAttribute");

<*
 The installed font named `name`: a PostScript name ("HiraginoSans-W6"), a full name ("Hiragino Sans W6") or a
 family ("Hiragino Sans", its regular face), case ignored. NOT_FOUND when no installed font has that name. The
 strings come from `allocator`.
*>
fn text::SystemFont? find(Allocator allocator, String name) {
	void* s = cf_string(name);
	if (!s) return NOT_FOUND~; // not UTF-8
	defer cf_release(s);
	void* font = ct_font_create_with_name(s, 0, null);
	if (!font) return NOT_FOUND~;
	defer cf_release(font);

	// CoreText gives a default font for an unknown name, so the name has to match one of its names
	bool named;
	@pool() {
		foreach (copy : (CopyName[]) {
			&ct_font_copy_postscript_name,
			&ct_font_copy_full_name,
			&ct_font_copy_family_name
		}) {
			if (!name.compare_to_ignore_case(copied_string(copy(font), tmem))) named = true;
		}
	};
	if (!named) return NOT_FOUND~;
	return describe(allocator, font);
}

<*
 An installed font that draws the first characters of `chars`, as macOS picks one for the system font, or
 NOT_FOUND. The strings come from `allocator`.
*>
fn text::SystemFont? for_text(Allocator allocator, String chars) {
	void* base = ct_font_create_ui_font_for_language(UI_FONT_SYSTEM, 0, null);
	if (!base) return NOT_FOUND~;
	defer cf_release(base);
	void* s = cf_string(chars);
	if (!s) return NOT_FOUND~; // not UTF-8
	defer cf_release(s);
	void* font = ct_font_create_for_string(base, s, { 0, cf_string_get_length(s) });
	if (!font) return NOT_FOUND~;
	defer cf_release(font);
	return describe(allocator, font);
}

<* The font macOS shows its own interface in, or NOT_FOUND. The strings come from `allocator`. *>
fn text::SystemFont? ui(Allocator allocator) {
	void* font = ct_font_create_ui_font_for_language(UI_FONT_SYSTEM, 0, null);
	if (!font) return NOT_FOUND~;
	defer cf_release(font);
	return describe(allocator, font);
}

alias CopyName @private = fn void*(void* font);

fn text::SystemFont? describe(Allocator allocator, void* font) @private {
	void* url = ct_font_copy_attribute(font, url_attribute);
	if (!url) return NOT_FOUND~;
	defer cf_release(url);
	char[1024] path;
	if (!cf_url_get_file_system_representation(url, true, &path, path.len)) {
		logging::warn("cannot get the path of a system font");
		return NOT_FOUND~;
	}
	return { ((ZString)&path).str_view()
		.copy(allocator), copied_string(ct_font_copy_postscript_name(font), allocator) };
}

fn void* cf_string(String s) @private => cf_string_create_with_bytes(null, s.ptr, s.len, UTF8, false);

// Copy a CFString the caller owns into `allocator` and release it; "" when it is null or too long.
fn String copied_string(void* s, Allocator allocator) @private {
	if (!s) return "";
	defer cf_release(s);
	char[512] buffer;
	if (!cf_string_get_cstring(s, &buffer, buffer.len, UTF8)) return "";
	return ((ZString)&buffer).str_view().copy(allocator);
}
