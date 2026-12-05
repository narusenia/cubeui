# tasks

The left button counts the primes below three million on a worker thread, slowly on purpose. While it runs, the bar moves on a timer and the right button keeps counting clicks: the UI thread only gets the result, as a message to the entity. Press it several times to run several tasks at once; results arrive in the order they finish.

```sh
c3ro run -p tasks              # from the repository root; each task starts a thread
c3ro run -p tasks -- --pool    # tasks share a pool of two workers, so a third waits for one
```
