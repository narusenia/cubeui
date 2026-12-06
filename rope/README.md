# rope

The text buffer of the qbui editor: a rope of 512-byte chunks in a treap, with byte and line lookups in logarithmic time, and `Buffer`, which undoes and redoes groups of edits. It does not import qbui.

```sh
c3ro test -p rope
```
