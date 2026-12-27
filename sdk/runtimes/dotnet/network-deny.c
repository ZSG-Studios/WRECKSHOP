#include <errno.h>

// WASI Preview 1 has no socket creation primitive. Satisfy the Microsoft
// SystemNative_Socket PAL locally so it translates the denial itself.
// No descriptor is allocated and no call crosses into the host.
__attribute__((visibility("hidden")))
int socket(int domain, int type, int protocol)
{
    (void)domain;
    (void)type;
    (void)protocol;
    errno = EACCES;
    return -1;
}
