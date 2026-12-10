# Known limitations (v0.1 to v0.7)

Gaps accepted for the stages in the roadmap. Each entry names where it would be fixed.

## Fonts (REQ-TEXT-001)

- The bundled font, Noto Sans JP (SIL OFL), is not committed: `mise run fonts` downloads it into `test/fonts/` from a pinned google/fonts commit and checks its hash, so the first test run needs network access
- HarfBuzz is built from source by `tools/recipes/harfbuzz.lua`

## Glyph atlas (REQ-TEXT-002)

- One atlas serves every font of the App: its key is the chain's number, the font's place in it, the glyph and the size; chains past 127 or longer than 256 fonts would share keys
- The atlas starts at 1024 x 1024 and doubles its height when full, up to 8192; it never evicts, so past that a glyph returns `ATLAS_FULL`
- Variable fonts load at weight 400; `Font.set_weight` changes it for the font and its fallbacks, and the atlas key does not include the weight, so change it before drawing

## Fallback and installed fonts (REQ-TEXT-004)

- macOS (CoreText), Linux (fontconfig, opened at run time) and Windows (DirectWrite) find installed fonts. On Windows `load_system_font` takes family names only, not full or PostScript names; the interface font is Segoe UI, and the fallback for a character is the font DirectWrite's system fallback picks for the user's locale. On Linux the interface font is what fontconfig gives for `sans-serif`, and the fallback for a character is the sans-serif font fontconfig ranks first among those that have it
- Line height and the baseline come from the first font; a taller fallback glyph can reach past the line

## Text layout (REQ-TEXT-003)

- A word longer than the line breaks between characters, keeping combining marks, variation selectors, skin tones and zero width joiner sequences with their letter; other grapheme cluster rules (Hangul jamo, Indic conjuncts) are not followed
- When the atlas is at its largest, the rest of the line is not drawn
- `.ellipsis` and `max_lines` cut at the end only, not in the middle; the cut keeps marks with their letter as line breaks do
- Tab stops are counted from the start of the text or its last newline, not from the start of a wrapped line
- OpenType features apply to a whole font id, up to eight, not to runs of a text
- The example is `examples/text_demo`, since a member named `text` would clash with the `text` library

## Color emoji (REQ-EDIT-010)

- Color glyphs are kept in the image atlas, one bitmap for each size and display scale, and are never evicted; when the atlas is full they are drawn from their outlines (often empty) instead
- CoreText draws any color font; HarfBuzz and the engines on it (FreeType, DirectWrite) draw embedded PNG images (sbix, CBDT) and COLR version 0 layers, not COLR version 1 gradients or SVG glyphs, and a layer in the text color is drawn black
- Only the macOS headless render is checked against a reference image: CI on Linux has no color emoji font, and the unit test skips there
- Sequences joined by U+200D and flags shape to one glyph only when the font has a ligature for them

## Bidirectional text (REQ-EDIT-013)

- Right-to-left runs are drawn in visual order, but carets, selection and hit testing still walk the text in logical order, so a caret in Hebrew or Arabic moves the wrong way on screen
- Each line is its own paragraph, its direction taken from its first strong character; there are no explicit embeddings or isolates (U+202A to U+2069), and the alignment does not follow the direction
- Character classes come from Unicode blocks, not the full UnicodeData.txt table, so rare characters can get the wrong class
- A stretch of text that the first font lacks is reordered again by the fallback font on its own, so when it begins at a strong character of the other direction from the line, its runs can come out in the other order

## No hinting (REQ-TEXT-002)

- The HarfBuzz engine, which tests ask for by name, rasterizes without hinting; the default engines of each OS hint, or rasterize as the OS does
- Linux (FreeType) hints glyph bitmaps but places them with HarfBuzz's unhinted advances, so with medium or full hinting a glyph's width can differ from its advance by a fraction of a pixel

## Flex layout gaps (REQ-STYLE-003)

- Only rows wrap (`.wrap`), not columns. Rows that do not wrap shrink their children, in proportion to their widths and down to `min_w`; children with a set `w` never shrink, and columns never shrink, so what does not fit overflows (put it in a scroll region). A wrapping row has no `align-content`: its lines stack from the top
- No auto margins: a box with `.grow = 1` between siblings pushes them apart as `margin: auto` does. Margins do not collapse
- Scroll regions do not take their content's size (as CSS gives them a minimum size of 0), so they get their size from `w` / `h`, `grow` or stretch; this stands in for shrink
- A width, height or basis of 0 means "not set" (ADR-0045); an explicit 0 is written `qbui::ZERO`, negative zero, so a computed size that comes out as -0.0 counts as an explicit 0 too. Other lengths (padding, margins, gaps) have no "not set", so 0 is 0

## Styles and elements (REQ-STYLE-001, REQ-STYLE-002)

- `x` and `y` do not move siblings, and the scrolled content of a scroll region does not count them
- No default values in struct literals beyond zero; presets are constants to splat (ADR-0020)

## Drawing (REQ-GFX-002, REQ-GFX-004)

- Scroll regions and `clip` cut to a rounded rect; `fade` dims a subtree
- `rotate` and `scale` turn and scale only by drawing: clips are applied where elements were laid out, so a clip outside a turned element cuts it as if it had not turned; pointer handlers get positions before the turn; text and icons are drawn at their laid-out size and stretched, so scaled-up text is soft; transitions do not move them; a shader element (`cx.shader`) ignores them, its own and its parents'; and they cannot skew
- Gradients have at most eight stops, interpolated in sRGB (premultiplied); a transition between gradients of different kinds or stop counts jumps
- Shadows fade with a smoothstep over the blur radius, not a true Gaussian
- A quad reaches the shader as 16 vertex attributes of four floats, the most Vulkan promises everywhere: a new per-quad field needs another packed in or quads read from a storage buffer
- Shaders are generated as MSL for Metal and SPIR-V for Vulkan; no DXIL, as Windows draws through Vulkan
- Reference images are binary PPM without alpha, compared with a tolerance of 2 per channel

## Theme tokens (REQ-STYLE-005)

- Styles take the token's value when render runs, so `set_theme` renders every entity again, on every frame while the colors move (REQ-STYLE-006)
- A theme change moves the colors; spacing, radius and font size change at once

## Animation (REQ-ANIM-001 to 008)

- An animating view renders on every frame while its animation runs; a Timeline with `repeat = FOREVER` keeps frames coming until `stop`
- A Timeline holds at most 16 parts (`TIMELINE_PARTS`)
- Springs step in 1 ms, so a spring read after a long pause catches up in many small steps; they stop once within 0.001 of the target
- Style transitions move colors and fade, and with `layout` the rect: a size transition does not lay the children out again on each frame, and an element moved by another animation lags behind it, so `layout` is opt-in
- Elements are matched across frames by their place in the tree unless `Style.key` is set; one that changes place without a key starts over instead of moving
- Keys leave out the entity's generation: an entity created in the slot of one released in the same frame may take over its transitions
- Two elements with a transition and the same key: only the first moves, with a warning
- With `layout`, a window resize moves the element over the transition too
- A color moving to or from an unset color (alpha 0) fades the alpha of the other color
- `cx.tween` and `cx.spring` are told apart by entity, source line and `key`, then by call order: calls in a loop without a `key` swap motions when the items change order. Inside a macro they see the caller's line. The first call shows its target at once, so an element that should grow in needs a field Tween
- Elements leave by animating to nothing in a Tween the view holds; there is no exit animation for an element that its view simply stops rendering

## Styled text runs (REQ-EDIT-001)

- Runs set the color, a background and an underline, not the weight or italic: a second weight needs its own font chain, and a line is shaped and measured in one chain; until runs can change the font, bold or italic text is a separate element in another `FontId`

## Lists of visible rows (REQ-EDIT-003)

- `cx.@uniform_list` takes rows of one height; `cx.@list` takes the heights in a `RowHeights` the caller keeps, so rows not yet measured count at an estimate and the scroll bar moves as they are
- It learns its height from the layout of the frame before, so its first frame renders the rows of a view `LIST_FIRST_VIEW` (2000 logical pixels) high

## Popups (REQ-EDIT-005)

- A popup is not cut by its ancestors' clip or scroll region, so it still shows when its anchor scrolls out of view
- Popups are laid out against the window's size; a popup larger than the window is pinned to its top-left corner

## Menus (REQ-EDIT-008)

- On Windows a menu item's id must fit 16 bits, so a menu bar holds fewer than 65536 items
- Menus are the App's, not a window's: one menu bar and one open context menu at a time, drawn by the `MenuBar` that rendered last, and `cx.show_menu` opens on the window of the last event. Apps with several windows that draw the kit's menus place a `MenuBar` in one window

## File dialogs and closing windows (REQ-EDIT-009)

- A file dialog is modal and blocking: nothing draws, and no timer, task or message is handled, until it closes
- On Linux it needs the desktop portal (xdg-desktop-portal with a GTK or KDE backend) on the session bus; without one `choose_files` logs a warning and returns no paths. Not yet tried by hand on a Linux desktop
- On macOS the offered files are set with `allowedFileTypes`, deprecated since macOS 12 but still honored
- On Windows the dialogs are the common dialogs of comdlg32, not the newer IFileDialog; they look the same on Windows 10 and 11. A folder is picked in the shell's older folder tree (SHBrowseForFolder), one at a time, with paths under 260 characters. Not yet tried by hand
- Quitting with guarded windows closes the other windows at once, so cancelling in one leaves only the guarded windows open
- There is no message box of the system: an app asks in its own elements, as `examples/editor` does in a bar

## Components (REQ-EDIT-015)

- A tooltip also shows when the focus comes into its element by a press, not only by Tab
- A select's options are one line each, and its list may be wider than the window
- A slider or list box of width 0 grows with `grow` to fill its parent; in a column that is its height, so give it a width or wrap it in a row
- A dialog does not close when its scrim is pressed: a press on the panel would reach the scrim too; the app adds a close button or uses Escape

## Completion and syntax colors in the code editor

- Completion offers words of the text within 512 KiB of the caret, at most 20, in the order they come; it knows nothing of the language
- A highlighter colors one line at a time; constructs over several lines, such as block comments, need state the highlighter keeps itself

## Split panes and docked panels (REQ-EDIT-017)

- Tabs move only by code: dragging a tab to another panel and detaching a panel into a window come in v0.8 (REQ-APP-004)
- A split's size is not kept between runs; the app saves and restores `size` and `collapsed` if it wants them back
- A window narrower than both minimums together lets the second pane go below its minimum, since the sized pane never shrinks under its own

## Code editor (REQ-EDIT-006)

- `kit::Editor` measures wrapped lines as they come into view; an edit that adds or removes lines, and a new width, start every height over at one row
- An input method's composition shows at the primary caret only, not at the other carets it is committed to

## Nested views (REQ-CORE-010)

- A view whose root element is itself a `cx.view` mount is not linked, and draws nothing there
- A view's tree is linked only where it is placed in the window's tree; a view that no one places still renders when notified
- Without `set_root`, the root is the first view with a tree that no other view places; two unplaced views make the order of creation decide

## Context types (REQ-CORE-006)

- Outside render and update (in `main`, before `run`), entity functions take the `App` itself, the one object `Cx` points to; `App.entities` is still a public field, though nothing needs to touch it

## Windows (REQ-GFX-014 to 016)

- The traffic lights are placed again after every draw, because AppKit lays them out again after showing and resizing the window; during a live resize the window is drawn from AppKit's resize callback, which keeps them in place
- Placing them resizes AppKit's title bar container to 2 * y + the button height, and that area handles clicks as title bar (dragging, double-click to zoom) instead of passing them to the content
- The placement uses private view classes (`NSTitlebarView`, `NSTitlebarContainerView`) found through `superview`; a macOS release that changes this nesting breaks it silently
- The `NSRect` return through `objc_msgSend` assumes arm64; Intel Macs need `objc_msgSend_stret`
- SIGINT and SIGTERM become a QUIT event through qbui's handlers; an idle app wakes every 250 ms to see it, so it ends up to that late, and a process that ignores SIGINT (started in the background by a script) keeps ignoring it

## Multiple windows (REQ-CORE-013)

- A window draws again only when a view in it rendered, it asked for a frame or its elements still move, but finding the views walks its whole tree every frame; while the theme moves or the layout overlay is on, every window draws
- The layout overlay (debug builds) is on or off for every window at once
- A drag stays in the window it started in; dropping a value on another window of the App does nothing
- QUIT (Cmd+Q, SIGINT) ends the App with every window; closing a window by its button closes only that one

## Pointer input (REQ-INPUT-001)

- An element is recognised across renders by its source line and its place in the tree; when the tree above it changes shape between a press and its release, the click is lost
- An element that left the tree under the pointer gets the `on_leave` it had when the pointer entered it, without propagation, and no `on_hover(false)`
- The double-click interval is the OS's
- The `cursor` style takes the OS's system cursors only; no cursor from an image
- Method handlers run on the entity rendering the element, with at most one argument; for another entity use a handle and a message
- Pressed colors show only for the left button

## Drag and drop (REQ-INPUT-006)

- Files dragged over the window show no `.drop_over` colors before they are dropped; only values dragged inside the app do
- A drag scrolls a region near its edge by a step per frame, so the speed follows the frame rate
- The dragged value is copied byte for byte; pointers inside it are not followed
- Files only: text dragged from other apps is not taken

## Scrolling (REQ-INPUT-002)

- The wheel amounts are converted with macOS units (precise deltas as points, wheel lines as a fixed step); not yet measured against native apps on Linux and Windows
- Scroll bar thumbs fade out at rest only with `ScrollBar.mode = AUTO_HIDE`; while they wait to fade, the window draws every frame instead of waking with a timer
- Keyboard scrolling runs only for keys no handler takes; a handler scrolls by writing `Scroll.x` / `Scroll.y`, the only way to scroll from code
- Momentum is what macOS sends as wheel events after the fingers lift; qbui adds none, so wheels on other OSes will stop dead until it does
- No rubber band at the ends: the backends do not read whether the fingers are down (the scroll phase) yet
- A wheel event goes to the innermost region under the pointer that can still move that way
- `Scroll.max_x` / `max_y` are set by layout after render, so render sees the values of the last frame
- Every scroll event renders the entity that made the region again, even when its render does not read the position

## Keyboard (REQ-INPUT-003)

- The focused element is remembered by its key (source line and place, or `Style.key`): when its place in the tree changes without a `key`, the focus goes to the first focusable element of its entity, which is another element when the entity has several
- An `on_key` chord string is read on every render; a string that is not a chord stops the app
- `Key` names only the keys that type no character (arrows, function keys, editing keys); others are the character they type without Shift, so layouts decide what `'a'` is
- Modifiers do not tell left from right

## Frame statistics (REQ-DBG-003)

- The layout overlay (Cmd+Option+I, REQ-DBG-001) shows the statistics of the frame before; it needs a loaded font for them, and the key is fixed
- `frame_time` includes the backend's draw call, which can wait for the display, so it is not the CPU time of the frame

## Inspector (REQ-DBG-004 to 007)

- Entity fields are written with `%s`: a struct field shows its own fields one level down, but structs inside arrays and deeper show as `<struct ...>` unless their type has `to_format`
- Messages are logged only while the inspector is open, and handlers that get an event (`on_key_down`, `on_pointer_move`, ...) are logged without the event
- The inspector draws with the App's font; an app without a loaded font shows empty rows

## Debugging tools in release builds (REQ-DBG-008)

- The layout overlay and `dump` exist only in safe builds (`-O0`, `-O1`); a release build (`-O2` and up) has neither, and there is no switch to keep them
- `App.stats` is still counted in release builds; it costs a clock read per frame

## Messages (REQ-CORE-004)

- A message to an entity released after the send is dropped silently
- At most 100,000 messages are delivered per frame; the rest are dropped with one warning, so a message loop stops but loses messages, and so would a burst larger than the limit

## Background tasks (REQ-CORE-008)

- Without `start_task_pool`, each task starts its own thread, so starting hundreds at once starts hundreds of threads; with a pool, a long task holds a worker and the tasks behind it wait
- The pool has a fixed size for the life of the App and cannot be stopped or resized
- A task cannot be cancelled or report progress; long work is split into several tasks, or sends nothing until it ends
- The input and the result are copied by value; memory they point to has to stay valid across threads, and `mem` is per thread (the test runner tracks only the test thread's)
- The result type is the entity's one message type, so an entity that also gets clicks or ticks puts them in the same type

## Linux window layer (REQ-GFX-008)

- Linux runs on X11, so on Wayland desktops through XWayland

## Text fields (REQ-TEXT-005, REQ-TEXT-006)

- One line only; a pasted line break ends the pasted text
- Words are runs of letters, digits and characters past ASCII, so a Japanese sentence is one word; there is no dictionary-based word breaking
- Text wider than the field scrolls sideways to keep the caret in view, from the width of the last layout; a drag past the field's edge scrolls only as far as the caret moves
- The undo history keeps the last 100 edits as whole copies of the text
- The selection and the caret are overlays placed by the widths of the whole shaped text; a selection inside a ligature or a cluster covers the whole cluster

## Element tree not kept between frames (REQ-CORE-003)

- The element tree lives in the frame arena; values to keep go into entities. Not planned to change (ADR-0003)

## No closures for events (REQ-CORE-004)

- Handlers are a message value, to the rendering entity or a handle; C3 lambdas do not capture. Not planned to change (ADR-0002, ADR-0019)

## Slang needed for custom shaders (REQ-GFX-013)

- Users who write their own shaders need Slang. Not planned to change (ADR-0009)
- A custom shader gets two `float4` parameters and the App time; no textures, no other uniforms, except an effect (`cx.@shader`), which reads its children with `content(uv)`
- Effects do not nest: one inside another draws its children plainly. Past four effects in a frame, the others draw their children plainly too
- An effect reads only its own children, drawn on transparency, not what lies behind it, so it cannot blur a backdrop; and pixels it moves keep their old place for clicks
- The content texture is as large as the element at the display scale, made again only when that size changes, and is not cut to a clip or a scroll region around the effect
- The time is taken when the element renders, so a shader that should move needs `animated: true`, which renders its entity every frame
- Outside this repository, shaders are converted with the `slangc` commands of `mise run shaders`, with `-I` pointing at `tools/shaders/` of the qbui checkout

## No Tailwind class strings (REQ-STYLE-001)

- Styles are struct literals only; whether a string notation is added is TBD (ADR-0004)

## Example checks (REQ-OPS-006)

- `mise run test:examples` runs the command in each README with `QBUI_QUIT_AFTER_FIRST_FRAME=1`: it checks that the example builds, opens its window, draws a frame and exits with 0, not what the frame shows or how it reacts to input

## Benchmarks (REQ-OPS-007)

- `mise run bench` measures on the machine it runs on, macOS only (`stat -f`, `/usr/bin/time -l`); CI runs it, but a missed target only warns there
- Start-up and memory are measured on `examples/style` in its debug build, which is slower than a release build; the frame time is headless, so its GPU part includes reading the pixels back and no waiting for the display

## Performance targets (REQ-OPS-008)

- The start-up target counts the fastest of four launches: the first launch of a newly built binary takes about a second while macOS checks it (850 ms measured against 150 ms for the next ones), and this is where the second seen in earlier measurements went
- The frame target covers CPU time only (render, layout, quads); GPU time is printed but not checked

## Images (REQ-GFX-005)

- PNG only, through stb_image; images are packed into one 2048 x 2048 RGBA atlas that never grows or frees, so loading past it fails with `IMAGE_ATLAS_FULL`
- The app picks the file for the display: `load_image` takes the scale it is given, and does not choose between `@1x` and `@2x` files by the window's scale

## Paths, icons and canvases (REQ-GFX-006, REQ-GFX-011, REQ-GFX-012)

- Icons read `<path>`, `<circle>`, `<ellipse>`, `<rect>`, `<line>`, `<polyline>` and `<polygon>` with `fill`, `fill-rule`, `stroke` and `stroke-width` from the shape, its `<g>` or the `<svg>`; not `transform`, `<use>`, `<defs>`, CSS or colors (an icon has the one color of its style). Unknown path data ends the path where it stops
- Strokes always have round joins and ends; `stroke-linecap`, `stroke-linejoin` and dashes are not read, and a canvas has no other join
- Icons are kept in the glyph atlas per pixel size and never evicted, like glyphs; loading another font empties it
- A translucent canvas stroke is darker where its lines meet, since each line is drawn on its own
- Fills are cut into bands at every point and crossing, testing every pair of edges: fine for hundreds of edges, slow for thousands
- A fill's soft edge is drawn outside it, so at inner corners it can cover a pixel of the fill twice; fill triangles have hard edges where they do not meet the outline
- The soft edge is chosen per edge, at its middle: an edge that crosses another (a star, a bow tie) gets it on one side or not at all, so self-crossing fills can show hard or doubled edges; splitting edges at their crossings would fix it

## Use from other projects (REQ-OPS-005)

- Checked with a scaffold that adds `github:narusenia/qbui#<commit>` with c3ro 0.5.0 and builds `examples/hello`; releases are tagged from v0.1.0
- stb_image in the text library (where color emoji images are decoded too) is compiled for macOS 12 through `MACOSX_DEPLOYMENT_TARGET` in `mise.toml`, since `project.json` has no per-OS `cflags`; builds outside mise (plain c3c with the release zip) get a linker warning about a newer macOS version unless they set it
- The `.c3l` files from `c3ro package` do not include HarfBuzz; the release zip, made with `--bundle`, does (REQ-OPS-009). Releases up to v0.4 also bundled SDL3
- Release zips are built for macOS on Apple silicon, Linux x86-64 and Windows x86-64; Intel Macs and Linux and Windows on ARM have none and add qbui with c3ro

## macOS native backend (REQ-GFX-007)

- The wait cursor is the arrow (AppKit has no public one); the diagonal resize and progress cursors use AppKit's private selectors, as SDL does, and fall back to the arrow
- A double click on a `.drag` area always zooms the window; the system setting for double clicks on title bars is not read
- Input methods see an empty document with the caret at its start: no reconversion of committed text and no character lookup by point
- Each frame allocates a new Metal buffer for its quads, and a changed atlas is uploaded to a new texture, so nothing the GPU still reads is overwritten
- Frameless windows (`titlebar = NONE`) are borderless AppKit windows; resizing them from their edges is left to AppKit

## Windows native backend (REQ-GFX-009)

- Input methods go through IMM, not the Text Services Framework: qbui draws the composition from WM_IME_COMPOSITION, with the first target run as its selection, and places the candidates below the caret; the input method is off while no element takes text. Checked by unit tests in CI and by hand with the Japanese input method on a Windows machine (2026-12-07)
- `transparent` windows are opaque
- File drops come through `WM_DROPFILES` (Explorer and apps that offer `CF_HDROP`), not OLE drag and drop: text and other data are not taken, and an app running as administrator gets no drops from a normal Explorer
- Glyphs are rasterized by DirectWrite in grayscale (natural symmetric, default grid fitting), not ClearType, because the atlas holds one coverage value a pixel
- The examples are not yet run on Windows in CI; only the unit and image tests are
- Frameless windows have no frame from Windows: a band of `RESIZE_BORDER` (6 logical pixels) inside their edges resizes them, over the app's elements there

## Linux native backend (REQ-GFX-008)

- One pixel density for the whole screen, from `Xft.dpi` in the root window's resources (ADR-0027). When it changes while the app runs, windows keep their size in pixels, so their size in logical pixels changes; the minimum size given to the window manager stays in the old pixels
- Light or dark comes only from the desktop portal's `color-scheme` (org.freedesktop.appearance) over the session bus, through libdbus-1 loaded at run time: without a session bus, libdbus or a portal, `Platform.dark` is false and no APPEARANCE event comes. The portal's "no preference" counts as light; GTK and other toolkit theme names are not read
- File drops (XDND) take only `file://` URIs from `text/uri-list`; other URIs are skipped, and a drop with no file is refused after the window has shown that it accepts it
- Only UTF-8 and Latin-1 text is read from the clipboard
- Glyph hinting follows fontconfig's `hinting`, `hintstyle` and `autohint` for the font file only: rules that match a family or a pixel size (such as unhinting small DejaVu) are not applied, `antialias` and subpixel (LCD) rendering are ignored, glyphs are always grayscale, and embedded bitmaps are not used; without libfreetype glyphs are drawn by the HarfBuzz implementation without hinting
- The composition is drawn by qbui only when the input method offers on-the-spot (preedit callbacks); otherwise the input method draws it in its own window. Its candidates are placed through the spot location, which some input methods ignore with on-the-spot
- When the input method server stops, text input stays off until the app is started again
- Frameless windows (`titlebar = NONE`) ask the window manager for no decorations through `_MOTIF_WM_HINTS`; a band of `RESIZE_BORDER` (6 logical pixels) inside their edges resizes them through `_NET_WM_MOVERESIZE`, over the app's elements there

## CoreText (REQ-TEXT-007)

- CoreText sets a font at the size the text has, with its optical size and tracking; the HarfBuzz implementation uses the font's default instance, so the system interface font (SF) is about 5% wider with CoreText at 16 px
- When CoreText would take a character from another font, qbui shapes it with its own fallback chain instead, so fallback fonts are the same with both implementations
- Each font chain keeps up to 4096 shaped lines, then starts the cache over; a new weight or fallback font empties it

## Vendored stb_image (REQ-GFX-005)

- PNG decoding uses stb_image; when it is replaced by qbui's own decoder is TBD (ADR-0011)

## File watching (REQ-APP-003)

- Each burst of changes lists the whole watched path again, so a recursive watch of a large tree (a `build/` or `node_modules/` inside) costs a full listing per burst; there is no filter yet
- Windows reports a rename as a removal and a creation, having no inode in the listing; times there are in 100 ns steps
- On Linux, a watched folder removed and made again is not watched again until something else wakes the watch
- Without a notifier (other systems, or when the system refuses one) a watch lists again every 500 ms

## Child processes (REQ-APP-003)

- On Windows, ending a program does not end the programs it started; macOS and Linux end its process group
- Writing to a program's standard input waits on the UI thread while the program does not read and its pipe is full
- A program that closes its output and goes on running is looked for every 10 ms until it exits
- On macOS and Linux the app ignores SIGPIPE once it has run a program

## Language server client (REQ-APP-006)

- Code actions that only run a command on the server, or that need `codeAction/resolve` for their edit, are left out; there is no `workspace/executeCommand`
- A rename's file operations (creating, renaming or deleting files) are left out; only its text edits arrive
- The server's own requests, such as `workspace/applyEdit` and `workspace/configuration`, are answered with null

## Node editor (REQ-KIT-016)

- Zoom scales the nodes by drawing them larger, with font sizes rounded to whole pixels, so text steps rather than scaling smoothly
- A dragged wire does not scroll the view at its edge, and ports have no types: any output links to any input

## Level meters and waveforms (REQ-KIT-015)

- The app converts its audio to dBFS and feeds the meter; the peak falls to the level at once after the hold, without a falling motion
- A waveform reduces its samples on every frame it is drawn, with no cache of reductions per zoom

## Color picker and gradient editor (REQ-KIT-010)

- The picker is inline; an app that wants it in a popup places its view in one
- A gradient holds at most eight stops (the renderer's `GRADIENT_STOPS`), so the editor adds no more
- The hue and alpha strips are drawn a pixel column at a time on a canvas, because a gradient cannot hold the hues' seven stops

## Range sliders and knobs (REQ-KIT-009)

- A range slider's track does not drag the whole range; only the thumbs move
- A knob turned around has a gap at the bottom: a pointer there turns it to the nearer end

## Relative pointer motion (REQ-INPUT-008)

- On Linux and Windows the hidden pointer is set back to where it was held after each move, so one move larger than the distance from there to the screen's edge is cut at the edge; macOS reports the motion itself
- A scrubber captures the pointer once a drag passes its threshold, so the pointer shows again a few pixels from the press

## Scrubbers (REQ-KIT-003)

- `min`, `max`, `step` and `decimals` are the same for every axis of a vector scrubber; an app that needs other bounds per axis uses one scrubber for each
- Typing takes a plain number, with or without the unit; a `format` such as a time code is shown but not read back

## Chat transcripts and prompts (REQ-KIT-004, REQ-KIT-005)

- Messages not yet shown count as the estimate given to `kit::transcript`; when they are measured as they scroll into view, the content above can move by the difference while scrolling up
- A transcript keeps a height for each message and rebuilds them when the count changes, which costs time in proportion to the messages, once per new message
- The prompt does not show a focus ring around its box, only the caret in its field

## Markdown (REQ-KIT-007)

- A selection cannot span blocks: each block is its own text element
- Strong and emphasis look different only with the bold and italic fonts of `kit::MarkdownLook`
- Setext headings, HTML, reference links, images and lists continued across blank lines are not read (ADR-0044)
- An unclosed `**` or `` ` `` shows as typed until it closes; only code fences show closed while they stream

## Diffs (REQ-KIT-008)

- A diff view draws every line it shows, without virtualization; a diff of thousands of lines is slow to render
- Lines do not wrap and have no horizontal scroll: a long line is cut at the edge
- The change inside a replaced line is one span between the common start and end of the pair, not a diff by words
- A hunk cannot be decided again once accepted or rejected, and its lines cannot be edited in place

## Pan and zoom (REQ-KIT-012)

- The wheel always zooms: a trackpad's two-finger scroll zooms y and x instead of panning, and pinching is not read
- Scroll events carry no modifiers, so a modifier cannot choose the axis the wheel zooms; `zoom_x` and `zoom_y` choose it
- Ruler ticks are 1, 2 or 5 times a power of ten; a timeline that counts frames or seconds labels its own
- Content handlers must pass on the presses and moves they do not use with `cx.propagate()` for a middle drag to pan

## Timeline (REQ-KIT-014)

- Clips move in time only, not from one track to another, and the timeline does not add, split or delete clips; the app changes `edit.tracks`
- The tracks do not scroll: a timeline shows as many as its height holds
- The playhead is not dragged by its line, only on the ruler; the line takes the presses on the two pixels it covers
- No undo of its own, as in the curve editor
- Time codes count whole frames per second; drop-frame rates such as 29.97 are rounded

## Curve editor (REQ-KIT-013)

- No undo of its own: the app keeps the history from `on_commit`
- The box selects when it is let go; keys inside it are not highlighted while it is dragged
- A key added by a double click gets flat handles, so the curve's shape around it changes; it does not split the Bézier segment
- Handles stay aligned by direction in time and value, not on screen, so their lengths change with the zoom of each axis
- Keys are found by a search over every key of every curve, fine for hundreds of keys, not for many thousands

## Coroutines (REQ-SYNX-001, REQ-SYNX-002, REQ-CORE-018)

- Coroutines share their thread's temp allocator: temp memory a coroutine takes is good until its next wait, and a `@pool` (or an `e3ct::@pool`) must not hold a wait, since pools of other coroutines and of the frame begin and end meanwhile. A temp allocator for each coroutine, swapped as it is resumed, would lift this
- A coroutine must not release its own entity, nor an entity that owns it: the entity is freed while the coroutine still runs (stopped by an assert in builds with safety checks)
- A promise must be completed or dropped before its scheduler is freed; the App waits for the threads `qbui::work` started, and a host of its own must do the same for its threads
- A cancelled coroutine that waits again is stepped at most 10 000 times by `Task.finish`, and left suspended by `Scheduler.free`
- The e3ct ledger keeps every owner in builds with safety checks, to name a misuse long after
