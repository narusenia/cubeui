// Fonts installed on Linux, found through fontconfig; mirrors fontconfig/fontconfig.h where it is used. libfontconfig
// is opened at run time, so apps run (and find no installed fonts) where it is missing.
module text::system @feat(LINUX);
import std::os, text::logging;

const int MATCH_PATTERN @private = 0; // FcMatchPattern
const int RESULT_MATCH @private = 0; // FcResultMatch
const ZString FAMILY @private = "family";
const ZString FULLNAME @private = "fullname";
const ZString POSTSCRIPT_NAME @private = "postscriptname";
const ZString FILE @private = "file";
const ZString CHARSET @private = "charset";
const ZString HINTING @private = "hinting";
const ZString HINT_STYLE @private = "hintstyle";
const ZString AUTOHINT @private = "autohint";
const int HINT_SLIGHT @private = 1; // FC_HINT_SLIGHT

alias PfnInitLoadConfigAndFonts @private = fn void*();
alias PfnPatternCreate @private = fn void*();
alias PfnPatternDestroy @private = fn void(void*);
alias PfnPatternAddString @private = fn int(void*, ZString, ZString);
alias PfnPatternAddCharSet @private = fn int(void*, ZString, void*);
alias PfnPatternGetString @private = fn int(void*, ZString, int, ZString*);
alias PfnPatternGetInteger @private = fn int(void*, ZString, int, int*);
alias PfnPatternGetCharSet @private = fn int(void*, ZString, int, void**);
alias PfnConfigSubstitute @private = fn int(void*, void*, int);
alias PfnDefaultSubstitute @private = fn void(void*);
alias PfnFontMatch @private = fn void*(void*, void*, int*);
alias PfnCharSetCreate @private = fn void*();
alias PfnCharSetDestroy @private = fn void(void*);
alias PfnCharSetAddChar @private = fn int(void*, uint);
alias PfnCharSetHasChar @private = fn int(void*, uint);

struct Fontconfig @private {
	bool tried;
	void* config; // null when fontconfig is missing
	PfnPatternCreate pattern_create;
	PfnPatternDestroy pattern_destroy;
	PfnPatternAddString pattern_add_string;
	PfnPatternAddCharSet pattern_add_charset;
	PfnPatternGetString pattern_get_string;
	PfnPatternGetCharSet pattern_get_charset;
	PfnPatternGetInteger pattern_get_integer;
	PfnPatternGetInteger pattern_get_bool; // FcBool is an int
	PfnConfigSubstitute config_substitute;
	PfnDefaultSubstitute default_substitute;
	PfnFontMatch font_match;
	PfnCharSetCreate charset_create;
	PfnCharSetDestroy charset_destroy;
	PfnCharSetAddChar charset_add_char;
	PfnCharSetHasChar charset_has_char;
}

// shortcut: loaded on first use without a lock, fine while fonts load on the main thread
Fontconfig fc @private;

<*
 The installed font named `name`: a family ("Noto Sans CJK JP", its regular face), a full name ("Noto Sans CJK JP
 Bold") or a PostScript name ("NotoSansCJKjp-Bold"), case ignored. NOT_FOUND when no installed font has that name.
 The strings come from `allocator`.
*>
fn text::SystemFont? find(Allocator allocator, String name) {
	if (!load()) return NOT_FOUND~;
	void* found;
	@pool() {
		ZString z = name.zstr_tcopy();
		// fontconfig always matches some font, so the match has to carry the name
		foreach (property : (ZString[]) { FAMILY, FULLNAME, POSTSCRIPT_NAME }) {
			void* pattern = fc.pattern_create();
			fc.pattern_add_string(pattern, property, z);
			void* font = match(pattern);
			if (!font) continue;
			if (has_name(font, property, name)) {
				found = font;
				break;
			}
			fc.pattern_destroy(font);
		}
	};
	if (!found) return NOT_FOUND~;
	// outside the pool: `allocator` may be `tmem`
	defer fc.pattern_destroy(found);
	return describe(allocator, found);
}

<* An installed sans-serif font that draws the first character of `chars`, as fontconfig ranks them, or NOT_FOUND. *>
fn text::SystemFont? for_text(Allocator allocator, String chars) {
	if (!load() || !chars.len) return NOT_FOUND~;
	sz length = chars.len;
	Char32 c = conv::utf8_to_char32(chars.ptr, &length) ?? 0;
	if (!c) return NOT_FOUND~;
	void* pattern = fc.pattern_create();
	fc.pattern_add_string(pattern, FAMILY, "sans-serif");
	void* charset = fc.charset_create();
	fc.charset_add_char(charset, c);
	fc.pattern_add_charset(pattern, CHARSET, charset);
	fc.charset_destroy(charset); // the pattern keeps a reference
	void* font = match(pattern);
	if (!font) return NOT_FOUND~;
	defer fc.pattern_destroy(font);

	void* covered;
	if (fc.pattern_get_charset(font, CHARSET, 0, &covered) != RESULT_MATCH || !fc.charset_has_char(covered, c)) {
		return NOT_FOUND~;
	}
	return describe(allocator, font);
}

<* The font fontconfig gives for "sans-serif", which desktops set as their interface font, or NOT_FOUND. *>
fn text::SystemFont? ui(Allocator allocator) {
	if (!load()) return NOT_FOUND~;
	void* pattern = fc.pattern_create();
	fc.pattern_add_string(pattern, FAMILY, "sans-serif");
	void* font = match(pattern);
	if (!font) return NOT_FOUND~;
	defer fc.pattern_destroy(font);
	return describe(allocator, font);
}

<* How fontconfig asks glyphs to be hinted: a style from 0 (none) to 3 (full), and whether by the auto-hinter. *>
struct Hinting {
	int style;
	bool autohint;
}

<*
 How fontconfig's configuration hints the font file at `path`; slight without fontconfig.
 shortcut: rules on family or pixel size (such as unhinting small DejaVu) are not matched, add them when someone
 needs them
*>
fn Hinting hinting(String path) {
	if (!load()) return { HINT_SLIGHT, false };
	void* pattern = fc.pattern_create();
	defer fc.pattern_destroy(pattern);
	@pool() {
		fc.pattern_add_string(pattern, FILE, path.zstr_tcopy());
	};
	fc.config_substitute(fc.config, pattern, MATCH_PATTERN);
	fc.default_substitute(pattern);
	int hinting = 1;
	int autohint = 0;
	Hinting h = { HINT_SLIGHT, false };
	fc.pattern_get_bool(pattern, HINTING, 0, &hinting);
	fc.pattern_get_integer(pattern, HINT_STYLE, 0, &h.style);
	fc.pattern_get_bool(pattern, AUTOHINT, 0, &autohint);
	if (!hinting) h.style = 0;
	h.autohint = autohint != 0;
	return h;
}

// The best installed font for `pattern`, which this destroys; the caller destroys the result. Null when none.
fn void* match(void* pattern) @private {
	defer fc.pattern_destroy(pattern);
	fc.config_substitute(fc.config, pattern, MATCH_PATTERN);
	fc.default_substitute(pattern);
	int result;
	void* font = fc.font_match(fc.config, pattern, &result);
	if (font && result != RESULT_MATCH) {
		fc.pattern_destroy(font);
		return null;
	}
	return font;
}

// Whether one of `font`'s values of `property` is `name`, case ignored.
fn bool has_name(void* font, ZString property, String name) @private {
	ZString value;
	for (int i = 0; fc.pattern_get_string(font, property, i, &value) == RESULT_MATCH; i++) {
		if (!value.str_view().compare_to_ignore_case(name)) return true;
	}
	return false;
}

fn text::SystemFont? describe(Allocator allocator, void* font) @private {
	ZString path;
	if (fc.pattern_get_string(font, FILE, 0, &path) != RESULT_MATCH) return NOT_FOUND~;
	ZString postscript_name;
	if (fc.pattern_get_string(font, POSTSCRIPT_NAME, 0, &postscript_name) != RESULT_MATCH) postscript_name = "";
	return { path.str_view().copy(allocator), postscript_name.str_view().copy(allocator) };
}

// Open libfontconfig and its configuration once; false, after a warning, when that fails.
fn bool load() @private {
	if (fc.tried) return fc.config != null;
	fc.tried = true;
	DylibHandle? library = os::dlopen_try("libfontconfig.so.1");
	if (catch library) {
		logging::warn("no libfontconfig.so.1; installed fonts are not found");
		return false;
	}
	PfnInitLoadConfigAndFonts init = (PfnInitLoadConfigAndFonts)os::dlsym(library, "FcInitLoadConfigAndFonts");
	fc.pattern_create = (PfnPatternCreate)os::dlsym(library, "FcPatternCreate");
	fc.pattern_destroy = (PfnPatternDestroy)os::dlsym(library, "FcPatternDestroy");
	fc.pattern_add_string = (PfnPatternAddString)os::dlsym(library, "FcPatternAddString");
	fc.pattern_add_charset = (PfnPatternAddCharSet)os::dlsym(library, "FcPatternAddCharSet");
	fc.pattern_get_string = (PfnPatternGetString)os::dlsym(library, "FcPatternGetString");
	fc.pattern_get_charset = (PfnPatternGetCharSet)os::dlsym(library, "FcPatternGetCharSet");
	fc.pattern_get_integer = (PfnPatternGetInteger)os::dlsym(library, "FcPatternGetInteger");
	fc.pattern_get_bool = (PfnPatternGetInteger)os::dlsym(library, "FcPatternGetBool");
	fc.config_substitute = (PfnConfigSubstitute)os::dlsym(library, "FcConfigSubstitute");
	fc.default_substitute = (PfnDefaultSubstitute)os::dlsym(library, "FcDefaultSubstitute");
	fc.font_match = (PfnFontMatch)os::dlsym(library, "FcFontMatch");
	fc.charset_create = (PfnCharSetCreate)os::dlsym(library, "FcCharSetCreate");
	fc.charset_destroy = (PfnCharSetDestroy)os::dlsym(library, "FcCharSetDestroy");
	fc.charset_add_char = (PfnCharSetAddChar)os::dlsym(library, "FcCharSetAddChar");
	fc.charset_has_char = (PfnCharSetHasChar)os::dlsym(library, "FcCharSetHasChar");
	if (!init || !fc.pattern_create || !fc.pattern_destroy || !fc.pattern_add_string || !fc.pattern_add_charset
		|| !fc.pattern_get_string
		|| !fc.pattern_get_charset
		|| !fc.pattern_get_integer
		|| !fc.pattern_get_bool
		|| !fc.config_substitute
		|| !fc.default_substitute
		|| !fc.font_match
		|| !fc.charset_create
		|| !fc.charset_destroy
		|| !fc.charset_add_char
		|| !fc.charset_has_char) {
		logging::warn("libfontconfig lacks a function qbui uses; installed fonts are not found");
		return false;
	}
	fc.config = init();
	if (!fc.config) logging::warn("fontconfig found no configuration; installed fonts are not found");
	return fc.config != null;
}
