# ctest: PRIMA as zuprima vendors and patches it (src/prima/, src/zpr_prima_hooks.c),
# with zuprima's run layer (src/zpr_run.c) and build probe
# (src/zpr/zpr_probe.f90), built and run without R (roadmap Stages 1 and
# 2). tools/ci/platform.sh runs it with gfortran and with flang,
# heap-check with gfortran and stack-check with flang; mutation.yaml runs
# its programs too.
#
#   make                     build with $(FC) and $(CC), run every test
#   make FC=flang-new-18     the same with another Fortran compiler
#   make fixtures-check      compare with tests/testthat/fixtures/
#   make heap-check          the memory estimate against the peak heap
#                            measured in each solver's runs, and no byte
#                            left after them (Linux, glibc; gfortran)
#   make FC=flang-new-23 stack-check
#                            no array of PRIMA's on flang's C stack
#   make programs            build the test programs, run nothing
#   make clean
#
# Each compiler builds in its own directory, build/<compiler>/,
# fixtures-check in build/<compiler>-fixtures/ and stack-check's LLVM IR in
# build/<compiler>-ir/. A compiler message about the objects from src/
# fails the build ("warnings" target), as R CMD check would report it.
#
# GNU make. The Fortran objects are compiled one at a time, in the order of
# src/Makevars.in, which is an order their modules allow.

FC = gfortran
CC = cc
FFLAGS = -O2 -g
CFLAGS = -O2 -g -Wall -Wextra -pedantic -std=c99
# The fixtures' objectives must round as R does (ctest/problems.h).
FIXTURE_CFLAGS = -ffp-contract=off
# The fixtures are IEEE double arithmetic with every product rounded before
# it is added (tools/make-prima-fixtures). A compiler whose default target
# has fused multiply-add contracts a*b+c into one rounding, and every run
# then takes another path: gcc on GitHub's Ubuntu 26.04 runners defaults
# to -march=x86-64-v3. fixtures-check turns contraction off, in its own
# build; make test keeps the compiler's default, as R's build would.
NO_FMA = -ffp-contract=off
LDFLAGS =

SRC = ../src
B = build/$(notdir $(FC))

PRIMA_OBJECTS := $(shell sed -n 's|^  \(prima/[^ ]*\.o\) \\$$|\1|p' $(SRC)/Makevars.in)
OBJECTS = $(addprefix $(B)/,$(PRIMA_OBJECTS)) $(B)/zpr/zpr_probe.o \
  $(B)/zpr_prima_hooks.o $(B)/zpr_run.o
LIB = $(B)/libzprima.a
CPPFLAGS = -I$(SRC)/prima/c/include -I$(SRC) -DPRIMAC_STATIC

.NOTPARALLEL:
.PHONY: all test programs warnings fixtures-check compare-fixtures heap-check stack-check clean

all: test

$(B)/%.o: $(SRC)/%.f90
	@mkdir -p $(dir $@)
	$(FC) $(FFLAGS) -J$(B) -I$(B) -c $< -o $@ 2> $@.err; s=$$?; cat $@.err; exit $$s

$(B)/%.o: $(SRC)/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c $< -o $@ 2> $@.err; s=$$?; cat $@.err; exit $$s

$(LIB): $(OBJECTS)
	rm -f $@
	ar rcs $@ $(OBJECTS)

warnings: $(LIB)
	@if cat $(addsuffix .err,$(OBJECTS)) | grep . > /dev/null; then \
	  echo "compiler messages about the code from src/:"; \
	  cat $(addsuffix .err,$(OBJECTS)); exit 1; \
	else echo "no compiler message about the code from src/"; fi

$(B)/prima-test: prima-test.c problems.h $(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c prima-test.c -o $(B)/prima-test.o
	$(FC) $(LDFLAGS) -o $@ $(B)/prima-test.o $(LIB)

$(B)/run-test: run-test.c problems.h $(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c run-test.c -o $(B)/run-test.o
	$(FC) $(LDFLAGS) -o $@ $(B)/run-test.o $(LIB)

$(B)/hooks-test: hooks-test.f90 $(LIB)
	$(FC) $(FFLAGS) -I$(B) -c hooks-test.f90 -o $(B)/hooks-test.o
	$(FC) $(LDFLAGS) -o $@ $(B)/hooks-test.o $(LIB)

# The heap interposer and the memory estimate's oracle (design D20): glibc
# only, as the interposer calls glibc's own allocator. It fails under flang
# 23, which leaks the temporaries of PRIMA's vector subscripts (design
# section 11), so CI runs it with gfortran.
$(B)/heap-peak.so: heap-peak.c
	@mkdir -p $(B)
	$(CC) -O2 -g -Wall -Wextra -shared -fPIC -o $@ heap-peak.c

$(B)/heap-test: heap-test.c problems.h $(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c heap-test.c -o $(B)/heap-test.o
	$(FC) $(LDFLAGS) -o $@ $(B)/heap-test.o $(LIB) -ldl

heap-check:
	@if [ "$$(uname -s)" != Linux ]; then \
	  echo "heap-check: the interposer needs glibc; skipped on $$(uname -s)"; \
	else \
	  $(MAKE) $(B)/heap-test $(B)/heap-peak.so && \
	  LD_PRELOAD=$(abspath $(B)/heap-peak.so) $(B)/heap-test; \
	fi

# No automatic array left (design D31): flang puts automatic arrays on the C
# stack, where PRIMA's overflowed it from n = 255 (#18), and
# tools/patches/0004 makes them allocatable. Each of PRIMA's Fortran files is
# compiled to LLVM IR with $(FC), which must be flang, and an alloca whose
# size is known only at run time fails the check unless it is a character
# buffer (i8): one of PRIMA's messages, a few hundred bytes. An automatic
# array is an alloca of its element type, double or i32. tools/ci/platform.sh
# runs it with flang 23.
stack-check:
	@case "$(notdir $(FC))" in *flang*) ;; \
	  *) echo "stack-check: FC is $(FC); it needs flang"; exit 1 ;; esac
	@mkdir -p $(B)-ir && rm -f $(B)-ir/*.ll
	@n=0; for o in $(PRIMA_OBJECTS); do \
	  f=$(SRC)/$${o%.o}.f90; [ -f $$f ] || continue; \
	  ll=$(B)-ir/$$(echo $${o%.o} | tr / _).ll; \
	  $(FC) $(FFLAGS) -J$(B)-ir -I$(B)-ir -S -emit-llvm $$f -o $$ll || exit 1; \
	  n=$$((n + 1)); \
	done; \
	cat $(B)-ir/*.ll | awk -v n=$$n -v fc=$(notdir $(FC)) ' \
	  /^define / { fn = $$0; sub(/\(.*/, "", fn); sub(/.*@/, "", fn) } \
	  /= alloca [^,]+, i(32|64) %/ && !/= alloca i8, / { print "FAIL " fn ": " $$0; bad++ } \
	  END { if (bad) { print bad " arrays on the stack"; exit 1 } \
	    print "ok   stack-check: no array on the stack in the " n " Fortran files of PRIMA (" fc ")" }'

$(B)/fixtures: fixtures.c problems.h $(LIB)
	$(CC) $(CPPFLAGS) $(CFLAGS) $(FIXTURE_CFLAGS) -c fixtures.c -o $(B)/fixtures.o
	$(FC) $(LDFLAGS) -o $@ $(B)/fixtures.o $(LIB)

programs: $(B)/prima-test $(B)/run-test $(B)/hooks-test

test: warnings programs
	$(B)/prima-test
	$(B)/run-test
	$(B)/hooks-test

# The vendored, patched build against upstream's (design D11): every line of
# every fixture, bit for bit. Meaningful where the fixtures were made: x86_64
# Linux, glibc and gfortran (see their provenance); tools/ci/platform.sh
# runs it there only.
fixtures-check:
	$(MAKE) B=$(B)-fixtures FFLAGS="$(FFLAGS) $(NO_FMA)" CFLAGS="$(CFLAGS) $(NO_FMA)" compare-fixtures

# run-test --no-fma: the probe agrees that this build has no fused
# multiply-add, so the R tests' fixtures_exact() would say yes here.
compare-fixtures: $(B)/fixtures $(B)/run-test
	$(B)/run-test --no-fma
	@status=0; \
	for s in uobyqa newuoa bobyqa lincoa cobyla; do \
	  f=../tests/testthat/fixtures/prima-$$s.json; \
	  grep '^    {"solver"' $$f | sed 's/^    //; s/,$$//' > $(B)/want-$$s.txt; \
	  $(B)/fixtures $$s > $(B)/got-$$s.txt || status=1; \
	  if cmp -s $(B)/want-$$s.txt $(B)/got-$$s.txt; then \
	    echo "ok   $$s: $$(wc -l < $(B)/got-$$s.txt | tr -d ' ') runs equal $$f"; \
	  else \
	    echo "FAIL $$s: differs from $$f"; diff $(B)/want-$$s.txt $(B)/got-$$s.txt; status=1; \
	  fi; \
	done; exit $$status

clean:
	rm -rf build
