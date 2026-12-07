// Fuzzy matching for palettes and file search; see `kit::headless::fuzzy_match`.
module qbui::kit;
import qbui::kit::headless, std::collections::list;

<* Result of matching a fuzzy query against a candidate string. *>
alias FuzzyMatch = headless::FuzzyMatch;

<* One candidate that matched a query, ordered by `fuzzy_rank`. *>
alias FuzzyRank = headless::FuzzyRank;

<*
 Match `query` as a case-insensitive ordered subsequence of `candidate`; see `kit::headless::fuzzy_match`. When
 `positions` is non-null, it is cleared and filled with the ascending byte offsets of the matched characters.
*>
fn FuzzyMatch fuzzy_match(String query, String candidate, List{sz}* positions = null) {
	return headless::fuzzy_match(query, candidate, positions);
}

<* Filter `candidates` against `query` into `out`, best first; see `kit::headless::fuzzy_rank`. *>
fn void fuzzy_rank(
	String query,
	String[] candidates,
	List{FuzzyRank}* out
) => headless::fuzzy_rank(query, candidates, out);
