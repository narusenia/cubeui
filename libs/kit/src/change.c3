// What a component sends when the user changes its value.
module qbui::kit;
import qbui;

<*
 Send the message of `on` (from `cx.on_click`) whenever the user changes the value of the component of `handle`: a
 slider, select, list box, text field or editor. Call it in the render that places the component:
 `kit::on_change(cx, self.volume, cx.on_click(&Main.volume_changed));`. Values set from code send nothing.
*>
macro void on_change(Cx* cx, handle, On on) => cx.keep(&handle.peek(cx)!!.changed, on);
