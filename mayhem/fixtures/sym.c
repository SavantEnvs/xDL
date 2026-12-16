/* Source of the committed test fixtures (see make-fixtures.sh). */
__attribute__((noinline)) static int hidden_fn(int x) { return x * 3 + 1; }
__attribute__((noinline)) static int other_hidden(int x) { return x ^ 0x5a5a; }
int pub(int x) { return hidden_fn(x) + other_hidden(x + 1); }
