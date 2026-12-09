/*
 * The C side of zuprima's patches to PRIMA; see zpr_prima_hooks.h.
 *
 * Fortran passes its CHARACTER arguments as a pointer and a length, with no
 * terminating NUL, and receives strings the same way: these functions
 * write at most str_len characters and return how many they wrote.
 */
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "zpr_prima_hooks.h"

/* Longer than any number PRIMA formats (its MAX_NUM_STR_LEN is 1024). */
#define ZPR_NUMBER_SIZE 1100

/* Where the hooks write: the run's record between zpr_prima_hooks_push()
 * and zpr_prima_hooks_pop(), this one otherwise. Not thread-safe, like
 * PRIMA's C interface; R calls the solvers from one thread. */
static zpr_prima_record zpr_default_record;
static zpr_prima_record *zpr_current_record = &zpr_default_record;

static void zpr_record_clear(zpr_prima_record *rec) {
  rec->errstop_n = 0;
  rec->errstop_code = 0;
  rec->errstop_text[0] = '\0';
  rec->warning_n = 0;
  rec->warning_text[0][0] = '\0';
  rec->fprint_n = 0;
}

/* "srname: msg", truncated to fit. */
static void zpr_record(char *dst, const char *srname, int srname_len,
                       const char *msg, int msg_len) {
  size_t used = 0;
  size_t room = ZPR_MESSAGE_SIZE - 1;
  size_t n;

  n = srname_len > 0 ? (size_t) srname_len : 0;
  if (n > room) {
    n = room;
  }
  memcpy(dst, srname, n);
  used = n;
  if (used + 2 <= room) {
    memcpy(dst + used, ": ", 2);
    used += 2;
  }
  n = msg_len > 0 ? (size_t) msg_len : 0;
  if (n > room - used) {
    n = room - used;
  }
  memcpy(dst + used, msg, n);
  used += n;
  dst[used] = '\0';
}

void zpr_prima_errstop(const char *srname, int srname_len, const char *msg,
                       int msg_len, int code) {
  zpr_prima_record *rec = zpr_current_record;

  /* The first error explains the run; later ones follow from it. */
  if (rec->errstop_n == 0) {
    zpr_record(rec->errstop_text, srname, srname_len, msg, msg_len);
    rec->errstop_code = code;
  }
  rec->errstop_n++;
}

void zpr_prima_warning(const char *srname, int srname_len, const char *msg,
                       int msg_len) {
  zpr_prima_record *rec = zpr_current_record;

  if (rec->warning_n < ZPR_MAX_WARNINGS) {
    zpr_record(rec->warning_text[rec->warning_n], srname, srname_len, msg,
               msg_len);
  }
  rec->warning_n++;
}

void zpr_prima_fprint(const char *string, int string_len, int to_file) {
  (void) string;
  (void) string_len;
  (void) to_file;
  zpr_current_record->fprint_n++;
}

/* Copies the NUL-terminated src into Fortran's str, returns its length. */
static int zpr_to_fortran(const char *src, char *str, int str_len) {
  size_t n = strlen(src);
  size_t room = str_len > 0 ? (size_t) str_len : 0;

  if (n > room) {
    n = room;
  }
  memcpy(str, src, n);
  return (int) n;
}

/* The number of decimal digits of v >= 0. */
static int zpr_digits(long v) {
  int n = 1;

  while (v >= 10) {
    v /= 10;
    n++;
  }
  return n;
}

/*
 * Fortran's 1PEw.dEe: one digit before the point, ndgt after it, an
 * exponent of nexp digits with its sign, right-justified in width
 * characters; width asterisks when the exponent needs more than nexp
 * digits. A value that is not finite is written as gfortran's
 * list-directed output writes it, unpadded: NaN, Infinity or -Infinity.
 * ctest/hooks-test.f90 compares this with the compiler's own WRITE.
 */
int zpr_prima_real2str(double x, int width, int ndgt, int nexp, char *str,
                       int str_len) {
  char mantissa[ZPR_NUMBER_SIZE];
  char out[ZPR_NUMBER_SIZE + 16];
  char *e;
  long ex;
  int len;

  if (isnan(x)) {
    return zpr_to_fortran("NaN", str, str_len);
  }
  if (isinf(x)) {
    return zpr_to_fortran(x > 0 ? "Infinity" : "-Infinity", str, str_len);
  }
  /* PRIMA asks for at most 17 digits and 3 exponent digits; the clamps
   * only keep a wrong request inside the buffers. */
  if (ndgt < 0 || ndgt > 64) {
    ndgt = ndgt < 0 ? 0 : 64;
  }
  if (nexp < 1 || nexp > 9) {
    nexp = nexp < 1 ? 1 : 9;
  }
  if (width < 0 || width > ZPR_NUMBER_SIZE - 1) {
    width = width < 0 ? 0 : ZPR_NUMBER_SIZE - 1;
  }
  /* "#": the point even when ndgt is 0, as Fortran writes it. */
  len = snprintf(mantissa, sizeof mantissa, "%#.*E", ndgt, x);
  e = len > 0 ? strchr(mantissa, 'E') : NULL;
  if (e == NULL) {
    return 0;
  }
  ex = strtol(e + 1, NULL, 10);
  *e = '\0';
  if (zpr_digits(ex < 0 ? -ex : ex) > nexp) {
    memset(out, '*', (size_t) width);
    out[width] = '\0';
    return zpr_to_fortran(out, str, str_len);
  }
  len = snprintf(out, sizeof out, "%sE%c%0*ld", mantissa, ex < 0 ? '-' : '+',
                 nexp, ex < 0 ? -ex : ex);
  if (len < 0) {
    return 0;
  }
  if (len < width) {
    char padded[ZPR_NUMBER_SIZE + 16];

    len = snprintf(padded, sizeof padded, "%*s", width, out);
    return len < 0 ? 0 : zpr_to_fortran(padded, str, str_len);
  }
  return zpr_to_fortran(out, str, str_len);
}

int zpr_prima_int2str(int x, char *str, int str_len) {
  char buf[32];
  int len = snprintf(buf, sizeof buf, "%d", x);

  return len < 0 ? 0 : zpr_to_fortran(buf, str, str_len);
}

/* Fortran's string as a NUL-terminated copy, truncated to fit buf. */
static void zpr_from_fortran(const char *str, int str_len, char *buf,
                             size_t size) {
  size_t n = str_len > 0 ? (size_t) str_len : 0;

  if (n > size - 1) {
    n = size - 1;
  }
  memcpy(buf, str, n);
  buf[n] = '\0';
}

double zpr_prima_str2real(const char *str, int str_len) {
  char buf[ZPR_NUMBER_SIZE];

  zpr_from_fortran(str, str_len, buf, sizeof buf);
  return strtod(buf, NULL);
}

/* Out of int's range, the nearest int. */
int zpr_prima_str2int(const char *str, int str_len) {
  char buf[ZPR_NUMBER_SIZE];
  long v;

  zpr_from_fortran(str, str_len, buf, sizeof buf);
  v = strtol(buf, NULL, 10);
  if (v > INT_MAX) {
    return INT_MAX;
  }
  if (v < INT_MIN) {
    return INT_MIN;
  }
  return (int) v;
}

zpr_prima_record *zpr_prima_hooks_push(zpr_prima_record *rec) {
  zpr_prima_record *prev = zpr_current_record;

  zpr_record_clear(rec);
  zpr_current_record = rec;
  return prev;
}

void zpr_prima_hooks_pop(zpr_prima_record *prev) {
  zpr_current_record = prev;
}

void zpr_prima_hooks_reset(void) {
  zpr_record_clear(zpr_current_record);
}

int zpr_prima_errstop_count(void) {
  return zpr_current_record->errstop_n;
}

int zpr_prima_errstop_code(void) {
  return zpr_current_record->errstop_code;
}

const char *zpr_prima_errstop_message(void) {
  return zpr_current_record->errstop_text;
}

int zpr_prima_warning_count(void) {
  return zpr_current_record->warning_n;
}

int zpr_prima_hooks_pushed(void) {
  return zpr_current_record != &zpr_default_record;
}

int zpr_prima_record_kept(const zpr_prima_record *rec) {
  return rec->warning_n < ZPR_MAX_WARNINGS ? rec->warning_n : ZPR_MAX_WARNINGS;
}

const char *zpr_prima_warning_message(void) {
  int kept = zpr_prima_record_kept(zpr_current_record);

  return zpr_current_record->warning_text[kept > 0 ? kept - 1 : 0];
}

int zpr_prima_fprint_count(void) {
  return zpr_current_record->fprint_n;
}
