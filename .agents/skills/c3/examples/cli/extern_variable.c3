// A C global variable is declared with `extern` and @cname; a module names its system libraries in one @link.
module extern_variable @feat(DARWIN) @link("CoreText.framework", "CoreFoundation.framework");

extern void* url_attribute @cname("kCTFontURLAttribute"); // a CFStringRef constant of CoreText
extern fn void* ct_font_copy_attribute(void* font, void* attribute) @cname("CTFontCopyAttribute");

fn void* url_of(void* font) => ct_font_copy_attribute(font, url_attribute);
