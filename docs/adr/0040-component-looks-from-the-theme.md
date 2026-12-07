# ADR-0040: Component looks made from the theme

- Status: Accepted
- Date: 2026-12-08

## Context

The kit had four ways to change how a component looks. Slider, Select, ListBox, Split, FileTree, MenuBar and CommandPalette drew in a skin function with the styles written inside it, so an app that wanted another row height or padding copied the whole skin: qbed copied about 310 lines for its file tree, palette and menus that differ from the kit's in sizes, paddings and icon sizes. Dock, TabStrip, TitleBar and Toast took a look struct per render, but the styled `kit::@dock`, `kit::@tab_strip` and `kit::title_bar` gave no way to pass one, so qbed dropped to the headless macros. TextField and Editor had `look_of` on the entity. CommandPalette had a `CommandPaletteLook` that held only sizes, given once at creation. Some look types had a `kit::` name and some only a `kit::headless::` one, and `DockLook` repeated thirteen fields of `TabStripLook`.

## Decision

- Every styled component draws from a look: a struct of the styles of its parts, with its sizes and icons, named `<Component>Look`, which `kit::<component>_look(Theme*)` makes. An app changes a look by taking the kit's and setting the fields that differ
- A component takes its look as `look_of`, a `fn <Component>Look(Theme* theme)` (`<Component>LookOf`) called on each render, so the look follows theme changes and transitions; `null` is the kit's look. An entity holds it in a `look_of` field, as TextField and Editor did; a function or macro drawn in render takes a `look_of` argument after its other optional arguments
- The kit's skins read every style, size and icon from the look; `skin` stays the way to replace the drawing entirely, and the headless macros the way to build a component of the app's own
- A look struct lives in `kit::headless` beside the component whose entity holds its `look_of` (as `TextLook` does); `ToastLook`, used only by the styled kit, stays in `kit`. Every look, `LookOf` and skin type an app names has a `kit::` alias
- `DockLook` holds a `TabStripLook` as its first, `inline` member: the dock's tabs take the tab strip's styles, and `look.title` still reads `look.tab_strip.title`. The dock's own `label` (a tool panel tab's row) and `strip` shadow the tab strip's fields of those names; a document tab's row is `look.tab_strip.label`, which replaces `document_label`
- `CommandPaletteLook` keeps its sizes, which the headless palette lays its list out with, and gains the styles. Sizes given at creation still apply when `look_of` is not set; with `look_of`, the skin stores the look it makes in the palette's `look`
- The kit's default looks reproduce the skins' former styles exactly; element trees of the defaults are unchanged
- Rejected: a `look` field set once at creation (it would not follow theme changes, which TextField's `look_of` already does); an optional `XLook*` argument for macros beside `look_of` fields for entities (two shapes for one idea); a skin per size option (every app would still copy the drawing)

## Consequences

- qbed replaces its copied file tree, palette and menu skins with three short look functions, and calls `kit::@dock(..., look_of: &workspace_dock_look)`; it renames `look.document_label` to `look.tab_strip.label`
- Some drawing is not reachable through a look, such as qbed's 2 px accent before the active file and the highlighted palette row; an app that wants it keeps a skin of its own
- A new styled component adds a look struct, its `_look` function and `look_of`, and its skin reads only from the look
