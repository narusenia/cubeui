# views

A board that places three counter views. Each counter is its own entity with its own state, and the board only keeps their handles. Each one shows how many times it rendered: clicking a counter renders only that counter, and "reset all" renders the board once and every counter once.

```sh
mise run fonts        # once, for the bundled font
c3ro run -p views     # from the repository root
```
