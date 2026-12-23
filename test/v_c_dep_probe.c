/* The C half of test/v_c_dep_test.zbr: a source of the program's own, found by `use
   v_c_dep_probe`. It CALLS strlen, abs, malloc and free (the Zebra program declares the
   last three itself, from the C library) and defines functions of its own -- the two
   kinds the V route's scan must tell apart: a prototype is forced for a function defined
   here and for none that is only called here.
   zebra_dep_not_this( in this comment, and the one in the string below, are not code. */
#include <string.h>
#include <stdlib.h>

#define ZEBRA_DEP_SCALE(x) \
    ((x) * 3)

static int zebra_dep_helper(int x) {
    /* malloc and free, called here: the Zebra program declares both itself */
    char *scratch = (char *)malloc(8);
    free(scratch);
    return abs(x) + (int)strlen("zebra_dep_not_this(");
}

int zebra_dep_add3(int a, int b, int c) {
    return a + b + c;
}

long long
zebra_dep_wide(long long a, long long b)
{
    return a * b + ZEBRA_DEP_SCALE(1);
}

double zebra_dep_half(double x) { return x / 2.0; }

int zebra_dep_len(const char *s) { return zebra_dep_helper(-1) - 20 + (int)strlen(s); }
