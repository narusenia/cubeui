# cubeui

A GPU-accelerated UI library for [C3](https://c3-lang.org), in the spirit of [gpui](https://github.com/zed-industries/zed/tree/main/crates/gpui).

- **Easy to write**: Tailwind-like styles as struct literals, element trees as macros
- **Easy to maintain**: state in entities reached through handles, one-way dependencies between modules
- **Easy to debug**: the element tree, layout, entity state and messages can be observed
- **Light and fast**: a small binary, few dependencies, GPU drawing
- **Cross-platform**: macOS first, then Linux and Windows with native backends

Status: early. The repository holds the requirements, decisions and the workspace skeleton; nothing draws yet. See [docs/requirements/overview.md](docs/requirements/overview.md) and [docs/implementation/roadmap.md](docs/implementation/roadmap.md).

## The shape of the API

A sketch of where the API is heading ([ADR-0002](docs/adr/0002-entity-state-model.md), [ADR-0004](docs/adr/0004-struct-literal-styles-and-element-macros.md)); it does not compile yet.

```c3
struct Counter { int count; }
enum CounterMsg { INC, DEC }

fn void Counter.update(&self, Cx* cx, CounterMsg msg)
{
	switch (msg)
	{
		case INC: self.count++;
		case DEC: self.count--;
	}
	cx.notify();
}

fn void Counter.render(&self, Cx* cx)
{
	@div(cx, { .flex = ROW, .gap = 2, .p = 4, .bg = theme::SURFACE })
	{
		@button(cx, "-", on_click: cx.send(self, CounterMsg.DEC));
		cubeui::text(cx, string::tformat("%d", self.count));
		@button(cx, "+", on_click: cx.send(self, CounterMsg.INC));
	};
}
```

- State lives in entities; events arrive as messages, not closures
- One context type, `Cx`
- The element tree is rebuilt on each render in a per-frame arena, so there is nothing to free

## Layout

The repository is a [c3ro](https://github.com/NaruseNia/c3ro) workspace ([ADR-0001](docs/adr/0001-repository-workspace.md)):

| Member | Content |
|---|---|
| `cubeui/` | The core: App, entities, element tree, styles, input, animation, debugging |
| `flex/` | The flex layout engine; does not import cubeui, so it can be split out |
| `text/` | Fonts, shaping and the glyph atlas; does not import cubeui, so it can be split out |

Backends (`backend/sdl3/`, later native ones) and `examples/` are added as their code arrives.

## Development

```sh
mise install          # c3c 0.8.6 and c3ro 0.3.0
mise run build        # build every member
mise run test         # unit tests, then the boundary checks
```

Agents and contributors start at [AGENTS.md](AGENTS.md).

## License

Dual-licensed under MIT ([LICENSE-MIT](LICENSE-MIT)) or Apache-2.0 ([LICENSE-APACHE](LICENSE-APACHE)).
