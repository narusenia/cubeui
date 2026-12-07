// Wrong habit (C enums): passing a character where a constset of character codes is taken, as `key_of('s')`.
// Correct: cast it, `key_of((Key)'s')`; `: inline uint` converts out of the constset, not into it.
// error: Implicitly casting 'char' to 'Key' is not permitted, but you may do an explicit cast by placing '(Key)' before the expression.
constset Key : inline uint {
	ENTER = 13,
}

fn uint key_of(Key k) => k;

fn void main() {
	key_of('s');
}
