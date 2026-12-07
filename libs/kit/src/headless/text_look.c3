// How text fields and editors look beyond the theme: they draw their text, caret and selection themselves, and take
// their box and the colors of those parts from here.
module qbui::kit::headless;
import qbui;

<*
 The look of a text field or an editor in place of the theme's: a color with alpha 0 keeps the theme's. With
 `own_box`, `box` is the style of the outer element; the component keeps what its input needs (the focus, the text
 cursor and its layout) and its font size. Its `focused` colors show while it has the focus.
*>
struct TextLook {
	Style box;
	bool own_box;
	Color text;
	Color muted; // the placeholder of a field, the line numbers of an editor
	Color selection;
	Color caret;
}

<*
 Makes a look from the theme: set as a component's `look_of`, it remakes the look on each render, so the look follows
 theme changes and transitions.
*>
alias TextLookOf = fn TextLook(Theme* theme);

// `color`, or `theme` when it is unset.
fn Color look_color(Color color, Color theme) @private => color.a ? color : theme;
