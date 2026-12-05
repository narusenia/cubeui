// Function pointers convert only between identical signatures. Assigning a method to a typed alias is a cheap
// compile-time check that it has the expected shape (here: one parameter too many).
// error: is not permitted, but you may do an explicit cast
struct Demo { bool right; }
fn void Demo.move(&self, bool right) => self.right = right;
alias Action = fn void(Demo*);
fn void main() { Action a = &Demo.move; }
