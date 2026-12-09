/*
 * The C side of zuprima's patches to PRIMA (tools/patches/, design section
 * 8.2). PRIMA's Fortran calls the zpr_prima_* functions in place of ERROR
 * STOP, of writing to STDERR or a file, and of internal READ and WRITE.
 *
 * errstop() and warning() are recorded here, never printed, and never
 * reach R from here: the hooks run inside PRIMA's Fortran frames, where an
 * R error would unwind through Fortran (design section 4). zuprima's own
 * validation keeps a run from reaching errstop (section 4), and a run that
 * does is reported from R as zuprima_internal_error; the warnings that
 * remain are signalled from R after the run (design D16).
 *
 * The record is a zpr_prima_record. A run makes its own record the current
 * one with zpr_prima_hooks_push() and puts the previous one back with
 * zpr_prima_hooks_pop(), so a run started inside another's objective keeps
 * its warnings apart from the outer run's. Without a push, the hooks write
 * to a static record, which zpr_prima_hooks_reset() clears (ctest/).
 *
 * No R headers, so ctest/ links this file outside R.
 */
#ifndef ZPR_PRIMA_HOOKS_H
#define ZPR_PRIMA_HOOKS_H

/* "SRNAME: message", truncated to fit. */
#define ZPR_MESSAGE_SIZE 512
/* Warnings kept per run. Each of PRIMA's warning sites fires at most once
 * in a run, and there are fewer than 32 (design D16); more are counted. */
#define ZPR_MAX_WARNINGS 32

typedef struct zpr_prima_record {
  int errstop_n;     /* errstop() calls */
  int errstop_code;  /* the first one's */
  char errstop_text[ZPR_MESSAGE_SIZE];
  int warning_n;     /* warning() calls, kept or not */
  char warning_text[ZPR_MAX_WARNINGS][ZPR_MESSAGE_SIZE]; /* the first ones */
  int fprint_n;      /* fprint() calls, discarded */
} zpr_prima_record;

/* Called from PRIMA's Fortran (bind(C) interfaces in the patched files). */
void zpr_prima_errstop(const char *srname, int srname_len, const char *msg,
                       int msg_len, int code);
void zpr_prima_warning(const char *srname, int srname_len, const char *msg,
                       int msg_len);
void zpr_prima_fprint(const char *string, int string_len, int to_file);
int zpr_prima_real2str(double x, int width, int ndgt, int nexp, char *str,
                       int str_len);
int zpr_prima_int2str(int x, char *str, int str_len);
double zpr_prima_str2real(const char *str, int str_len);
int zpr_prima_str2int(const char *str, int str_len);

/* Clears rec and makes it the record the hooks write to; returns the one
 * it replaces, for zpr_prima_hooks_pop(). */
zpr_prima_record *zpr_prima_hooks_push(zpr_prima_record *rec);
/* Makes prev, as zpr_prima_hooks_push() returned it, current again. */
void zpr_prima_hooks_pop(zpr_prima_record *prev);

/* The current record, for zuprima and ctest/. */
void zpr_prima_hooks_reset(void);
int zpr_prima_errstop_count(void);
int zpr_prima_errstop_code(void);
const char *zpr_prima_errstop_message(void);
int zpr_prima_warning_count(void);
/* The last warning kept, or "" if none. */
const char *zpr_prima_warning_message(void);
int zpr_prima_fprint_count(void);

/* Warnings kept in rec: min(warning_n, ZPR_MAX_WARNINGS). */
int zpr_prima_record_kept(const zpr_prima_record *rec);

/* Is a run's record current, rather than the static one? For tests: after
 * every run, however it ended, the answer must be no. */
int zpr_prima_hooks_pushed(void);

#endif
