# Repair

[Overview](README.md)

Keep the profile companion restricted to startup. Preserve the exact inverse and custody copy for separately authorized rollback.

## Source changes

TC24 installed the historical `tools/wreckshop.ps1` companion using patch `485C438E`. The checked preimage and inverse were `10EEAECF`; the installed postimage was `82A42ACA868E85FF7E76CF53FD25A5E03DD88DF4CFC7315592CEF5B7E37D0797`. The reviewed change was limited to the startup call site and profile-safe receipt handling. Rollback remained separately controlled.
