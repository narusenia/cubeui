// `$stringify` gives the caller's source text only for `#expr` parameters and vaargs; a normal parameter gives its name.
module stringify_vaarg;
import std::io;

struct Counter {
	int n;
}

fn void Counter.inc(&self) => self.n++;

macro String plain(method) => $stringify(method); // "method"

macro String inner(...) => $stringify($vaarg[0]);

macro String outer(...) => inner(...$vaarg); // forwarding with ...$vaarg keeps the caller's text

fn void main() {
	io::printn(plain(&Counter.inc));
	io::printn(outer(&Counter.inc, 3));
}
// expect: method
// expect: &Counter.inc
