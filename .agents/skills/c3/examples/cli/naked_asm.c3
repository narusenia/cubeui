// A whole function in assembly, such as a stack switch: `@naked` drops the prologue, and the body is one text `asm`.
// On x64 write Intel syntax between `.intel_syntax noprefix` and `.att_syntax prefix`; gate each with `@feat`.
module naked_asm;
import std::io;

fn int forty_two() @naked @noinline @feat(AARCH64) {
	asm(`
	mov w0, #42
	ret
	`);
}

fn int forty_two() @naked @noinline @feat(X86_64) {
	asm(`
	.intel_syntax noprefix
	mov eax, 42
	ret
	.att_syntax prefix
	`);
}

fn void main() {
	io::printfn("%d", forty_two());
}
// expect: 42
