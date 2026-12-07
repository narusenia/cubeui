// How text fields and editors look beyond the theme; see `kit::headless::TextLook`.
module qbui::kit;
import qbui, qbui::kit::headless;

<* The look of a text field or an editor in place of the theme's; see `kit::headless::TextLook`. *>
alias TextLook = headless::TextLook;

<* Makes a look from the theme, on each render of the component it is set on. *>
alias TextLookOf = headless::TextLookOf;

// `color`, or `theme` when it is unset.
fn Color look_color(Color color, Color theme) @private => color.a ? color : theme;
