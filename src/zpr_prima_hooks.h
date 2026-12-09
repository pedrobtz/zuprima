/*
 * The C side of zuprima's patches to PRIMA (tools/patches/, design section
 * 8.2). PRIMA's Fortran calls the zpr_prima_* functions in place of ERROR
 * STOP, of writing to STDERR or a file, and of internal READ and WRITE.
 *
 * errstop() and warning() are recorded here, never printed: zuprima's
 * own validation keeps a run from reaching either (design section 4), and
 * a run that does is reported from R as zuprima_internal_error. The record
 * is process-wide, so the caller resets it before a run and reads it after.
 *
 * No R headers, so ctest/ links this file outside R.
 */
#ifndef ZPR_PRIMA_HOOKS_H
#define ZPR_PRIMA_HOOKS_H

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

/* The record, for zuprima and ctest/. */
void zpr_prima_hooks_reset(void);
int zpr_prima_errstop_count(void);
int zpr_prima_errstop_code(void);
const char *zpr_prima_errstop_message(void);
int zpr_prima_warning_count(void);
const char *zpr_prima_warning_message(void);
int zpr_prima_fprint_count(void);

#endif
