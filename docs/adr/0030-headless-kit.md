# ADR-0030: Behavior without a look in kit::headless

- Status: Accepted
- Date: 2026-12-07

## Context

Every kit component (ADR-0029) builds its look from the theme inside the component: a button's padding, colors and corners, a slider's track and thumb, a select's list. An application can change the theme's colors and sizes, but not the shape of a control, so an app with its own design language has to write its controls again from scratch, with the focus, keys, pointer handling and messages that the kit already gets right.

## Decision

- A module `qbui::kit::headless` in the same library holds the behavior of the components without any look: focus, keys, pointer handling, and the messages they send
- Controls without state are macros that put that behavior on an element whose style and children the application gives, and pass the body what it needs to draw the state: `headless::@button`, `headless::@toggle` (checkboxes and switches), `headless::@radio`, `headless::@tab`
- Components with state (`Slider`, `Select`, `ListBox`, `Split`, `MenuBar`) keep their state and input methods, and take a `skin`: the function that renders them, with the component as `self`. Without one they render in the kit's look. A skin builds its elements with headless macros that put the component's handlers on them (`headless::@slider_track`, `headless::@select_button`, `headless::@option`, `headless::@list_row`, `headless::@splitter`)
- `TextField` and `Editor` draw their text, caret, selection and composition themselves, which an application should not have to write again; they take a `Style` for their box and the colors of their parts instead
- `qbui::kit` keeps its API and look, built on `headless`
- Rejected: one function that returns the style of every part of every component (an application cannot change the elements a control is made of, only their styles)
- Rejected: a separate library (`qbui_headless`): the styled kit needs headless, and applications would add two libraries

## Consequences

- An application restyles a control by writing its elements with a headless macro, or a component with state by giving it a skin; behavior and messages stay the kit's
- Tests of behavior run on headless controls and on the kit's look alike
