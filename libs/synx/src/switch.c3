// Switching stacks: the callee-saved registers of the running code go on its stack, its stack pointer is stored, and
// another stack's registers are restored, so that code goes on from where it switched away.
// One function for each calling convention: AAPCS64 (macOS, Linux), System V x64 (Linux) and Windows x64.
module synx;

<*
 Save the running code's registers on its stack and its stack pointer in `*from`, then go on from the stack pointer
 `to`, where `switch_stack` returns `value`. A stack made by `first_frame` starts its function with `value` as its
 argument instead.
*>
fn void* switch_stack(void** from, void* to, void* value) @naked @noinline @private @feat(AARCH64) {
	asm(`
	sub sp, sp, #160
	stp x19, x20, [sp, #0]
	stp x21, x22, [sp, #16]
	stp x23, x24, [sp, #32]
	stp x25, x26, [sp, #48]
	stp x27, x28, [sp, #64]
	stp x29, x30, [sp, #80]
	stp d8, d9, [sp, #96]
	stp d10, d11, [sp, #112]
	stp d12, d13, [sp, #128]
	stp d14, d15, [sp, #144]
	mov x9, sp
	str x9, [x0]
	mov sp, x1
	ldp x19, x20, [sp, #0]
	ldp x21, x22, [sp, #16]
	ldp x23, x24, [sp, #32]
	ldp x25, x26, [sp, #48]
	ldp x27, x28, [sp, #64]
	ldp x29, x30, [sp, #80]
	ldp d8, d9, [sp, #96]
	ldp d10, d11, [sp, #112]
	ldp d12, d13, [sp, #128]
	ldp d14, d15, [sp, #144]
	add sp, sp, #160
	mov x0, x2
	ret
	`);
}

<* As above: the System V registers, with the SSE and x87 control words. *>
fn void* switch_stack(void** from, void* to, void* value) @naked @noinline @private @feat(X86_64 & !WIN32) {
	asm(`
	.intel_syntax noprefix
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	sub rsp, 8
	stmxcsr [rsp]
	fnstcw [rsp + 4]
	mov [rdi], rsp
	mov rsp, rsi
	ldmxcsr [rsp]
	fldcw [rsp + 4]
	add rsp, 8
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	mov rax, rdx
	mov rdi, rdx
	ret
	.att_syntax prefix
	`);
}

<*
 As above: the Windows registers, with xmm6 to xmm15, the SSE and x87 control words, and the stack's bounds in the
 thread information block, which the system's stack checks read.
*>
fn void* switch_stack(void** from, void* to, void* value) @naked @noinline @private @feat(X86_64 & WIN32) {
	asm(`
	.intel_syntax noprefix
	push rbp
	push rbx
	push rdi
	push rsi
	push r12
	push r13
	push r14
	push r15
	push qword ptr gs:[0x08]
	push qword ptr gs:[0x10]
	push qword ptr gs:[0x1478]
	sub rsp, 168
	movups [rsp], xmm6
	movups [rsp + 16], xmm7
	movups [rsp + 32], xmm8
	movups [rsp + 48], xmm9
	movups [rsp + 64], xmm10
	movups [rsp + 80], xmm11
	movups [rsp + 96], xmm12
	movups [rsp + 112], xmm13
	movups [rsp + 128], xmm14
	movups [rsp + 144], xmm15
	stmxcsr [rsp + 160]
	fnstcw [rsp + 164]
	mov [rcx], rsp
	mov rsp, rdx
	movups xmm6, [rsp]
	movups xmm7, [rsp + 16]
	movups xmm8, [rsp + 32]
	movups xmm9, [rsp + 48]
	movups xmm10, [rsp + 64]
	movups xmm11, [rsp + 80]
	movups xmm12, [rsp + 96]
	movups xmm13, [rsp + 112]
	movups xmm14, [rsp + 128]
	movups xmm15, [rsp + 144]
	ldmxcsr [rsp + 160]
	fldcw [rsp + 164]
	add rsp, 168
	pop qword ptr gs:[0x1478]
	pop qword ptr gs:[0x10]
	pop qword ptr gs:[0x08]
	pop r15
	pop r14
	pop r13
	pop r12
	pop rsi
	pop rdi
	pop rbx
	pop rbp
	mov rax, r8
	mov rcx, r8
	ret
	.att_syntax prefix
	`);
}

alias StartFn = fn void(void* value);

const ulong CONTROL_WORDS @private = 0x1F80 | 0x037FUL << 32; // MXCSR and the x87 control word at their defaults

<*
 Lay out on `stack`, below `frames_top`, what `switch_stack` restores, so that switching to the returned stack pointer
 calls
 `start` with the value switched with. `start` must never return: it switches away for the last time instead.
 @require mem::ptr_is_aligned(frames_top, 16) : "the frames must start 16-byte aligned"
*>
fn void* first_frame(Stack* stack, StartFn start, char* frames_top) @private {
	ulong* top = (ulong*)frames_top;
	$switch:
		$case env::AARCH64:
			// x19 to x30 and d8 to d15, all zero but x30, where `ret` goes, and x29, the frame pointer, which points at
			// a frame record of zeros above them, so a backtrace walking the frames stops there
			ulong* sp = top - 22;
			mem::clear(sp, 22 * 8);
			sp[10] = (ulong)(uptr)&sp[20];
			sp[11] = (ulong)(uptr)start;
			return sp;
		$case env::X86_64 && !env::WIN32:
			// the control words, six registers, `start` where `ret` goes, and a return address of 0 for `start`,
			// so its stack is 8 off a 16-byte boundary as after a call
			ulong* sp = top - 9;
			mem::clear(sp, 9 * 8);
			sp[0] = CONTROL_WORDS;
			sp[7] = (ulong)(uptr)start;
			return sp;
		$case env::X86_64 && env::WIN32:
			// xmm6 to xmm15, the control words, the stack's bounds, eight registers, `start` where `ret` goes, then
			// a return address of 0 and the 32 bytes a Windows caller leaves its callee, 8 off a 16-byte boundary
			ulong* sp = top - 40;
			mem::clear(sp, 40 * 8);
			sp[20] = CONTROL_WORDS;
			sp[21] = (ulong)(uptr)stack.base; // the deallocation stack: where the reservation starts
			sp[22] = (ulong)(uptr)(stack.base + stack.guard); // the stack limit: its lowest usable byte
			sp[23] = (ulong)(uptr)stack.top(); // the stack base: just past its highest byte
			sp[32] = (ulong)(uptr)start;
			return sp;
		$default:
			unsupported("synx switches stacks on arm64 and x64 only");
	$endswitch
}
