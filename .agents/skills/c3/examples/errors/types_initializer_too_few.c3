// A positional initializer that leaves out trailing fields (C zero-fills them). Name the fields instead.
// error: Too few elements in initializer
struct Transition { int duration; int ease; bool layout; }
const Transition T = { 100, 2 };
