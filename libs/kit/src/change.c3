// What a component sends when the user changes its value.
module qbui::kit;
import qbui;

<*
 Deprecated: use the handle's own method, `handle.on_change(cx, on)`, which every component that reports a change
 has: a slider, select, list box, text field, editor, file tree, command palette or dock.
*>
macro void on_change(Cx* cx, handle, On on) @deprecated("use handle.on_change(cx, on)") => handle.on_change(cx, on);
