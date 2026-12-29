# WRECKSHOP website

The static site uses Astro, Starlight, Tailwind and Pagefind. Public pages
come from [documents](../documents/). Author the homepage in `index.md`
and task guides in `guides/`. The loader excludes the authoring README.
The site has no dependency on archived projects or their generated pages.

## Build on Windows x64

Use the [workspace bootstrap](../markdowns/skills/tooling.md#bootstrap-and-transition).
The site needs the pinned Node toolchain and cached locked npm inputs
for offline builds. Stage verified tool archives and the locked Cargo
cache for the [native build helper](../tools/pipeline/domains/build/lifecycle_bridge.lua).
Cargo cache preparation does not populate npm. Keep the old Windows
script for rollback only.

```text
xmake ws --offline setup
xmake ws --offline doctor
xmake ws --offline website
```

For a registered check with prepared tools and cached packages, use
`xmake ws --offline test-suite build-website`. The [site checker](../tools/pipeline/domains/build/website.lua)
uses a fresh distribution for the homepage, Rust guide and search index.
The missing-lock case must independently show a refusal.

Each site build must install locked packages into an isolated run folder
with npm scripts disabled. The build provider defaults to offline operation.
Check cache availability before building. A missing package blocks that
attempt. Keep any online cache preparation separately authorized.
Find the generated site in `.data/testing/website/build/<run>/dist/` and
the corresponding logs and validation receipt under the same subject.
The build checks the homepage, guide and search files. No deployment is
configured. A sitemap needs a confirmed public URL.

## Tooling plan

Use the [root task](../xmake.lua) and the shared build domain for setup,
build records and retention. Cargo owns Rust dependencies and
incremental compilation. Keep language-specific compilers in the tool
catalog. Plan native library management through Xmake for dependencies
outside Cargo. Verify each platform separately before claiming support or
build speed improvements.
