// Fonts installed on Windows, found through DirectWrite; mirrors dwrite.h, dwrite_2.h and winnls.h where it is used.
// COM methods are called by their slot in the interface's vtable.
module text::system @feat(WIN32) @link("dwrite");
import std::os::win32, text::logging;

const uint WEIGHT_REGULAR @private = 400;
const uint STRETCH_NORMAL @private = 5;
const uint STYLE_NORMAL @private = 0;
const uint POSTSCRIPT_NAME @private = 17; // DWRITE_INFORMATIONAL_STRING_POSTSCRIPT_NAME
const int LOCALE_NAME_MAX_LENGTH @private = 85;
const Win32_HRESULT E_NOINTERFACE @private = (Win32_HRESULT)0x80004002;
// The font Windows shows its own interface in since Vista.
const String UI_FAMILY @private = "Segoe UI";

const Win32_GUID IID_FACTORY2 @private = {
	0x0439fc60,
	0xca44,
	0x4994,
	{ 0x8d, 0xee, 0x3a, 0x9a, 0xf7, 0xb7, 0x32, 0xec }
};
const Win32_GUID IID_LOCAL_LOADER @private = {
	0xb2d9f3ec,
	0xc9fe,
	0x4a11,
	{ 0xa2, 0xec, 0xd8, 0x62, 0x08, 0xf7, 0xc0, 0xa2 }
};

<* Any COM interface: a pointer to its table of methods. *>
struct Com {
	void** vtable;
}

const FACTORY_GET_SYSTEM_FONT_COLLECTION @private = 3;
const FACTORY2_GET_SYSTEM_FONT_FALLBACK @private = 26;
const COLLECTION_GET_FONT_FAMILY @private = 4;
const COLLECTION_FIND_FAMILY_NAME @private = 5;
const FAMILY_GET_FIRST_MATCHING_FONT @private = 7;
const FONT_GET_INFORMATIONAL_STRINGS @private = 9;
const FONT_CREATE_FONT_FACE @private = 13;
const FACE_GET_FILES @private = 4;
const FILE_GET_REFERENCE_KEY @private = 3;
const FILE_GET_LOADER @private = 4;
const LOCAL_LOADER_GET_FILE_PATH_LENGTH @private = 4;
const LOCAL_LOADER_GET_FILE_PATH @private = 5;
const STRINGS_GET_STRING_LENGTH @private = 7;
const STRINGS_GET_STRING @private = 8;
const FALLBACK_MAP_CHARACTERS @private = 3;

alias QueryInterface @private = fn Win32_HRESULT(Com*, Win32_GUID*, void**);
alias Release @private = fn uint(Com*);
<* A COM method that hands out one object, such as IDWriteFont::CreateFontFace. *>
alias GetObject = fn Win32_HRESULT(Com*, Com**);
alias GetSystemFontCollection @private = fn Win32_HRESULT(Com*, Com**, Win32_BOOL);
alias GetFontFamily @private = fn Win32_HRESULT(Com*, uint, Com**);
alias FindFamilyName @private = fn Win32_HRESULT(Com*, Win32_WCHAR*, uint*, Win32_BOOL*);
alias GetFirstMatchingFont @private = fn Win32_HRESULT(Com*, uint, uint, uint, Com**);
alias GetInformationalStrings @private = fn Win32_HRESULT(Com*, uint, Com**, Win32_BOOL*);
alias GetFiles @private = fn Win32_HRESULT(Com*, uint*, Com**);
alias GetReferenceKey @private = fn Win32_HRESULT(Com*, void**, uint*);
alias GetFilePathLength @private = fn Win32_HRESULT(Com*, void*, uint, uint*);
alias GetFilePath @private = fn Win32_HRESULT(Com*, void*, uint, Win32_WCHAR*, uint);
alias GetStringLength @private = fn Win32_HRESULT(Com*, uint, uint*);
alias GetString @private = fn Win32_HRESULT(Com*, uint, Win32_WCHAR*, uint);
alias MapCharacters @private = fn Win32_HRESULT(
	Com*,
	Com*,
	uint,
	uint,
	Com*,
	Win32_WCHAR*,
	uint,
	uint,
	uint,
	uint*,
	Com**,
	float*
);

extern fn Win32_HRESULT create_factory(CInt type, Win32_GUID* iid, Com** factory) @cname("DWriteCreateFactory");
extern fn CInt get_user_default_locale_name(Win32_WCHAR* name, CInt length) @cname("GetUserDefaultLocaleName");

Com* factory @private; // IDWriteFactory2, kept for the life of the process
bool tried @private;

<*
 The installed font whose family is `name` ("Yu Gothic", its regular face), case ignored. NOT_FOUND when no installed
 family has that name. The strings come from `allocator`; scratch memory comes from `tmem`, so call it inside a
 `@pool` that outlives the result when `allocator` is `tmem`.
 shortcut: family names only, not full or PostScript names; match those through the font set API when an app asks
*>
fn text::SystemFont? find(Allocator allocator, String name) {
	Com* font = matching_font(name)!;
	defer release(font);
	return describe(allocator, font);
}

<*
 An installed font that draws the first character of `chars`, as DirectWrite falls back for the user's locale. Memory
 as in `find`.
*>
fn text::SystemFont? for_text(Allocator allocator, String chars) {
	if (!load() || !chars.len) return NOT_FOUND~;
	sz length = chars.len;
	if (!(conv::utf8_to_char32(chars.ptr, &length) ?? 0)) return NOT_FOUND~;
	Char16[] first = chars[:length].to_temp_utf16()!!;
	Com* fallback;
	if (call(factory, FACTORY2_GET_SYSTEM_FONT_FALLBACK, GetObject, &fallback) < 0) return NOT_FOUND~;
	defer release(fallback);

	TextSource source = { .vtable = &source_methods };
	source.units = (uint)first.len;
	source.text[:first.len] = first[..];
	get_user_default_locale_name(&source.locale, LOCALE_NAME_MAX_LENGTH);
	uint mapped;
	Com* font;
	float scale;
	WString base = UI_FAMILY.to_temp_wstring()!!;
	MapCharacters map = (MapCharacters)fallback.vtable[FALLBACK_MAP_CHARACTERS];
	Win32_HRESULT result = map(
		fallback,
		(Com*)&source,
		0,
		source.units,
		null,
		base,
		WEIGHT_REGULAR,
		STYLE_NORMAL,
		STRETCH_NORMAL,
		&mapped,
		&font,
		&scale
	);
	if (result < 0 || !font) return NOT_FOUND~;
	defer release(font);
	return describe(allocator, font);
}

<* The font Windows shows its own interface in, or NOT_FOUND. *>
fn text::SystemFont? ui(Allocator allocator) => find(allocator, UI_FAMILY);

// The regular face of the installed family `name`, to release; NOT_FOUND when there is no such family.
fn Com*? matching_font(String name) @private {
	if (!load()) return NOT_FOUND~;
	Com* collection;
	if (call(factory, FACTORY_GET_SYSTEM_FONT_COLLECTION, GetSystemFontCollection, &collection, 0) < 0) {
		return NOT_FOUND~;
	}
	defer release(collection);
	uint index;
	Win32_BOOL exists;
	WString? z = name.to_temp_wstring();
	if (catch z) return NOT_FOUND~; // not UTF-8
	if (call(collection, COLLECTION_FIND_FAMILY_NAME, FindFamilyName, z, &index, &exists) < 0 || !exists) {
		return NOT_FOUND~;
	}
	Com* family;
	if (call(collection, COLLECTION_GET_FONT_FAMILY, GetFontFamily, index, &family) < 0) return NOT_FOUND~;
	defer release(family);
	Com* font;
	Win32_HRESULT result = call(
		family,
		FAMILY_GET_FIRST_MATCHING_FONT,
		GetFirstMatchingFont,
		WEIGHT_REGULAR,
		STRETCH_NORMAL,
		STYLE_NORMAL,
		&font
	);
	if (result < 0) return NOT_FOUND~;
	return font;
}

// The file and PostScript name of an IDWriteFont; NOT_FOUND when it is not a local file, such as a downloaded font.
fn text::SystemFont? describe(Allocator allocator, Com* font) @private {
	Com* face;
	if (call(font, FONT_CREATE_FONT_FACE, GetObject, &face) < 0) return NOT_FOUND~;
	defer release(face);
	uint count = 1;
	Com* file;
	if (call(face, FACE_GET_FILES, GetFiles, &count, &file) < 0 || !count) return NOT_FOUND~;
	defer release(file);
	return { path_of(allocator, file)!, postscript_name(allocator, font) };
}

fn String? path_of(Allocator allocator, Com* file) @private {
	void* key;
	uint key_size;
	if (call(file, FILE_GET_REFERENCE_KEY, GetReferenceKey, &key, &key_size) < 0) return NOT_FOUND~;
	Com* loader;
	if (call(file, FILE_GET_LOADER, GetObject, &loader) < 0) return NOT_FOUND~;
	defer release(loader);
	Com* local;
	if (call(loader, 0, QueryInterface, &IID_LOCAL_LOADER, (void**)&local) < 0) return NOT_FOUND~;
	defer release(local);

	uint length;
	if (call(local, LOCAL_LOADER_GET_FILE_PATH_LENGTH, GetFilePathLength, key, key_size, &length) < 0) {
		return NOT_FOUND~;
	}
	Win32_WCHAR[] path = alloc::new_array(tmem, Win32_WCHAR, (sz)length + 1);
	if (call(local, LOCAL_LOADER_GET_FILE_PATH, GetFilePath, key, key_size, path.ptr, length + 1) < 0) {
		return NOT_FOUND~;
	}
	return string::from_utf16(allocator, path[:length]);
}

// Empty when the font has no PostScript name; then the first face of a collection is used.
fn String postscript_name(Allocator allocator, Com* font) @private {
	Com* strings;
	Win32_BOOL exists;
	if (call(font, FONT_GET_INFORMATIONAL_STRINGS, GetInformationalStrings, POSTSCRIPT_NAME, &strings, &exists) < 0) {
		return "";
	}
	if (!exists) return "";
	defer release(strings);
	uint length;
	if (call(strings, STRINGS_GET_STRING_LENGTH, GetStringLength, 0, &length) < 0) return "";
	Win32_WCHAR[] name = alloc::new_array(tmem, Win32_WCHAR, (sz)length + 1);
	if (call(strings, STRINGS_GET_STRING, GetString, 0, name.ptr, length + 1) < 0) return "";
	return string::from_utf16(allocator, name[:length]) ?? "";
}

<* Call the method in `$slot` of `object`'s vtable as a `$Method`, with the remaining arguments. *>
macro call(Com* object, $slot, $Method, ...) => (($Method)object.vtable[$slot])(object, ...$vaarg);

<* Release one reference to `object`. *>
fn void release(Com* object) => ((Release)object.vtable[2])(object);

<* The process's shared IDWriteFactory2, or null before Windows 8.1. *>
fn Com* factory2() => load() ? factory : null;

// Create the shared DirectWrite factory once; false, after a warning, when that fails (before Windows 8.1).
fn bool load() @private {
	if (tried) return factory != null;
	tried = true;
	Win32_HRESULT result = create_factory(0, &IID_FACTORY2, &factory); // DWRITE_FACTORY_TYPE_SHARED
	if (result < 0) {
		logging::warn("cannot create a directwrite factory (0x%08x); installed fonts are not found", result);
		factory = null;
	}
	return factory != null;
}

// The IDWriteTextAnalysisSource MapCharacters reads: one character in the user's locale, on the stack of `for_text`.
struct TextSource @private {
	void** vtable;
	Win32_WCHAR[2] text;
	uint units;
	Win32_WCHAR[LOCALE_NAME_MAX_LENGTH] locale;
}

void*[8] source_methods @private = {
	&source_query_interface,
	&source_add_ref,
	&source_add_ref,
	&source_text_at,
	&source_text_before,
	&source_reading_direction,
	&source_locale_name,
	&source_number_substitution
};

fn Win32_HRESULT source_query_interface(TextSource* self, Win32_GUID* iid, void** object) @private {
	*object = null;
	return E_NOINTERFACE;
}

// The source lives on the stack, so counting references does nothing.
fn uint source_add_ref(TextSource* self) @private => 1;

fn Win32_HRESULT source_text_at(TextSource* self, uint position, Win32_WCHAR** text, uint* length) @private {
	*text = position < self.units ? &self.text[position] : null;
	*length = position < self.units ? self.units - position : 0;
	return 0;
}

fn Win32_HRESULT source_text_before(TextSource* self, uint position, Win32_WCHAR** text, uint* length) @private {
	*text = position && position <= self.units ? &self.text : null;
	*length = position <= self.units ? position : 0;
	return 0;
}

fn CInt source_reading_direction(TextSource* self) @private => 0; // left to right

fn Win32_HRESULT source_locale_name(TextSource* self, uint position, uint* length, Win32_WCHAR** locale) @private {
	*length = position < self.units ? self.units - position : 0;
	*locale = &self.locale;
	return 0;
}

fn Win32_HRESULT source_number_substitution(
	TextSource* self,
	uint position,
	uint* length,
	void** substitution
) @private {
	*length = position < self.units ? self.units - position : 0;
	*substitution = null;
	return 0;
}
