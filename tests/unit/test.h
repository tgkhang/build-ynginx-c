/*
 * A tiny unit test helper. Each tests/unit/test_*.c file is one program:
 *
 *     #include "test.h"
 *     #include "my_module.h"
 *
 *     static void adds_numbers(void) { CHECK_INT(my_add(1, 2), 3); }
 *
 *     int main(void)
 *     {
 *         RUN(adds_numbers);
 *         return test_result();
 *     }
 *
 * A failed check is reported and the test continues, so one run shows every failure.
 */
#ifndef YNGINX_TEST_H
#define YNGINX_TEST_H

#include <stdio.h>
#include <string.h>

static int test_failures;

#define CHECK(cond)                                                                                \
    do {                                                                                           \
        if (!(cond)) {                                                                             \
            test_failures++;                                                                       \
            fprintf(stderr, "  %s:%d: CHECK(%s) failed\n", __FILE__, __LINE__, #cond);             \
        }                                                                                          \
    } while (0)

#define CHECK_INT(actual, expected)                                                                \
    do {                                                                                           \
        long long a_ = (long long)(actual);                                                        \
        long long e_ = (long long)(expected);                                                      \
        if (a_ != e_) {                                                                            \
            test_failures++;                                                                       \
            fprintf(stderr, "  %s:%d: %s is %lld, expected %lld\n", __FILE__, __LINE__, #actual,   \
                    a_, e_);                                                                       \
        }                                                                                          \
    } while (0)

/* Compares `len` bytes that need no ending '\0' with a C string. */
#define CHECK_BYTES(data, len, expected)                                                           \
    do {                                                                                           \
        const char *d_ = (const char *)(data);                                                     \
        size_t n_ = (size_t)(len);                                                                 \
        const char *e_ = (expected);                                                               \
        if (n_ != strlen(e_) || memcmp(d_, e_, n_) != 0) {                                         \
            test_failures++;                                                                       \
            fprintf(stderr, "  %s:%d: %s is \"%.*s\", expected \"%s\"\n", __FILE__, __LINE__,      \
                    #data, (int)n_, d_, e_);                                                       \
        }                                                                                          \
    } while (0)

#define RUN(test)                                                                                  \
    do {                                                                                           \
        int before_ = test_failures;                                                               \
        test();                                                                                    \
        printf("%s  %s\n", test_failures == before_ ? "ok  " : "FAIL", #test);                     \
    } while (0)

static inline int test_result(void)
{
    return test_failures == 0 ? 0 : 1;
}

#endif
