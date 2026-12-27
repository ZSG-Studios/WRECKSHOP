// The upstream non-crypto PAL calls arc4random_buf, which imports WASI random_get.
// Supply only ordinary hash-table seeding from the store's private libc PRNG.
// Deterministic, not an entropy source. No crypto entry point is registered.
static void guest_noncrypto_bytes(void *dst, int32_t length)
{
    if (length < 0 || (length && !dst)) __builtin_trap();
    unsigned char *out = dst;
    for (int32_t i = 0; i < length; i++)
        out[i] = (unsigned char)(rand() >> 16);
}
