# agent_chat

A chat with a scripted agent, to show the kit's components for agents: the transcript that follows the newest message and offers a button back to it after scrolling up, the prompt that grows with its lines and sends with Enter (Shift+Enter for a new line, files dropped on it become chips), a shimmering "Thinking…", collapsible reasoning, a card for the tool call, the reply streaming in as Markdown with pulsing dots, an edit to README.md proposed as a diff whose card waits until each change is accepted or rejected, a stop button, and a ring that shows how much of the context the conversation fills. The agent's words are fixed and nothing leaves the app.

```sh
c3ro run -p agent_chat   # from the repository root
```
