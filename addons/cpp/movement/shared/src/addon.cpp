#include <cstdint>

namespace {

struct TickRequest {
    std::int32_t dx, x_mm;
    bool contact;
    std::uint32_t steps, hits;
};

struct TickReply {
    std::int32_t dx, x_mm;
    bool contact_ack;
    std::uint32_t steps, hits;
};

// The bridge supplies granted inputs and checks that the counters can advance.
constexpr TickReply on_tick(const TickRequest& request)
{
    return {
        .dx = request.dx,
        .x_mm = request.x_mm,
        .contact_ack = request.contact,
        .steps = request.steps + 1,
        .hits = request.hits + request.contact,
    };
}

} // namespace
