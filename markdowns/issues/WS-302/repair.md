# Repair

[Overview](README.md)

2027-01-01 UTC. The failure is in the operator-side check of a completed predecessor. It treats any observation in the carrier's window list as evidence of a window owned by the previously launched process. The carrier records observations across the desktop and applies its stop condition to descendant windows. An observation alone does not establish ownership.

The proposed replacement is limited to reading the original, reviewed stage receipt for identity and capture. Preserve the exit-code, stream-drain, stderr, stop, executable and fresh-output checks. Require the same stage manifest for both consumers. Retain the original declined commands and stage receipt. The replacement has zero starts.

## 2027-01-01 UTC · Partial repair and replacement review

The first private replacement preserved the stage and attributed the original desktop observation. QA Evidence found that it required an exact stage receipt digest only when the window list was nonempty. An altered receipt could instead supply an empty list, and a missing list could be read as empty. The replacement was withdrawn before identity or pin capture started.

The corrected proposal compares the stage receipt digest before reading its observation list in both consumers, validates the observation list shape, and accepts only the independently attributed observation on that original receipt. It also binds the same verified manifest before identity and capture. Prior process, exit, drain, stderr, tool and ownership guards remain in place. The revised operator files are private. They are prepared for independent review and are not eligible for use until the isolated predicate checks and exact releases pass.

The isolated check will exercise the actual admission function with the preserved original receipt, a clean ordinary predecessor, an altered stage receipt with an empty list, missing and malformed lists, an unexplained window, a recorded stop, a failed exit and an undrained result. These controls and the two dependent commands have zero starts at this update.