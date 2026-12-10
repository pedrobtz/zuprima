#!/usr/bin/env bash
# The package's own per-OS checks, run by r-actions' platforms.yml
# (.github/workflows/platforms.yaml) as `tools/ci/platform.sh <os>`.
#
# ubuntu: ctest/, the vendored and patched PRIMA built and run without R
# (roadmap Stage 1), under gfortran and under flang; on x86_64, also the
# bit-for-bit comparison with the upstream fixtures
# (tests/testthat/fixtures/), which were made with gfortran there. The
# runner's gcc defaults to -march=x86-64-v3, so make test runs PRIMA with
# fused multiply-adds, as R's build there would, and fixtures-check builds
# it again without them, as the fixtures were (ctest/Makefile). With
# gfortran, heap-check measures the heap PRIMA's runs take against the
# estimate zuprima's memory pre-check makes (design D20); not with flang,
# which leaks the temporaries of PRIMA's vector subscripts (design section
# 11). flang builds with no flag, as R's build does, and stack-check shows
# that no array of PRIMA's is left on its C stack (design D31).
#
# macOS and Windows build PRIMA in the R CMD check legs; ctest/ does not
# run there (platforms.yaml asks for Ubuntu only).
set -euo pipefail

os=${1:?usage: tools/ci/platform.sh <os>}
if [ "$os" != ubuntu ]; then
  echo "no per-OS checks for $os"
  exit 0
fi

# flang 23, the version of CRAN's fedora-clang flavour and of r-hub's
# clang23 image, from apt.llvm.org: Ubuntu's own flang-18 misreads two
# constant powers in PRIMA's linalg.f90 as overflowing and warns, a
# folding bug later versions fixed.
LLVM_VERSION=${LLVM_VERSION:-23}
FLANG=flang-new-$LLVM_VERSION

as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi
}

echo "::group::Install gfortran and flang $LLVM_VERSION"
codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
curl -fsSL https://apt.llvm.org/llvm-snapshot.gpg.key |
  as_root tee /etc/apt/trusted.gpg.d/apt.llvm.org.asc > /dev/null
echo "deb http://apt.llvm.org/$codename/ llvm-toolchain-$codename-$LLVM_VERSION main" |
  as_root tee /etc/apt/sources.list.d/llvm.list > /dev/null
as_root apt-get update -qq
as_root env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  gfortran gcc make "flang-$LLVM_VERSION" > /dev/null
gfortran --version | head -n 1
"$FLANG" --version | head -n 1
echo "::endgroup::"

cd ctest

echo "::group::ctest with gfortran"
make FC=gfortran CC=gcc FFLAGS="-O2 -g -Wall -pedantic"
echo "::endgroup::"

echo "::group::ctest heap-check with gfortran"
make FC=gfortran CC=gcc FFLAGS="-O2 -g -Wall -pedantic" heap-check
echo "::endgroup::"

if [ "$(uname -m)" = x86_64 ]; then
  echo "::group::ctest fixtures with gfortran"
  make FC=gfortran CC=gcc FFLAGS="-O2 -g -Wall -pedantic" fixtures-check
  echo "::endgroup::"
fi

echo "::group::ctest with $FLANG"
make FC="$FLANG" CC=gcc FFLAGS="-O2 -pedantic"
echo "::endgroup::"

echo "::group::ctest stack-check with $FLANG"
make FC="$FLANG" CC=gcc FFLAGS="-O2 -pedantic" stack-check
echo "::endgroup::"

