// Helpers over the Objective-C runtime, and the frameworks the backend links.
module qbui_macos @link("Metal.framework", "QuartzCore.framework", "AppKit.framework", "CoreGraphics.framework");
import std::os::darwin::objc;

<* NSUTF8StringEncoding. *>
const ulong UTF8_ENCODING = 4;

<* An autoreleased NSString holding `text`; call inside an autorelease pool. *>
fn ObjId nsstring(String text) {
	ObjId made = objc::@class("NSString").alloc()
		.send(ObjId, "initWithBytes:length:encoding:", (void*)text.ptr, (ulong)text.len, UTF8_ENCODING);
	return made.send(ObjId, "autorelease");
}

<* An autoreleased NSString holding `text`; call inside an autorelease pool. *>
fn ObjId objc_string(ZString text) => objc::@class("NSString").send(ObjId, "stringWithUTF8String:", text);

<* The UTF-8 bytes of the NSString `text`, valid as long as `text` is; empty for null. *>
fn String utf8(ObjId text) {
	if (!text) return "";
	ZString bytes = text.send(ZString, "UTF8String");
	return bytes ? bytes.str_view() : "";
}

<* AppKit's NSPoint (CGPoint). *>
struct NSPoint {
	double x, y;
}

<* AppKit's NSSize (CGSize). *>
struct NSSize {
	double w, h;
}

<* AppKit's NSRect (CGRect). *>
struct NSRect {
	double x, y, w, h;
}

<* Foundation's NSRange, in UTF-16 code units. *>
struct NSRange {
	ulong location, length;
}

<* Foundation's NSNotFound. *>
const ulong NOT_FOUND = long::max;

extern fn bool class_add_protocol(ObjClass cls, void* protocol) @cname("class_addProtocol");
extern fn void* objc_get_protocol(ZString name) @cname("objc_getProtocol");
