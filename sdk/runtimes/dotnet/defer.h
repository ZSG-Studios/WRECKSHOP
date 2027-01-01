#include <mono/metadata/assembly.h>
#include <mono/metadata/image.h>

// Fixed, little-endian layout. managed.cs writes the table in framework.h, and
// preload below checks the bounds and identity again before each first use.
typedef struct {
    uint32_t offset, size;
    uint16_t version[4];
    char token[16];  // lowercase hex, no terminator
    char name[128];  // filename with .dll and NUL
} Framework;
_Static_assert(sizeof(Framework) == 160, "catalog layout");
#include "framework.h"

enum { Core = 180, PayloadSize = 17777928 };
_Static_assert(sizeof framework / sizeof *framework == Core + 1, "framework count");
extern const unsigned char core_image[];
extern void copy_passive(void *destination, uint32_t offset, uint32_t bytes);

// One instance, one thread, one default load context. Never recycle image bytes.
static struct { void *bytes; MonoAssembly *assembly; } loaded[Core];

static bool identity(const Framework *f, MonoAssemblyName *id, bool request)
{
    if (!id) return false;
    const char *simple = mono_assembly_name_get_name(id);
    const char *culture = mono_assembly_name_get_culture(id);
    size_t length = strlen(f->name) - 4;
    if (!simple || strnlen(simple, 128) != length || strncasecmp(simple, f->name, length) ||
        (culture && *culture)) return false;

    uint16_t v[4];
    v[0] = mono_assembly_name_get_version(id, v+1, v+2, v+3);
    // Simple-name requests may omit version and token. A specified identity
    // must match the pinned image. No redirects, path probes or satellite search.
    if ((!request || v[0] || v[1] || v[2] || v[3]) &&
        memcmp(v, f->version, sizeof v)) return false;
    const char *token = (const char *)mono_assembly_name_get_pubkeytoken(id);
    if (!token || !*token) return request;
    return !strncasecmp(token, f->token, sizeof f->token);
}

static MonoAssembly *preload(MonoAssemblyName *id, char **paths, void *context)
{
    (void)paths;
    (void)context;
    const char *name = id ? mono_assembly_name_get_name(id) : NULL;
    if (!name) return NULL;
    size_t n = strnlen(name, 128);
    if (!n || n > 123) return NULL;
    for (unsigned i = 0; i < Core; i++) {
        const Framework *f = framework + i;
        if (strncasecmp(name, f->name, n) || strcmp(f->name+n, ".dll")) continue;
        if (!identity(f, id, true)) return NULL;
        if (loaded[i].assembly) return loaded[i].assembly;
        // Reentrancy on the same image, allocation failure or a damaged index
        // retires this store. No second source or stale partial cache.
        if (loaded[i].bytes || !f->size || f->offset > PayloadSize ||
            f->size > PayloadSize - f->offset) __builtin_trap();
        char *p = malloc(f->size);
        if (!p) __builtin_trap();
        loaded[i].bytes = p;
        copy_passive(p, f->offset, f->size);

        MonoImageOpenStatus status = MONO_IMAGE_OK;
        MonoImage *image = mono_image_open_from_data_with_name(p, f->size, 0, &status, 0, f->name);
        if (!image || status != MONO_IMAGE_OK) __builtin_trap();
        MonoAssembly *a = mono_assembly_load_from_full(image, f->name, &status, 0);
        if (!a || status != MONO_IMAGE_OK || mono_assembly_get_image(a) != image ||
            !identity(f, mono_assembly_get_name(a), false)) __builtin_trap();
        mono_image_close(image); // Assembly retains the image. Store retains p.
        loaded[i].assembly = a;
        return a;
    }
    return NULL; // CoreLib and private records follow the ordinary bundle path.
}

static void register_framework(void)
{
    mono_wasm_add_assembly(framework[Core].name, core_image, framework[Core].size);
    mono_install_assembly_preload_hook(preload, NULL);
}
