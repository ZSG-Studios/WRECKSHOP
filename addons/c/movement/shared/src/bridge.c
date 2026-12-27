#include "../../../../../sdk/abi/abi.h"

// Compile the author callback in this translation unit for inlining.
#include "addon.c"

_Alignas(EgpRequest) static unsigned char scratch[EGP_CAPACITY];
_Static_assert(sizeof(EgpRequest) <= sizeof(scratch) && sizeof(EgpReply) <= sizeof(scratch),
               "EGP ABI records fit in scratch");

static _Bool valid_request(const EgpRequest* request)
{
    return request->bytes == sizeof(EgpRequest) &&
           request->version == EGP_ABI_VERSION &&
           request->owner != 0 && request->generation != 0 && request->sequence != 0 &&
           (request->caps & ~(uint32_t)EGP_ALL) == 0 &&
           request->dx >= -1 && request->dx <= 1 &&
           request->x_mm >= -9000 && request->x_mm <= 9000 &&
           request->contact <= 1 && request->reserved == 0 &&
           request->hits <= request->steps && request->steps != UINT32_MAX &&
           ((request->caps & EGP_MOVE) || request->dx == 0) &&
           ((request->caps & EGP_READ_X) || request->x_mm == 0) &&
           ((request->caps & EGP_CONTACT) || request->contact == 0);
}

uint32_t egp_buffer(void)
{
    return (uint32_t)(uintptr_t)scratch;
}

uint32_t egp_exchange(uint32_t bytes)
{
    if (bytes != sizeof(EgpRequest)) {
        return 0;
    }

    EgpRequest request;
    __builtin_memcpy_inline(&request, scratch, sizeof(request));
    if (!valid_request(&request)) {
        return 0;
    }

    const TickReply tick = on_tick((TickRequest){
        request.dx, request.x_mm, request.contact != 0, request.steps, request.hits
    });
    const EgpReply reply = {
        request.bytes, request.version, request.owner, request.generation, request.sequence,
        request.caps, tick.dx, tick.x_mm, tick.steps, tick.hits, tick.contact_ack, 0
    };
    __builtin_memcpy_inline(scratch, &reply, sizeof(reply));
    return sizeof(reply);
}
