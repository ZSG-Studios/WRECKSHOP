#pragma once

#include <stddef.h>
#include <stdint.h>

enum {
    WRECK_ABI_VERSION = 2,
    WRECK_MOVE = 1,
    WRECK_READ_X = 2,
    WRECK_CONTACT = 4,
    WRECK_ALL = 7,
    WRECK_CAPACITY = 64
};

/*
 * Both records contain twelve little-endian 32-bit words (48 bytes).
 * bytes is the record length. owner, generation and sequence are nonzero.
 * x_mm is a signed lane coordinate in millimetres. contact is a begin-touch
 * event in that lane (0 or 1). caps and actions use the capability bits above.
 * A guest refuses a request whose caps has any bit outside WRECK_ALL.
 * The host zeroes inputs outside the grant, and a guest refuses a nonzero one:
 * dx needs WRECK_MOVE, x_mm needs WRECK_READ_X, contact needs WRECK_CONTACT.
 * A guest also refuses dx outside -1 to 1 and x_mm outside -9000 to 9000.
 * Both reserved words are zero.
 * hits never exceeds steps: an exchange adds one step and at most one hit.
 * steps in a request is below UINT32_MAX, so the reply can hold the next count.
 */
typedef struct {
    uint32_t bytes, version, owner, generation, sequence, caps;
    int32_t x_mm, dx;
    uint32_t contact, steps, hits, reserved;
} WreckRequest;

/* The reply echoes the first five words and the granted inputs. Its counters
 * advance by one step and by one hit only when contact is set. */
typedef struct {
    uint32_t bytes, version, owner, generation, sequence, actions;
    int32_t dx, observed_x_mm;
    uint32_t steps, hits, contact_ack, reserved;
} WreckReply;

#ifdef __cplusplus
#define WRECK_STATIC_ASSERT static_assert
#else
#define WRECK_STATIC_ASSERT _Static_assert
#endif

WRECK_STATIC_ASSERT(sizeof(WreckRequest) == 48, "WreckRequest size");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, bytes) == 0, "WreckRequest.bytes offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, version) == 4, "WreckRequest.version offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, owner) == 8, "WreckRequest.owner offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, generation) == 12, "WreckRequest.generation offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, sequence) == 16, "WreckRequest.sequence offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, caps) == 20, "WreckRequest.caps offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, x_mm) == 24, "WreckRequest.x_mm offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, dx) == 28, "WreckRequest.dx offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, contact) == 32, "WreckRequest.contact offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, steps) == 36, "WreckRequest.steps offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, hits) == 40, "WreckRequest.hits offset");
WRECK_STATIC_ASSERT(offsetof(WreckRequest, reserved) == 44, "WreckRequest.reserved offset");

WRECK_STATIC_ASSERT(sizeof(WreckReply) == 48, "WreckReply size");
WRECK_STATIC_ASSERT(offsetof(WreckReply, bytes) == 0, "WreckReply.bytes offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, version) == 4, "WreckReply.version offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, owner) == 8, "WreckReply.owner offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, generation) == 12, "WreckReply.generation offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, sequence) == 16, "WreckReply.sequence offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, actions) == 20, "WreckReply.actions offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, dx) == 24, "WreckReply.dx offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, observed_x_mm) == 28, "WreckReply.observed_x_mm offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, steps) == 32, "WreckReply.steps offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, hits) == 36, "WreckReply.hits offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, contact_ack) == 40, "WreckReply.contact_ack offset");
WRECK_STATIC_ASSERT(offsetof(WreckReply, reserved) == 44, "WreckReply.reserved offset");

#undef WRECK_STATIC_ASSERT

#ifdef __cplusplus
extern "C" {
#endif

/* Wasm i32 exports. The buffer offset is nonzero and names WRECK_CAPACITY
 * private bytes. Exchange consumes a 48-byte request there and returns
 * 48 for an in-place reply or zero for invalid input. Returning zero is a refusal
 * and leaves the 48-byte record unchanged. A guest without an interpreter also
 * leaves the 16 bytes behind the record unchanged. */
uint32_t wreck_buffer(void);
uint32_t wreck_exchange(uint32_t bytes);

#ifdef __cplusplus
}
#endif
