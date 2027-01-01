# Repair

[Overview](README.md)

2027-01-01 UTC. The launcher called provider release before inspecting its cleanup report. When the provider published an incomplete report and threw, the outer teardown lost the specific disposition and recorded a generic finalization error. A returned provider refusal was attributed to an image lease through the same wrapper. Preserve the original failure and any independent native or image fault. The recorded repair phase is pending its exact release.

## 2027-01-01 UTC · Integrated provider disposition

Original launcher result 938CE4FF carried the primary connect-ready-B failure and the worker cleanup warning. Its provider report listed worker closure as unresolved. The native A, B and Host terminal records each recorded cancellation with closed streams and an empty owned job. The outer cleanup wrapper attributed the provider callback exception to generic process or image finalization because it skipped the provider's published report when the callback threw.

The release wrapper now reads the provider's report after the protected callback, whether the callback returns or throws. It records an incomplete provider report or an explicit refusal as unconfirmed provider release, retains the first failure, and leaves the aggregate release false. An exception without a reported incompletion still reaches the generic finalizer guard. A confirmed image-lease fault retains its existing diagnostic. No worker, provider, image, or native cleanup guard changed.

The launch reason catalog gives the specific cleanup-only result a stable code and preserves earlier known failure precedence. The registered teardown assertions cover a report followed by a throw, an explicit refusal, no report after a throw, a complete report followed by a throw, a clean release with and without a primary failure, genuine image/finalizer faults, and the cleanup-only code. Independent source review and the whitespace check passed. Focused Windows execution is pending release.

Reviewed inputs: status.lua 5F78CCE188E44161A754A8F542927C7EBD6B7C464F26F47055F06B1367FC607F, reason.lua 393DA336ED9825606D073D02B143055F800C3866B70CBF38D1A13AC8916DBCDB, terminal_checks.lua 663E3E020343C6AADCE48DCC3269AA73DFC9F7AE80B9D5DD17A537F8E04EA8A2.
