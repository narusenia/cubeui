// The Unicode bidirectional algorithm (UAX #9) for one line without explicit embeddings: levels from the classes of
// the characters, then runs in the order they are seen.
module text;
import std::collections::list;

<* A run of bytes [start, end) at one embedding level; odd levels read right to left. *>
struct BidiRun {
	sz start, end;
	char level;
}

macro bool BidiRun.rtl(&self) => (self.level & 1) != 0;

enum BidiClass @private {
	L, // left to right letters
	R, // Hebrew and other right-to-left letters
	AL, // Arabic letters
	EN, // European digits
	AN, // Arabic digits
	ES, // plus and minus
	ET, // currency, percent and the like
	CS, // separators inside numbers: comma, period, colon, slash
	NSM, // combining marks
	WS, // spaces
	ON, // everything else
}

<*
 Whether `s` has a right-to-left character, so `bidi_runs` would give more than one left-to-right run.
*>
fn bool has_rtl(String s) {
	for (sz p = 0; p < s.len;) {
		sz n = s.len - p;
		Char32 c = conv::utf8_to_char32(&s[p], &n) ?? 0xFFFD;
		if (n < 1) n = 1;
		BidiClass k = class_of(c);
		if (k == R || k == AL || k == AN) return true;
		p += n;
	}
	return false;
}

<*
 The runs of `s`, a line, in the order they appear from left to right. The paragraph level comes from the first
 strong character, left to right when there is none. The array is allocated from `allocator`.
*>
fn BidiRun[] bidi_runs(String s, Allocator allocator) {
	List{BidiRun} runs;
	runs.init(allocator);
	if (!s.len) return runs.array_view();

	@pool() {
		char[] levels = resolve_levels(s, tmem);
		List{BidiRun} logical;
		logical.tinit();
		for (sz p = 0; p < s.len;) {
			sz q = p + 1;
			while (q < s.len && levels[q] == levels[p]) q++;
			logical.push({ p, q, levels[p] });
			p = q;
		}
		reorder(logical.array_view());
		foreach (run : logical) runs.push(run);
	};
	return runs.array_view();
}

// The level of every byte of `s`, from the temp allocator.
fn char[] resolve_levels(String s, Allocator allocator) @private {
	sz count = 0;
	BidiClass[] classes = mem::temp_array(BidiClass, s.len);
	sz[] starts = mem::temp_array(sz, s.len + 1);
	for (sz p = 0; p < s.len;) {
		sz n = s.len - p;
		Char32 c = conv::utf8_to_char32(&s[p], &n) ?? 0xFFFD;
		if (n < 1) n = 1;
		classes[count] = class_of(c);
		starts[count] = p;
		count++;
		p += n;
	}
	starts[count] = s.len;
	BidiClass[] k = classes[:count];
	char para = paragraph_level(k);
	resolve_weak(k, para);
	resolve_neutral(k, para);

	char[] levels = alloc::new_array(allocator, char, s.len);
	for (sz i = 0; i < count; i++) {
		char level = para;
		if (para & 1) {
			if (k[i] == L || k[i] == EN || k[i] == AN) level++;
		} else if (k[i] == R) {
			level++;
		} else if (k[i] == AN || k[i] == EN) {
			level += 2;
		}
		for (sz b = starts[i]; b < starts[i + 1]; b++) levels[b] = level;
	}
	// L1: spaces at the end of the line go back to the paragraph level
	for (sz i = count; i > 0 && space_at(s, starts[i - 1]); i--) {
		for (sz b = starts[i - 1]; b < starts[i]; b++) levels[b] = para;
	}
	return levels;
}

fn bool space_at(String s, sz at) @private => s[at] == ' ' || s[at] == '\t';

// P2, P3: the level of the first strong character.
fn char paragraph_level(BidiClass[] k) @private {
	foreach (c : k) {
		if (c == L) return 0;
		if (c == R || c == AL) return 1;
	}
	return 0;
}

// W1 to W7 without isolates: marks take the class before them, numbers take the letters around them.
fn void resolve_weak(BidiClass[] k, char para) @private {
	BidiClass sos = para & 1 ? R : L;
	BidiClass prev = sos;
	foreach (&c : k) {
		if (*c == NSM) *c = prev; // W1
		prev = *c;
	}
	BidiClass strong = sos;
	foreach (&c : k) {
		if (*c == EN && strong == AL) *c = AN; // W2
		if (*c == L || *c == R || *c == AL) strong = *c;
	}
	foreach (&c : k) if (*c == AL) *c = R; // W3
	for (sz i = 1; i + 1 < k.len; i++) {
		// W4: one separator between two numbers of a kind
		if (k[i] == ES && k[i - 1] == EN && k[i + 1] == EN) k[i] = EN;
		if (k[i] == CS && k[i - 1] == k[i + 1] && (k[i - 1] == EN || k[i - 1] == AN)) k[i] = k[i - 1];
	}
	for (sz i = 0; i < k.len; i++) {
		// W5: terminators next to European numbers
		if (k[i] != ET) continue;
		sz j = i;
		while (j < k.len && k[j] == ET) j++;
		bool by_number = (i > 0 && k[i - 1] == EN) || (j < k.len && k[j] == EN);
		for (sz m = i; m < j; m++) k[m] = by_number ? EN : ON; // W6
		i = j - 1;
	}
	foreach (&c : k) if (*c == ES || *c == CS) *c = ON; // W6
	strong = sos;
	foreach (&c : k) {
		if (*c == EN && strong == L) *c = L; // W7
		if (*c == L || *c == R) strong = *c;
	}
}

// N1, N2: neutrals between two of one direction take it, others the paragraph's; numbers count as right to left.
fn void resolve_neutral(BidiClass[] k, char para) @private {
	BidiClass embedding = para & 1 ? R : L;
	for (sz i = 0; i < k.len; i++) {
		if (!is_neutral(k[i])) continue;
		sz j = i;
		while (j < k.len && is_neutral(k[j])) j++;
		BidiClass before = i > 0 ? direction(k[i - 1]) : embedding;
		BidiClass after = j < k.len ? direction(k[j]) : embedding;
		BidiClass to = before == after ? before : embedding;
		for (sz m = i; m < j; m++) k[m] = to;
		i = j - 1;
	}
}

fn bool is_neutral(BidiClass c) @private => c == WS || c == ON;

fn BidiClass direction(BidiClass c) @private => c == L ? L : R;

// L2: from the highest level down to the lowest odd one, reverse every sequence of runs at that level or higher.
fn void reorder(BidiRun[] runs) @private {
	char highest = 0;
	char lowest_odd = 255;
	foreach (r : runs) {
		highest = max(highest, r.level);
		if (r.level & 1) lowest_odd = min(lowest_odd, r.level);
	}
	for (int level = highest; level >= lowest_odd && level > 0; level--) {
		for (sz i = 0; i < runs.len; i++) {
			if (runs[i].level < level) continue;
			sz j = i;
			while (j < runs.len && runs[j].level >= level) j++;
			for (sz a = 0; i + a < j - 1 - a; a++) @swap(runs[i + a], runs[j - 1 - a]);
			i = j;
		}
	}
}

// shortcut: classes by block, not from UnicodeData.txt; upgrade to generated tables when a script is misread.
fn BidiClass class_of(Char32 c) @private {
	switch {
		case c >= '0' && c <= '9': return EN;
		case c == '+' || c == '-': return ES;
		case c == '#' || c == '$' || c == '%' || (c >= 0xA2 && c <= 0xA5) || c == 0xB0 || c == 0xB1 || c == 0x20AC: return ET;
		case c == ',' || c == '.' || c == '/' || c == ':' || c == 0xA0: return CS;
		case c == ' ' || c == '\t' || c == 0x3000 || (c >= 0x2000 && c <= 0x200A): return WS;
		case c < 0x41 || (c > 0x5A && c < 0x61) || (c > 0x7A && c < 0xAA) || (c >= 0x2010 && c <= 0x2BFF): return ON;
		case c >= 0x0300 && c <= 0x036F: return NSM;
		case c >= 0x0591 && c <= 0x05BD: return NSM;
		case c >= 0x0590 && c <= 0x05FF: return R;  // Hebrew
		case c >= 0x0660 && c <= 0x0669: return AN;
		case c >= 0x06F0 && c <= 0x06F9: return EN;
		case c >= 0x064B && c <= 0x065F: return NSM;
		case c >= 0x07C0 && c <= 0x085F: return R;  // NKo, Samaritan, Mandaic
		case c >= 0x0600 && c <= 0x08FF: return AL;  // Arabic, Syriac, Thaana, Arabic supplements
		case c >= 0xFB1D && c <= 0xFB4F: return R;  // Hebrew presentation forms
		case c >= 0xFB50 && c <= 0xFDFF: return AL;
		case c == 0xFEFF: return NSM;  // BN, which the rules leave out; as a mark it takes the class before it
		case c >= 0xFE70 && c <= 0xFEFC: return AL;
		case c >= 0x10800 && c <= 0x10FFF: return R;  // historic right-to-left scripts
		case c >= 0x1E800 && c <= 0x1EFFF: return R;
	}
	return L;
}
