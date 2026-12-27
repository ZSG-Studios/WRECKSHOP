// Wasm32 only. All mutable state and Mono objects belong to this one store.
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <mono/metadata/attrdefs.h>
#include <mono/metadata/blob.h>
#include <mono/metadata/class.h>
#include <mono/metadata/metadata.h>
#include <mono/jit/mono-private-unstable.h>
#include "driver.h"
#include "gc-common.h"

#define API(name) __attribute__((export_name(#name))) int name
enum { MaxImages = 32, MaxBytes = 4 * 1024 * 1024, WireBytes = 48 };
typedef struct {
    const char *name;
    const unsigned char *data;
    uint32_t size;
} Assembly;
#include "defer.h"

static _Alignas(16) uint32_t wire[16];
static unsigned char *payload;
static uint32_t allocated;
static enum { Fresh, Reserved, Failed, Ready } state;
static MonoMethod *exchange, *proof, *features, *ticks;

static uint32_t word(const unsigned char *p)
{
    uint32_t value;
    memcpy(&value, p, sizeof value);
    return value;
}

static bool private_name(const char *name, uint32_t length)
{
    if (name[0] == '.' || strcmp(name + length - 4, ".dll") || strstr(name, "..")) return false;
    for (uint32_t i = 0; i < length; i++) {
        char c = name[i];
        if (!(('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z') ||
              ('0' <= c && c <= '9') || c == '.' || c == '_' || c == '-')) return false;
    }
    for (size_t i = 0; i < sizeof framework / sizeof *framework; i++)
        if (!strcasecmp(name, framework[i].name)) return false;
    return true;
}

static bool take(uint32_t *pos, uint32_t size)
{
    if (size > allocated - *pos) return false;
    *pos += size;
    while (*pos & 3) {
        if (*pos == allocated || payload[*pos] != 0) return false;
        ++*pos;
    }
    return true;
}

// Validate the whole envelope before Mono sees even the first image.
static unsigned parse(Assembly *images, char names[][128])
{
    if (memcmp(payload, "WRKD", 4) || word(payload + 4) != 1 || word(payload + 12) != allocated)
        return 0;
    uint32_t count = word(payload + 8), pos = 16;
    if (!count || count > MaxImages) return 0;
    for (unsigned i = 0; i < count; i++) {
        if (allocated - pos < 8) return 0;
        uint32_t len = word(payload + pos), size = word(payload + pos + 4);
        pos += 8;
        const unsigned char *name = payload + pos;
        if (len < 5 || len > 127 || !take(&pos, len)) return 0;
        memcpy(names[i], name, len);
        names[i][len] = 0;
        if (!private_name(names[i], len) || (!i && strcmp(names[i], "Wreck.Addon.dll"))) return 0;
        if (i > 1 && strcmp(names[i - 1], names[i]) >= 0) return 0;
        for (unsigned j = 0; j < i; j++)
            if (!strcasecmp(names[j], names[i])) return 0;
        const unsigned char *data = payload + pos;
        if (size < 2 || !take(&pos, size) || memcmp(data, "MZ", 2)) return 0;
        images[i] = (Assembly){names[i], data, size};
    }
    return pos == allocated ? count : 0;
}

static bool plain_type(MonoType *type, int kind)
{
    return type && !mono_type_is_byref(type) && mono_type_get_type(type) == kind;
}

static MonoMethod *resolve(MonoClass *klass, const char *name, unsigned arity, int result)
{
    MonoMethod *method = mono_wasm_assembly_find_method(klass, name, arity);
    if (!method || mono_method_get_class(method) != klass) return NULL;
    uint32_t flags = mono_method_get_flags(method, NULL);
    if (!(flags & MONO_METHOD_ATTR_STATIC) ||
        (flags & (MONO_METHOD_ATTR_ABSTRACT | MONO_METHOD_ATTR_PINVOKE_IMPL))) return NULL;
    MonoMethodSignature *sig = mono_method_signature(method);
    if (!sig || mono_signature_is_instance(sig) || mono_signature_get_param_count(sig) != arity ||
        !plain_type(mono_signature_get_return_type(sig), result)) return NULL;
    void *iter = NULL;
    if (arity && !plain_type(mono_signature_get_params(sig, &iter), MONO_TYPE_I4)) return NULL;
    return method;
}

static int invoke_int(MonoMethod *method, int *arg)
{
    int value;
    void *args[] = {arg};
    MONO_ENTER_GC_UNSAFE;
    MonoObject *error = NULL;
    MonoObject *result = mono_runtime_invoke(method, NULL, arg ? args : NULL, &error);
    if (error || !result) __builtin_trap();
    memcpy(&value, mono_object_unbox(result), sizeof value);
    MONO_EXIT_GC_UNSAFE;
    return value;
}

API(wreck_managed_alloc)(int bytes)
{
    if (state != Fresh || bytes < 16 || bytes > MaxBytes || (bytes & 3)) return 0;
    state = Failed;
    // Mono retains the registered bytes for the entire lifetime of this store.
    payload = malloc(bytes);
    if (!payload) return 0;
    allocated = bytes;
    state = Reserved;
    return (int)(uintptr_t)payload;
}

// Mono reads the SDK's binary runtime options directly from private memory.
// Match the invariant native libraries without exposing guest environment keys.
static void release_config(MonovmRuntimeConfigArguments *config, void *unused)
{
    (void)unused;
    free(config);
}

static bool configure(void)
{
    MonovmRuntimeConfigArguments *config = calloc(1, sizeof *config);
    if (!config) return false;
    config->kind = 1;
    config->runtimeconfig.data.data = (const char *)runtime_options;
    config->runtimeconfig.data.data_len = sizeof runtime_options;
    return monovm_runtimeconfig_initialize(config, release_config, NULL) == 0;
}

API(wreck_managed_load)(int bytes)
{
    if (state != Reserved) return 0;
    state = Failed;
    if ((uint32_t)bytes != allocated) return 0;
    Assembly images[MaxImages];
    char names[MaxImages][128];
    unsigned count = parse(images, names);
    if (!count) return 0;

    // The driver's return value indicates a PDB checksum, not registration success.
    register_framework();
    for (unsigned i = 0; i < count; i++)
        mono_wasm_add_assembly(images[i].name, images[i].data, images[i].size);
    extern int monoeg_g_setenv(const char *, const char *, int);
    monoeg_g_setenv("MONO_GC_PARAMS", "nursery-size=512k", 1);
    if (!configure()) return 0;
    if (!monoeg_g_setenv("MONO_INTERPRETER_OPTIONS", "-tiering,-inline,-ssa,-cprop,-super,-bblocks", 1)) return 0;
    mono_wasm_load_runtime(0);
    // Interpreter and nursery configuration belongs to startup. Keep the managed environment empty.
    if (unsetenv("MONO_INTERPRETER_OPTIONS") != 0 || unsetenv("MONO_GC_PARAMS") != 0) return 0;

    MonoAssembly *entry = NULL;
    for (unsigned i = 0; i < count; i++) {
        // The driver copied the registration names. Compare simple assembly names too.
        names[i][strlen(names[i]) - 4] = 0;
        MonoAssembly *a = mono_wasm_assembly_load(names[i]);
        if (!a) return 0;
        MonoAssemblyName *identity = mono_assembly_get_name(a);
        const char *actual = identity ? mono_assembly_name_get_name(identity) : NULL;
        if (!actual || strcmp(actual, names[i])) return 0;
        if (!i) entry = a;
    }
    MonoClass *bridge = mono_wasm_assembly_find_class(entry, "Wreck.Managed", "Bridge");
    unsigned required = MONO_TYPE_ATTR_ABSTRACT | MONO_TYPE_ATTR_SEALED;
    if (!bridge || (mono_class_get_flags(bridge) & required) != required) return 0;
    MonoMethod *bind = resolve(bridge, "Bind", 1, MONO_TYPE_I4);
    exchange = resolve(bridge, "Exchange", 1, MONO_TYPE_VOID);
    proof = resolve(bridge, "Proof", 0, MONO_TYPE_I4);
    features = resolve(bridge, "Features", 0, MONO_TYPE_I4);
    ticks = resolve(bridge, "Ticks", 0, MONO_TYPE_I4);
    if (!bind || !exchange || !proof || !features || !ticks) return 0;
    int address = (int)(uintptr_t)wire;
    if (invoke_int(bind, &address) != address) return 0;
    state = Ready;
    return 1;
}

API(wreck_buffer)(void) { return state == Ready ? (int)(uintptr_t)wire : 0; }
API(wreck_managed_proof)(void) { return state == Ready && invoke_int(proof, NULL) == 1; }
API(wreck_managed_features)(void) { return state == Ready ? invoke_int(features, NULL) : 0; }
API(wreck_managed_ticks)(void) { return state == Ready ? invoke_int(ticks, NULL) : 0; }

API(wreck_exchange)(int bytes)
{
    wire[WireBytes / 4] = 0;
    if (state != Ready || bytes != WireBytes) return 0;
    // Exchange returns void so Mono need not allocate a boxed integer on each tick.
    void *args[] = {&bytes};
    MONO_ENTER_GC_UNSAFE;
    MonoObject *error = NULL;
    mono_runtime_invoke(exchange, NULL, args, &error);
    if (error) __builtin_trap();
    MONO_EXIT_GC_UNSAFE;
    return wire[WireBytes / 4] == WireBytes ? WireBytes : 0;
}
