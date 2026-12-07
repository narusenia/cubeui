# ADR-0016: Views follow what they read, and globals are entities

- Status: Accepted
- Date: 2026-12-05

## Context

A view renders only when it is notified. State shared by several views (settings, the signed-in user, a document) lives in an entity, and every view that shows it needs its handle passed down through the views in between. When the shared entity changes, only that entity is notified; the views that read it keep showing old values unless the code notifies each of them by hand. gpui answers with `cx.observe` subscriptions and `Global` types, which have to be written and kept in step with what render reads.

## Decision

- While a view renders, `handle.get(cx)` records the entity it reads; when that entity is notified, the views that read it in their last render render again. The record is rebuilt on every render, so there is nothing to subscribe or unsubscribe
- Global state is one entity per type that the App keeps: `qbui::set_global(ctx, value)` creates it, `cx.global(Type)` reads it from any view and records the read like `handle.get`
- Changes still go through messages or `notify`, as for any entity (ADR-0002)

## Consequences

- No hand-written subscriptions, and shared state needs no handles passed down
- Reads outside render (in `update`) are not recorded; an entity that keeps state derived in `update` still asks for what it needs with messages
- A view that reads a large entity renders again on every notify of it, even when the part it shows did not change; splitting the entity is the answer, as in gpui
- Later: a read that must not render the reader again, such as keeping a component's handler, uses `handle.peek(cx)`; a change only the entity shows, such as a caret blink, uses `cx.repaint()`, which renders it without its readers. Without them a blink rendered every view that kept a handler of the field
