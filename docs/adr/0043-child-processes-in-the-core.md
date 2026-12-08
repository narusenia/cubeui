# ADR-0043: Child processes in the core, read by a thread each and delivered as messages

- Status: Accepted
- Date: 2026-12-08

## Context

qbed runs build and test tasks (`c3ro build`, `c3ro test`) and `c3fmt`, and wants their output in its Output panel as it comes. With `cx.spawn` it could only run a task that returns once, so it collected up to 512 KiB on a worker until the program exited (qbed's `docs/qbui-gaps.md`, "No streaming child-process helper in qbui"). It also needs the program to run in the project's folder, and `std::os::process::spawn` of c3c 0.8.6 has no working folder: it takes arguments, an environment that replaces the app's, and options, and nothing else. The kit's language server client drives `std::os::process` itself (ADR-0038): a worker blocks on standard output through `Handle.spawn`, a second thread drains standard error and throws it away, and `stop` waits on the UI thread for up to 300 ms for the server to exit.

REQ-APP-003 planned child processes as a workspace member without qbui that an app runs on its own threads. ADR-0041 put file watching in the core instead, because every app would otherwise write the same threads and messages.

## Decision

- Child processes are in the core, as file watching is: `h.run_process(ctx, command, &T.method)` and `cx.run_process(command, &T.method)` start a `Command` (`args`, `cwd`, `env`, `raw_stdout`) and run the entity's method with a `ProcessOutput` (`id`, `kind`, `text`, `exit_code`) for each line of standard output (`STDOUT`) and of standard error (`STDERR`), then once with `EXITED` and the exit code. They return a `ProcessId` for `write_process`, `close_process_input` and `end_process`, on `Cx` and `App`
- `env` adds to the app's environment or replaces a variable of it, as entries such as `NAME=value`; an app that wants an environment of its own uses `std::os::process`
- `raw_stdout` hands standard output on in chunks as read, for a protocol such as a language server's; standard error is always lines, for a log
- Each program has a thread of its own that waits for both streams and a stop signal at once (`poll` with a pipe on macOS and Linux; overlapped named pipes and an event on Windows), so a program that fills one pipe while the app reads the other cannot hang, and stopping never waits on a read. The thread hands outputs to the App under the task lock and wakes the run loop; they become messages at the start of the next frame, as a watch's changes do. The system code is in `qbui::childproc`, which uses no App type
- The core starts programs itself (`posix_spawnp` with a change of folder, `CreateProcessW` with a folder and an environment block) instead of `std::os::process::spawn`, which has no folder. On macOS and Linux each program gets a process group of its own, so ending it ends what it started, such as the compiler a build tool runs
- `end_process(id, grace)` closes the program's input, delivers nothing more, and returns at once; the program's thread gives it `grace` to exit and then kills it. Releasing the entity ends its programs without grace, and `App.free` stops every program before it joins their threads
- On macOS and Linux the app ignores SIGPIPE once it has started a program, so writing to one that exited fails instead of ending the app; programs get the default back
- The kit's language server client runs on it, as ADR-0038 allowed: `lsp::run(cx, command, root, &T.method, cwd:, env:)` starts the server for the entity, the method hands each `ProcessOutput` to `client.receive`, which decodes the server's messages and turns each line of its standard error into a `STDERR` event, and `stop` ends the server with a grace of 300 ms and returns at once. `start`, `read_next_frame` and `process_frame` stay, deprecated, for apps that still drive the client from a worker of their own; the client now takes qbui types (`App`, `Cx`, `ProcessOutput`)
- Rejected: a workspace member without qbui (every app would write the threads and the messages; ADR-0041 decided the same for watching); a thread per stream that blocks on reads (stopping would then depend on the program, and the programs it started, closing their pipes); wrapping the program in `sh -c 'cd ... && exec ...'` to get a folder (no such wrapper on Windows, and a program that cannot start would be an exit code of the shell); `std::os::process` with `ASYNC_OUTPUT` (non-blocking reads, but no way to wait for both streams and a stop together, so it would poll)

## Consequences

- One thread per running program, which sleeps while the program is silent
- Standard input is written on the UI thread: a write waits while the program does not read and its pipe is full
- On Windows, ending a program ends that program only, not the programs it started
- After a program closed both its streams, its exit is looked for every 10 ms until it comes
- Lines are split at `\n`, with a `\r` before it dropped; a line is delivered once it ends, or at the end of the stream
