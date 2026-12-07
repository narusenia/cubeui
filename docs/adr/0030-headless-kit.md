# ADR-0030: Behavior without a look in kit::headless

- Status: Accepted
- Date: 2026-12-07

## Context

Every kit component (ADR-0029) builds its look from the theme inside the component: a button's padding, colors and corners, a slider's track and thumb, a select's list. An application can change the theme's colors and sizes, but not the shape of a control, so an app with its own design language has to write its controls again from scratch, with the focus, keys, pointer handling and messages that the kit already gets right.

## Decision

- A module `qbui::kit::headless` in the same library holds the behavior of the components without any look: focus, keys, pointer handling, and the messages they send
- Controls without state are macros that put that behavior on an element whose style and children the application gives, and pass the body what it needs to draw the state: `headless::@button`, `headless::@toggle` (checkboxes and switches), `headless::@radio`, `headless::@tab`
- Components with state (`Slider`, `Select`, `ListBox`, `Split`, `MenuBar`) live in `headless` with their state, input methods and messages, and take a `skin`: the function that renders them, with the component as `self`; without one they draw nothing. A skin builds its elements with headless macros that put the component's handlers on them (`@slider_track`, `@select_button`, `@select_list`, `@option`, `@list_box`, `@list_row`, `@splitter`, `@menu_title`, `@menu_popup`, `@menu_item`)
- `headless` never imports the styled kit; `mise run check:deps` checks it
- `TextField` and `Editor` draw their text, caret, selection and composition themselves, which an application should not have to write again; they take a `Style` for their box and the colors of their parts instead
- `qbui::kit` keeps its API and look, built on `headless`: `kit::Slider` is an alias of `headless::Slider`, and `kit::slider` makes one with the kit's skin (`kit::slider_skin`), which an app may also call from a skin of its own
- Added 2026-12-08: `FileTree` and `CommandPalette` live in `headless` with skins as well (`@file_tree_list`, `@file_tree_row`, `@palette`, `@palette_list`, `@palette_row`); the tab strip and the title bar, which have no state, take a look of styles (`TabStripLook`, `TitleBarLook`, as `@dock` takes a `DockLook`) and a body for the content of each tab or of the bar. `TextField`, `TextLook` and fuzzy matching moved into `headless`, since the palette's search field is a text field; the kit keeps their names as aliases. The editor and its completion list stay in the styled kit: they are driven by `TextLook` already, and the list's items carry their icon and detail
- Rejected: one function that returns the style of every part of every component (an application cannot change the elements a control is made of, only their styles)
- Rejected: a separate library (`qbui_headless`): the styled kit needs headless, and applications would add two libraries

## Consequences

- An application restyles a control by writing its elements with a headless macro, or a component with state by giving it a skin; behavior and messages stay the kit's
- Tests of behavior run on headless controls and on the kit's look alike
