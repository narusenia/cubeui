// Wrong habit: a C do loop with a single statement and no braces. C3 requires the braces.
// error: A do loop must use { } around its body.
module do_braces;
fn void main() {
	int i;
	do i++; while (i < 3);
}
