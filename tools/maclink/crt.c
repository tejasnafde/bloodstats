// The little of a C runtime that a Blood program needs at start-up, for linking on a Mac.
// It replaces Microsoft's msvcrt.lib, so no Microsoft SDK is needed. Everything else comes from
// ucrtbase.dll, which is part of Windows 10 and 11. Windows CI links the real runtime instead.
#include <stdarg.h>
#include <stddef.h>

int _fltused = 1;

// Thread-local storage: the loader reads this directory to give each thread its own copy.
unsigned long _tls_index = 0;
__attribute__((section(".tls"))) char _tls_start = 0;
__attribute__((section(".tls$ZZZ"))) char _tls_end = 0;
typedef void (*tls_callback)(void *, unsigned long, void *);
__attribute__((section(".CRT$XLA"))) const tls_callback __xl_a = 0;
__attribute__((section(".CRT$XLZ"))) const tls_callback __xl_z = 0;
__attribute__((section(".rdata$T"), used)) const struct {
    void *start, *end, *index;
    const tls_callback *callbacks;
    unsigned int zero_fill, characteristics;
} _tls_used = {&_tls_start, &_tls_end, &_tls_index, &__xl_a + 1, 0, 0};

// Touches each page of a large stack frame in order, as the Windows guard page requires.
// Takes the size in rax and keeps every register, like Microsoft's own.
__asm__(".globl __chkstk\n"
        "__chkstk:\n"
        "  pushq %rcx\n"
        "  pushq %rax\n"
        "  cmpq $0x1000, %rax\n"
        "  leaq 24(%rsp), %rcx\n"
        "  jb 2f\n"
        "1: subq $0x1000, %rcx\n"
        "  testb $0, (%rcx)\n"
        "  subq $0x1000, %rax\n"
        "  cmpq $0x1000, %rax\n"
        "  ja 1b\n"
        "2: subq %rax, %rcx\n"
        "  testb $0, (%rcx)\n"
        "  popq %rax\n"
        "  popq %rcx\n"
        "  retq\n");

__declspec(dllimport) void *__acrt_iob_func(unsigned);
__declspec(dllimport) int __stdio_common_vfprintf(unsigned long long, void *, const char *, void *, va_list);
__declspec(dllimport) int __stdio_common_vsprintf(unsigned long long, char *, size_t, const char *, void *, va_list);

int printf(const char *format, ...) {
    va_list args;
    va_start(args, format);
    int n = __stdio_common_vfprintf(0, __acrt_iob_func(1), format, 0, args);
    va_end(args);
    return n;
}

int snprintf(char *out, size_t size, const char *format, ...) {
    va_list args;
    va_start(args, format);
    // 2 selects C99 behaviour: always end with NUL and return the full length.
    int n = __stdio_common_vsprintf(2, out, size, format, 0, args);
    va_end(args);
    return n;
}

typedef void (*initializer)(void);
__attribute__((section(".CRT$XCA"))) const initializer __xc_a = 0;
__attribute__((section(".CRT$XCZ"))) const initializer __xc_z = 0;

__declspec(dllimport) int _configure_narrow_argv(int);
__declspec(dllimport) int _initialize_narrow_environment(void);
__declspec(dllimport) int *__p___argc(void);
__declspec(dllimport) char ***__p___argv(void);
__declspec(dllimport) char ***__p__environ(void);
__declspec(dllimport) __attribute__((noreturn)) void exit(int);
int main(int, char **, char **);

void mainCRTStartup(void) {
    _configure_narrow_argv(1);
    _initialize_narrow_environment();
    for (const initializer *f = &__xc_a + 1; f < &__xc_z; f++)
        if (*f) (*f)();
    exit(main(*__p___argc(), *__p___argv(), *__p__environ()));
}
