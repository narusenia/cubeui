# views

A board that places three counter views. Each counter is its own entity with its own state, and the board only keeps their handles. Each one shows how many times it rendered: clicking a counter renders only that counter, and "reset all" renders the board once and every counter once. "step 1 / 10" changes a global that every counter reads in render, so they all render again without the board passing them anything. A name too long for its card ends with an ellipsis.

```sh
mise run fonts        # once, for the bundled font
c3ro run -p views     # from the repository root
```
