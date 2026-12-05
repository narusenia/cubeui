// Wrong habit (Java/C#): String.equals_ignore_case. Use `a.compare_to_ignore_case(b) == 0`.
// error: There is no member or method 'equals_ignore_case' on 'String'
fn bool same(String a) => a.equals_ignore_case("x");
