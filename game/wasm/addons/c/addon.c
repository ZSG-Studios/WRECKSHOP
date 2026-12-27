#include <stdbool.h>
#include <stdint.h>

typedef struct {
    int32_t dx, x_mm;
    bool contact;
    uint32_t steps, hits;
} TickRequest;

typedef struct {
    int32_t dx, x_mm;
    bool contact_ack;
    uint32_t steps, hits;
} TickReply;

// The bridge supplies granted inputs and checks that the counters can advance.
static TickReply on_tick(TickRequest request)
{
    return (TickReply){
        .dx = request.dx,
        .x_mm = request.x_mm,
        .contact_ack = request.contact,
        .steps = request.steps + 1,
        .hits = request.hits + request.contact,
    };
}
