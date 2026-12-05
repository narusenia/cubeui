// Fonts installed on the system, on platforms where cubeui does not look them up yet.
module text::system @feat(!DARWIN);

<*
 The installed font named `name`; NOT_FOUND here.
 shortcut: only macOS finds installed fonts, add fontconfig and DirectWrite with the Linux and Windows backends
*>
fn text::SystemFont? find(Allocator allocator, String name) => NOT_FOUND~;

<* An installed font that draws the first characters of `chars`; NOT_FOUND here. *>
fn text::SystemFont? for_text(Allocator allocator, String chars) => NOT_FOUND~;

<* The font the system shows its own interface in; NOT_FOUND here. *>
fn text::SystemFont? ui(Allocator allocator) => NOT_FOUND~;
