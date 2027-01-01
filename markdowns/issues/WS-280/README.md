# WS-280 — B22 inherited selection fixture Cargo failure

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** Startup, with J04

**Next** Independently review the inherited fixture census and obtain a scoped Windows release for the original failed selector and its two unstarted siblings.

## Finding

Ordinary B22 recovery 9872E782 passed selectors 1–20, then inherited-selected-original-a-and-b-close-cleanly failed on Cargo 101 at selection 21. Two later selectors were unstarted. The outer command signed -1 and drained at 13:55:28 UTC on 2027-01-01. The retained A child passed its bootstrap checks, exited 0 and produced empty stderr. Windows cleanup proved the owned job empty and returned its lifetime process total of two. The fixture expected one. The identity of the second member in that original is Unknown.

## Repair and review

Startup updated the Windows inherited fixture to take a complete census while the original child is held at a bounded, fixture-local rendezvous. It requires the exact harness image name and console host named in the existing Windows startup contract, then checks that cleanup proves the same total with no active processes. Independent review and execution are pending. The prior role verification cost refusal in [WS-274](../WS-274/README.md) is distinct and its repaired selector passed.

## Verification

Master 01F421C0, failed selection F92517B9, leaf EDDDA5CA, Cargo stdout 3B626729 and stderr C8E667F6 bind the original. After the verified repair and scoped release, require the exact failing selector and two unstarted selectors on matching reviewed inputs. Preserve the first 20 original retry passes and earlier 13 B22 passes within their read scopes.

## History

- 2027-01-01 · Recorded the distinct original B22 recovery failure. No cause or passing successor credited.
- 2027-01-01 · Joined the retained A child result to the parent assertion and installed a fixture-only census correction for review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
