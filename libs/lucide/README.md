# qbui_lucide

Icons from [Lucide](https://lucide.dev) as `enum Lucide : (String svg)` in the module `qbui::lucide`, each value an SVG string named as its Lucide icon. It has no dependencies and imports nothing, so any project can take the SVGs; `import qbui;` reaches `Lucide.X` too, and `cx.icon(Lucide.FOLDER, { .w = 16 })` draws one. The icons are under the ISC and MIT licences at the top of `src/lucide.c3`, which travel with them.
