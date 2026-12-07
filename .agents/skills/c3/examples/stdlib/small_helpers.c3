// std helpers that are often hand-rolled: char predicates, UTF-8 continuation bytes, Duration conversions,
// insertionsort / binarysearch.
// expect: true true 1500 1.50 [1, 2, 3] 1
import std::io, std::time, std::sort;

fn void main()
{
	char c = 'Q';
	String s = "é";
	Duration d = 1500 * time::MS;
	int[3] v = { 3, 1, 2 };
	insertionsort(v[..]);
	io::printfn("%s %s %d %.2f %s %d", c.is_upper(), conv::is_cont(s[1]), d.to_ms(), d.to_sec(), v,
		binarysearch(v[..], 2));
}
