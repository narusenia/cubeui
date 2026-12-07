# ADR-0031: Dogfooding with qbed

- Status: Accepted; the language server client moved into the kit by ADR-0038
- Date: 2026-12-07

## Context

v0.7 reached its goal of building blocks for a code editor, but they are checked only by `examples/editor` and the kit's gallery, which are written alongside the library and bend to it. The next gaps are the ones an application finds when it is used every day. The remaining later requirements (REQ-FUT) give no order of their own.

## Decision

- qbed, a code editor in the spirit of Zed with a look of its own, is written with qbui in its own repository (`narusenia/qbed`) and used to edit qbui and itself
- qbed stays a local repository until it has a file tree and tabs, a command palette and file search, syntax colors and a C3 language server; it is published after that
- qbed takes qbui by a c3ro path dependency on a checkout beside it, so a qbui change is tried in qbed before it is merged; it moves to a git dependency once published
- qbed builds on the kit's `Editor` and `TextLook`; what it cannot do with them is changed in qbui, not worked around in qbed
- Stage v0.8 holds what qbed finds (`REQ-APP`), together with the later requirements it needs: the bundled icon set (Lucide, REQ-FUT-007) and docking by drag (REQ-FUT-010)
- The general async library (REQ-FUT-009) is split: child processes, pipes and file watching, which a language server and a file tree need, come in v0.8 as a workspace member independent of qbui, driven by worker threads and messages (ADR-0013); coroutines stay for later
- tree-sitter, its grammars and the language server client live in qbed, not in qbui
- Parts qbed writes that other applications could use (such as a file tree, a tab strip, a command palette, fuzzy matching, an unsaved-changes prompt) are written in qbed without qbed's own types, listed as kit candidates, and moved into the kit once they work there
- v0.8 may break the API where qbed shows the current one is wrong, such as the editor's highlighter
- Rejected: building the editor in `examples/` (it would share the library's blind spots); taking qbui by git tag while qbed is local (every qbui change would need a release first)

## Consequences

- The v0.8 requirements are written as qbed finds them, not all at the start
- Small fixes that break nothing ship as v0.7.x patches before v0.8
- qbed's own decisions are recorded in its repository
