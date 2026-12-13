// Links against probelib.lib, the import library jac writes for the dll.
#include <stdint.h>
#include <stdio.h>
#include <string.h>

__declspec(dllimport) int64_t jadd(int64_t a, int64_t b);
__declspec(dllimport) int64_t name_length(const char *name);
__declspec(dllimport) const char *greet(const char *name);
__declspec(dllimport) void jac_release(void *p);

int main(void) {
    const char *s = greet("msvc");
    int ok = jadd(2, 3) == 5 && name_length("hello") == 5 &&
             strcmp(s, "hi msvc") == 0;
    jac_release((void *)s);
    puts(ok ? "msvc link ok" : "msvc link wrong");
    return ok ? 0 : 1;
}
