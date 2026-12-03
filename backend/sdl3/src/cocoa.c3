// The macOS title bar: transparent, with the content under it and the traffic lights kept.
module cubeui_sdl3::cocoa @feat(DARWIN);


const ulong STYLE_FULL_SIZE_CONTENT_VIEW = 1 << 15;
const long TITLE_HIDDEN = 1;

extern fn void* sel_register_name(ZString name) @cname("sel_registerName");
extern fn void objc_msg_send() @cname("objc_msgSend"); // called through the typed pointers below

alias SendBool = fn void(void* obj, void* sel, bool arg);
alias SendLong = fn void(void* obj, void* sel, long arg);
alias SendULong = fn void(void* obj, void* sel, ulong arg);
alias GetULong = fn ulong(void* obj, void* sel);

fn void transparent_titlebar(void* window)
{
	((SendBool)&objc_msg_send)(window, sel_register_name("setTitlebarAppearsTransparent:"), true);
	((SendLong)&objc_msg_send)(window, sel_register_name("setTitleVisibility:"), TITLE_HIDDEN);
	ulong mask = ((GetULong)&objc_msg_send)(window, sel_register_name("styleMask"));
	((SendULong)&objc_msg_send)(window, sel_register_name("setStyleMask:"), mask | STYLE_FULL_SIZE_CONTENT_VIEW);
}
