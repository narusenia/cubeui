# ADR-0037: Toasts kept by the kit, drawn by the app

- Status: Accepted
- Date: 2026-12-08

## Context

Applications such as qbed report things that happen in the background, a save, a build, a lost connection, with short notifications in a corner of the window, as Sonner does for shadcn/ui. What a toast shows differs from app to app, and sometimes from toast to toast (Sonner's `toast.custom`), while the parts that are hard to get right are the same everywhere: timers that wait while the pointer is over the stack, a loading toast that becomes a success, the stacking and its animation, and freeing what a toast keeps. The kit already splits behavior (`kit::headless`) from its look (ADR-0030), and the core's popups could only go next to an anchor or cover the window.

## Decision

- `headless::Toaster` is an entity that keeps the toasts, on the heap so that pointers to them stay valid while others come and go, with copies of their strings and the action's message (a `Kept`). It answers its own timers (`send_after`) and the messages of the stack's elements; the app changes it with `add_toast`, `update_toast`, `dismiss_toast` and `dismiss_toasts`, which take the `Cx` of any handler
- `headless::@toaster` lays out the stack and calls its body once per toast with the toast; the body draws everything in the toast's element. There is no look in the headless part, not even the card. The kit's look is a function the body can call, `kit::toast_card` with a `ToastLook`, and `kit::toasts` is the stack with every toast drawn that way. A toast's `custom` is an app-defined mark for the body to draw it another way; the kit never reads it
- Durations: 0 takes the toaster's, `TOAST_FOREVER` (the largest `Duration`) keeps a toast until it is dismissed, for one toast or as the toaster's; a `LOADING` toast has no timer until it is updated to another kind. While the pointer is over the stack every timer stops and keeps what is left, as Sonner does
- The stack goes in a popup placed inside the window: a new popup side, `INSIDE`, puts a popup inside its anchor at `align` (0 to 1 on each axis), `gap` from its edges, so the core has no notion of toasts. Stacked toasts use `overlay`, the newest last so it is drawn in front, and `y` moves for the older ones peeking out; layout transitions move them between the stack and the list, and a `Tween` per toast slides and fades it in and out, with a timer removing it when it has gone
- Rejected: a toaster as an App global like tooltips' (one per App, and a second window could not have its own); a skin function per toaster as `Slider` has (one look for every toast, where Sonner lets each toast differ); keeping the stack's place in the window by measuring the root element (needs the app to put the toaster where the measure is, and is a frame late)

## Consequences

- Each toast is a focusable element, so Tab passes through the toasts that show
- Older toasts are cut to the height of the front one while stacked; the cut has square corners, so a shadow under a rounded card is cut at its corners
- An app that wants buttons other than the action and the close button draws them in the body, with handlers of its own
