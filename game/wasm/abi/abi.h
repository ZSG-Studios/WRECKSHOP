#pragma once

#include <stddef.h>
#include <stdint.h>

enum {
    EGP_ABI_VERSION = 2,
    EGP_MOVE = 1,
    EGP_READ_X = 2,
    EGP_CONTACT = 4,
    EGP_ALL = 7,
    EGP_CAPACITY = 64
};

/*
 * Both records contain twelve little-endian 32-bit words (48 bytes).
 * bytes is the record length. owner, generation and sequence are nonzero.
 * x_mm is a signed lane coordinate in millimetres. contact is a begin-touch
 * event in that lane (0 or 1). caps and actions use the capability bits above.
 * The host zeroes inputs outside the grant. Both reserved words are zero.
 */
typedef struct {
    uint32_t bytes, version, owner, generation, sequence, caps;
    int32_t x_mm, dx;
    uint32_t contact, steps, hits, reserved;
} EgpRequest;

/* The reply echoes the first five words and the granted inputs. Its counters
 * advance by one step and by one hit only when contact is set. */
typedef struct {
    uint32_t bytes, version, owner, generation, sequence, actions;
    int32_t dx, observed_x_mm;
    uint32_t steps, hits, contact_ack, reserved;
} EgpReply;

#ifdef __cplusplus
#define EGP_STATIC_ASSERT static_assert
#else
#define EGP_STATIC_ASSERT _Static_assert
#endif

EGP_STATIC_ASSERT(sizeof(EgpRequest) == 48, "EgpRequest size");
EGP_STATIC_ASSERT(offsetof(EgpRequest, bytes) == 0, "EgpRequest.bytes offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, version) == 4, "EgpRequest.version offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, owner) == 8, "EgpRequest.owner offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, generation) == 12, "EgpRequest.generation offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, sequence) == 16, "EgpRequest.sequence offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, caps) == 20, "EgpRequest.caps offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, x_mm) == 24, "EgpRequest.x_mm offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, dx) == 28, "EgpRequest.dx offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, contact) == 32, "EgpRequest.contact offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, steps) == 36, "EgpRequest.steps offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, hits) == 40, "EgpRequest.hits offset");
EGP_STATIC_ASSERT(offsetof(EgpRequest, reserved) == 44, "EgpRequest.reserved offset");

EGP_STATIC_ASSERT(sizeof(EgpReply) == 48, "EgpReply size");
EGP_STATIC_ASSERT(offsetof(EgpReply, bytes) == 0, "EgpReply.bytes offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, version) == 4, "EgpReply.version offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, owner) == 8, "EgpReply.owner offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, generation) == 12, "EgpReply.generation offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, sequence) == 16, "EgpReply.sequence offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, actions) == 20, "EgpReply.actions offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, dx) == 24, "EgpReply.dx offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, observed_x_mm) == 28, "EgpReply.observed_x_mm offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, steps) == 32, "EgpReply.steps offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, hits) == 36, "EgpReply.hits offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, contact_ack) == 40, "EgpReply.contact_ack offset");
EGP_STATIC_ASSERT(offsetof(EgpReply, reserved) == 44, "EgpReply.reserved offset");

#undef EGP_STATIC_ASSERT

#ifdef __cplusplus
extern "C" {
#endif

/* Wasm i32 exports. The buffer offset is nonzero and names EGP_CAPACITY
 * private bytes. Exchange consumes a 48-byte request there and returns
 * 48 for an in-place reply or zero for invalid input. */
uint32_t egp_buffer(void);
uint32_t egp_exchange(uint32_t bytes);

#ifdef __cplusplus
}
#endif
