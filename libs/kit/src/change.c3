// What a component sends when the user changes its value.
module qbui::kit;
import qbui;

<*
 Send the message of `on` (from `cx.on_click`) whenever the user changes the value of the component of `handle`: a
 slider, select, list box, text field, editor, file tree (a file clicked) or command palette (an item confirmed). Call
 it in the render that places the component: `kit::on_change(cx, self.volume, cx.on_click(&Main.volume_changed));`.
 Values set from code send nothing. The render does not render again when the component changes.
*>
macro void on_change(Cx* cx, handle, On on) => cx.keep(&handle.peek(cx)!!.changed, on);
