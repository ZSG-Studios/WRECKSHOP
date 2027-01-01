# WRECKSHOP website

Astro and Starlight render [the homepage](../documents/index.md) at `/` and
[the addon guide](../documents/guides/check-an-addon.md) at
`/guides/check-an-addon/`. Edit the Markdown in [documents](../documents/).
The content loader includes the homepage and guides. Pagefind indexes the
built pages.

## Build on Windows x64

Follow the [workspace bootstrap](../markdowns/skills/tooling.md#bootstrap-and-transition).
The offline build needs the pinned Node toolchain, verified tool archives,
locked Cargo inputs for the [native build helper](../tools/pipeline/domains/build/lifecycle_bridge.lua)
and the npm packages pinned in [package-lock.json](package-lock.json).
Prepare the npm cache separately from Cargo.

```text
xmake ws --offline setup
xmake ws --offline doctor
xmake ws --offline website
```

The build runs `npm ci` with lifecycle scripts disabled in a fresh run
directory. A missing cached npm package blocks the offline build. Prepare
missing packages online only under a separate authorization.

| Build output | Location |
| --- | --- |
| Static site | `.data/testing/website/build/<run>/dist/` |
| Install and build logs | `.data/logs/website/build/<run>/` |
| Validation receipt | `.data/validation/website/build/<run>/result.json` |

## Verify website changes

Use the registered suite on prepared Windows inputs.

```text
xmake ws --offline test-suite build-website
```

The [suite](../tools/tests/suites/build-website/suite.json) checks the homepage,
Rust guide and search index from a fresh build. Its separate missing-lock case
checks that the build refuses an input without the lockfile. These commands
build and verify the static site locally.
