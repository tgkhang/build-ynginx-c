# make            debug build: build/debug/ynginx, stops with a report on memory errors
# make release    optimized build: build/release/ynginx
# make test       unit and integration tests, using the debug build
# make check      everything CI runs: format, warnings as errors, tests
# make fmt        format the code
# make analyze    look for bugs without running the program (gcc -fanalyzer)
# make clean
#
# Every src/*.c file is found automatically. Every tests/unit/test_*.c file becomes one
# test program, linked with all of src/ except main.c.

CC       = gcc
CPPFLAGS = -D_GNU_SOURCE -Isrc -MMD -MP
WARNINGS = -Wall -Wextra -Wpedantic -Wshadow -Wstrict-prototypes -Wvla
CFLAGS   = -std=c17 -g $(WARNINGS) $(EXTRA)
LDLIBS   =

DEBUG    = -O0 -fno-omit-frame-pointer -fsanitize=address,undefined -fno-sanitize-recover=all
RELEASE  = -O2

SRC   = $(wildcard src/*.c)
TESTS = $(patsubst tests/unit/%.c,build/debug/%,$(wildcard tests/unit/test_*.c))
CODE  = $(wildcard src/*.[ch] tests/unit/*.[ch])

DEBUG_OBJ   = $(SRC:src/%.c=build/debug/%.o)
RELEASE_OBJ = $(SRC:src/%.c=build/release/%.o)
LIB_OBJ     = $(filter-out build/debug/main.o,$(DEBUG_OBJ))

.PHONY: all release test unit integration check fmt fmt-check analyze clean
.SECONDARY:

all: build/debug/ynginx
release: build/release/ynginx

build/debug/ynginx: $(DEBUG_OBJ)
	$(CC) $(CFLAGS) $(DEBUG) -o $@ $^ $(LDLIBS)

build/release/ynginx: $(RELEASE_OBJ)
	$(CC) $(CFLAGS) $(RELEASE) -o $@ $^ $(LDLIBS)

build/debug/%.o: src/%.c Makefile
	@mkdir -p $(@D)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(DEBUG) -c -o $@ $<

build/release/%.o: src/%.c Makefile
	@mkdir -p $(@D)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(RELEASE) -c -o $@ $<

build/debug/test_%: tests/unit/test_%.c $(LIB_OBJ) Makefile
	@mkdir -p $(@D)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(DEBUG) -o $@ $< $(LIB_OBJ) $(LDLIBS)

test: unit integration

unit: $(TESTS)
	@failed=0; for t in $(TESTS); do echo "== $$t"; $$t || failed=1; done; exit $$failed

integration: build/debug/ynginx
	YNGINX_BIN=$(CURDIR)/build/debug/ynginx python3 -B -m unittest discover -s tests/integration -v

check: fmt-check
	$(MAKE) clean
	$(MAKE) release test EXTRA=-Werror

fmt:
	clang-format -i $(CODE)

fmt-check:
	clang-format --dry-run --Werror $(CODE)

analyze:
	@set -e; for f in $(SRC); do echo "== $$f"; $(CC) -D_GNU_SOURCE -Isrc $(CFLAGS) -O0 -fanalyzer -c -o /dev/null $$f; done

# build/ itself is a mounted volume in Docker, so only its contents are removed
clean:
	rm -rf build/debug build/release

-include $(wildcard build/*/*.d)
