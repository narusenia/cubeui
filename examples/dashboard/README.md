# dashboard

A sales dashboard. The chosen year's numbers load as a resource on a coroutine of the App (`cx.resource(..., on: COROUTINE)`), which waits without blocking the window, a memo filters them by the chosen region (`cx.memo`), and an effect (`cx.effect`) copies the result where the charts' series point and tells the signals the charts follow, so only the charts draw again. The year and the region are signals set by tabs; while a year loads, a spinner shows and the charts keep the last numbers.

```sh
c3ro run -p dashboard   # from the repository root
```

`test/dashboard_test.c3` checks the loading, the filter and a change of year, and draws the dashboard offscreen against `test/dashboard.ppm`. After an intended change, run `QBUI_UPDATE_REFERENCE=1 mise run test` and look at the new image.
