#include "../../../../../sdk/abi/abi.h"

// Compile the author callback in this translation unit for inlining.
#include "addon.cpp"

namespace {

alignas(WreckRequest) unsigned char scratch[WRECK_CAPACITY]{};
static_assert(sizeof(WreckRequest) <= sizeof(scratch) && sizeof(WreckReply) <= sizeof(scratch));

bool valid_request(const WreckRequest& request) {
    return request.bytes == sizeof(WreckRequest) &&
           request.version == WRECK_ABI_VERSION &&
           request.owner != 0 && request.generation != 0 && request.sequence != 0 &&
           (request.caps & ~uint32_t{WRECK_ALL}) == 0 &&
           request.dx >= -1 && request.dx <= 1 &&
           request.x_mm >= -9000 && request.x_mm <= 9000 &&
           request.contact <= 1 && request.reserved == 0 &&
           request.hits <= request.steps && request.steps != UINT32_MAX &&
           ((request.caps & WRECK_MOVE) || request.dx == 0) &&
           ((request.caps & WRECK_READ_X) || request.x_mm == 0) &&
           ((request.caps & WRECK_CONTACT) || request.contact == 0);
}

WreckReply make_reply(const WreckRequest& request) {
    const auto tick = on_tick({
        request.dx, request.x_mm, request.contact != 0, request.steps, request.hits
    });
    return {
        request.bytes, request.version, request.owner, request.generation, request.sequence,
        request.caps, tick.dx, tick.x_mm, tick.steps, tick.hits, tick.contact_ack, 0
    };
}

} // namespace

extern "C" uint32_t wreck_buffer() {
    return static_cast<uint32_t>(reinterpret_cast<uintptr_t>(scratch));
}

extern "C" uint32_t wreck_exchange(uint32_t bytes) {
    if (bytes != sizeof(WreckRequest)) {
        return 0;
    }
    WreckRequest request;
    __builtin_memcpy_inline(&request, scratch, sizeof(request));
    if (!valid_request(request)) {
        return 0;
    }

    const WreckReply reply = make_reply(request);
    __builtin_memcpy_inline(scratch, &reply, sizeof(reply));
    return sizeof(reply);
}
