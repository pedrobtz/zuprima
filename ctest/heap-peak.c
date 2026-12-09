/*
 * A malloc interposer that measures the heap: loaded with LD_PRELOAD
 * (glibc), it keeps the bytes in use and their peak, which heap-test.c
 * reads through zpr_heap_live() and zpr_heap_peak(). It sees every
 * allocation of the process: PRIMA's ALLOCATE statements, the automatic
 * arrays and temporaries the Fortran compiler puts on the heap, the
 * Fortran runtime's own, and prima.c's. Sizes are malloc_usable_size()'s,
 * which is at least what was asked for.
 *
 * glibc only: it calls glibc's own entry points, __libc_malloc() and the
 * rest, so it needs no dlsym() (which allocates) to find them.
 */
#define _GNU_SOURCE
#include <errno.h>
#include <malloc.h>
#include <stddef.h>
#include <string.h>

extern void *__libc_malloc(size_t size);
extern void *__libc_calloc(size_t nmemb, size_t size);
extern void *__libc_realloc(void *ptr, size_t size);
extern void *__libc_memalign(size_t alignment, size_t size);
extern void __libc_free(void *ptr);

static size_t zpr_live, zpr_peak;

size_t zpr_heap_live(void);
size_t zpr_heap_peak(void);
void zpr_heap_reset(void);

size_t zpr_heap_live(void) {
  return zpr_live;
}

size_t zpr_heap_peak(void) {
  return zpr_peak;
}

/* The peak from now on starts at what is in use now. */
void zpr_heap_reset(void) {
  zpr_peak = zpr_live;
}

static void *zpr_took(void *p) {
  if (p != NULL) {
    zpr_live += malloc_usable_size(p);
    if (zpr_live > zpr_peak) {
      zpr_peak = zpr_live;
    }
  }
  return p;
}

static void zpr_gives(void *p) {
  if (p != NULL) {
    zpr_live -= malloc_usable_size(p);
  }
}

void *malloc(size_t size) {
  return zpr_took(__libc_malloc(size));
}

void *calloc(size_t nmemb, size_t size) {
  return zpr_took(__libc_calloc(nmemb, size));
}

void *realloc(void *ptr, size_t size) {
  void *p;
  size_t before = ptr != NULL ? malloc_usable_size(ptr) : 0;

  p = __libc_realloc(ptr, size);
  if (p == NULL && size != 0) {
    return NULL; /* ptr is untouched */
  }
  zpr_live -= before;
  return zpr_took(p);
}

void free(void *ptr) {
  zpr_gives(ptr);
  __libc_free(ptr);
}

void *memalign(size_t alignment, size_t size) {
  return zpr_took(__libc_memalign(alignment, size));
}

void *aligned_alloc(size_t alignment, size_t size) {
  return zpr_took(__libc_memalign(alignment, size));
}

int posix_memalign(void **memptr, size_t alignment, size_t size) {
  void *p = __libc_memalign(alignment, size);

  if (p == NULL) {
    return ENOMEM;
  }
  *memptr = zpr_took(p);
  return 0;
}
