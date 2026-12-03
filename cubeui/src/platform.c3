module cubeui;

enum EventKind { NONE, QUIT, RESIZE, REDRAW, POINTER_MOVE, POINTER_DOWN, POINTER_UP, SCROLL, KEY_DOWN, KEY_UP }

// Platform events in cubeui's own types; backends translate theirs into these.
struct Event
{
	EventKind kind;
	float x, y;   // pointer position or scroll amount, in logical pixels
	uint button;  // pointer button
	uint key;     // key code
}

// What the App needs from a platform layer and renderer. Backends live outside cubeui.
interface Backend
{
	<* Take the next event; with `wait`, block until one arrives. False when there is none. *>
	fn bool next_event(Event* event, bool wait);
	fn float[<2>] size(); // logical size of the window
	fn void draw(Color clear, Quad[] quads);
}
