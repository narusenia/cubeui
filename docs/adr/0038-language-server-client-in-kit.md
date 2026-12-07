# ADR-0038: Language server client in the kit

- Status: Accepted
- Date: 2026-12-08

## Context

ADR-0031 kept tree-sitter, its grammars and the language server client in qbed. qbed then wrote the client without qbed's own types and listed it as a kit candidate: JSON-RPC framing with `Content-Length` headers, and a client that starts a server over standard input and output, sends the document notifications and the completion, definition and hover requests, and decodes diagnostics and answers into events. Any editor built on qbui needs the same, and the kit's `Editor` already asks the app for completions (`app_completes`) that a language server answers.

tree-sitter is different: it is a C library with a grammar per language, built by a recipe, which an application chooses; a UI library should not ship it.

## Decision

- The language server client moves into the kit as `qbui::kit::lsp`, with its framing as `qbui::kit::jsonrpc`; its API stays as qbed wrote it, so qbed changes its imports only
- It uses `std::os::process` and `std::thread` directly. The child-process member of REQ-APP-003 does not exist yet; when it does, the client may move onto it without changing its API
- It takes no qbui types and draws nothing; it logs through `qbui::logging`. Reading is a blocking call meant for a worker (`Handle.spawn`); decoding stays on the owner's thread, as background tasks do (ADR-0013)
- tree-sitter and its grammars stay in qbed (ADR-0031)
- Rejected: a workspace member of its own beside `libs/rope/` (one more library for apps to add, for two files with no dependencies but std); keeping it in qbed (every other editor on qbui would copy it)

## Consequences

- `std::encoding::json` is used by the kit for both the dock's layout and the client
- The client covers what qbed uses: full-text sync, completion, definition, hover and diagnostics. Other requests go through the public builders and `decode_lsp_message`, or are added to the kit as apps need them
