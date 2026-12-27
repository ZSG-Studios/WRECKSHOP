# WRECKSHOP website

The static site uses Astro, Starlight, Tailwind and Pagefind. Public pages
come from [documents](../documents/). Author the homepage in `index.md`
and task guides in `guides/`. The loader excludes the authoring README.
The site has no dependency on archived projects or their generated pages.

## Build on Windows x64

Use PowerShell 7.2+ and Xmake 3.1.3. The [portable Windows archive](https://github.com/xmake-io/xmake/releases/download/v3.1.3/xmake-v3.1.3.win64.zip)
has SHA-256 `8f16f3753b4df38b2f5dc45c106d7ff853dbd8cffc406b6c70c7eda909e5eb3f`.
From the checkout root, use the Xmake executable on your path or substitute
its full local path. Run setup once to provision the pinned Node toolchain.

```powershell
$env:XMAKE_GLOBALDIR = "$PWD/.data/cache/xmake"
$env:XMAKE_CONFIGDIR = "$PWD/.data/build/xmake"
xmake ws setup
xmake ws website
xmake ws --offline website
```

The first site build installs locked packages into an isolated run folder
with npm scripts disabled. Later offline runs use the local package cache.
Find the generated site in `.data/testing/website/build/<run>/dist/` and
the corresponding logs and validation receipt under the same subject.
The build checks the homepage, guide and search files. No deployment is
configured. A sitemap needs a confirmed public URL.

## Tooling plan

Use [Xmake](../xmake.lua) as the common entry point. Run `xmake ws --help`
for tasks and flags. The existing PowerShell launcher handles Windows
setup, build records and retention. Cargo owns Rust dependencies and
incremental compilation. Keep language-specific compilers in the tool
catalog. Plan native library management through Xmake for dependencies
outside Cargo. Verify each platform separately before claiming support or
build speed improvements.
