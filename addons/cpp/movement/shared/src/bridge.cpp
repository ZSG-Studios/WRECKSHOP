#include "../../../../../sdk/abi/abi.h"

// Compile the author callback in this translation unit for inlining.
#include "addon.cpp"

namespace {

alignas(EgpRequest) unsigned char scratch[EGP_CAPACITY]{};
static_assert(sizeof(EgpRequest) <= sizeof(scratch) && sizeof(EgpReply) <= sizeof(scratch));

bool valid_request(const EgpRequest& request) {
    return request.bytes == sizeof(EgpRequest) &&
           request.version == EGP_ABI_VERSION &&
           request.owner != 0 && request.generation != 0 && request.sequence != 0 &&
           (request.caps & ~uint32_t{EGP_ALL}) == 0 &&
           request.dx >= -1 && request.dx <= 1 &&
           request.x_mm >= -9000 && request.x_mm <= 9000 &&
           request.contact <= 1 && request.reserved == 0 &&
           request.hits <= request.steps && request.steps != UINT32_MAX &&
           ((request.caps & EGP_MOVE) || request.dx == 0) &&
           ((request.caps & EGP_READ_X) || request.x_mm == 0) &&
           ((request.caps & EGP_CONTACT) || request.contact == 0);
}

EgpReply make_reply(const EgpRequest& request) {
    const auto tick = on_tick({
        request.dx, request.x_mm, request.contact != 0, request.steps, request.hits
    });
    return {
        request.bytes, request.version, request.owner, request.generation, request.sequence,
        request.caps, tick.dx, tick.x_mm, tick.steps, tick.hits, tick.contact_ack, 0
    };
}

} // namespace

extern "C" uint32_t egp_buffer() {
    return static_cast<uint32_t>(reinterpret_cast<uintptr_t>(scratch));
}

extern "C" uint32_t egp_exchange(uint32_t bytes) {
    if (bytes != sizeof(EgpRequest)) {
        return 0;
    }
    EgpRequest request;
    __builtin_memcpy_inline(&request, scratch, sizeof(request));
    if (!valid_request(request)) {
        return 0;
    }

    const EgpReply reply = make_reply(request);
    __builtin_memcpy_inline(scratch, &reply, sizeof(reply));
    return sizeof(reply);
}
