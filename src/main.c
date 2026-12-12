/*
 * ynginx: a simple nginx, written by hand in C to learn how nginx works.
 *
 * Start with docs/spec/README.md. docs/spec/02-architecture.md lists which file
 * each component goes into. The Makefile compiles every .c file in src/.
 */
#include <stdio.h>
#include <string.h>

#define YNGINX_VERSION "0.1.0"

int main(int argc, char **argv)
{
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-v") == 0) {
            /* like `nginx -v`, the version goes to stderr */
            fprintf(stderr, "ynginx version: ynginx/%s\n", YNGINX_VERSION);
            return 0;
        }
    }

    fprintf(stderr,
            "ynginx: nothing implemented yet, start with step 1 in docs/spec/03-steps.md\n");
    return 1;
}
