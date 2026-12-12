/* Shows how a unit test looks. Delete it when you have written your own (step 3). */
#include "test.h"

static void compares_integers(void)
{
    CHECK_INT(1 + 1, 2);
}

/* Table-driven: one row per case, one loop. Adding a case is one line. */
static void compares_bytes(void)
{
    static const struct {
        const char *input;
        size_t len;
        const char *expected;
    } cases[] = {
        {"GET / HTTP/1.1", 3, "GET"},
        {"hello", 5, "hello"},
        {"hello", 0, ""},
    };

    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); i++) {
        CHECK_BYTES(cases[i].input, cases[i].len, cases[i].expected);
    }
}

int main(void)
{
    RUN(compares_integers);
    RUN(compares_bytes);
    return test_result();
}
