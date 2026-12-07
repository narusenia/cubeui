# ADR-0041: File watching in the core, woken by the system and found by comparing listings

- Status: Accepted
- Date: 2026-12-08

## Context

qbed reloads its themes and keymap when they change on disk. Without a watching API it polled them with a one-second timer, reading their times, sizes and a hash of their contents (qbed's `docs/qbui-gaps.md`, "No file-watching API in qbui"). REQ-APP-003 asks for watching a folder tree for created, changed, removed and renamed files, on macOS, Linux and Windows, and planned it, with child processes, as a workspace member without qbui that an application runs on its own workers.

Each system has its own notifier, and they disagree on what they report: FSEvents reports folders, recursively, and coalesces; inotify reports names in one folder, with no recursion and a watch per folder; `ReadDirectoryChangesW` reports names recursively but drops events when its buffer fills; `FindFirstChangeNotificationW` only says that something changed. None tells a file replaced by a rename, as editors save, from a new file the same way, and all can drop or merge events under load.

## Decision

- Watching is in the core, as `Handle.watch(ctx, path, &T.method, recursive, debounce)`, which runs the entity's method with a `FileChange` (`kind`, `path`, `old_path`, `is_dir`) for each change, and `unwatch`. It is a message like any other (ADR-0002, ADR-0013): the method is bound with each change as the event handlers of elements are, so an entity with an update of another message type can watch files
- The system's notifier only wakes the watch: FSEvents on macOS (on a dispatch queue), inotify on Linux (one watch per folder, added as listings find folders), and `FindFirstChangeNotificationW` on Windows. Each watch then waits for the debounce without further changes (at most ten periods for a burst that does not stop), lists the file or folder again with its size, modification time and inode, and compares the listing with the last one. What changed and how is therefore the same on every system, nothing is lost when the notifier merges or drops events, and a file replaced by a rename shows as modified. A removed entry and a created entry with the same inode are one rename
- Where there is no notifier, or the system refuses one, the watch lists again every 500 ms and logs a warning; the API does not change
- Each watch runs on a thread of its own and hands its changes to the App under the task lock, waking the run loop as a finished task does; the changes become messages at the start of the next frame. The system code is in `qbui::fswatch`, which uses no App type, so it can move into a member of its own later without changing the API
- Child processes and pipes stay as they are: the kit's language server client uses `std::os::process` directly (ADR-0038)
- Rejected: a workspace member for watching, as REQ-APP-003 planned (the app would then run its threads and turn changes into messages itself, which every app would write the same way; and the member is one file); `ReadDirectoryChangesW` and FSEvents' file events as the source of changes (each reports differently, and all drop or merge under load, so a comparison would still be needed to be right); polling only (simple, but a large tree is listed every interval even when nothing changes)

## Consequences

- A change costs a listing of the watched path. Watching a large tree recursively, such as a repository with a `build/` or `node_modules/`, lists all of it after each burst; there is no filter yet
- Modification times come with nanoseconds on macOS and Linux and in 100 ns steps on Windows, so two writes of the same size within that step are not told apart
- Windows has no inode in the listing, so a rename there is a removal and a creation
- Links are reported, not followed into, so a link cannot make a listing loop
- On Linux, a watched folder that is removed and made again is not watched again until something else wakes the watch
- Tests watch temporary folders and wait for messages; on macOS they also pass with the notifier forced off, which checks the fallback
