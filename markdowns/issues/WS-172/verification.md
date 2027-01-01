# Verification

[Overview](README.md)

The original Windows verification-contract failed-case result `AEC63F01` passed 1/1 in the ordinary suite. It refuses contradictory top-level counts with matching nested counts, and contradictory nested counts with matching top-level counts, in both progress and final validation. It accepts a valid sparse result. Warden accepted the original selected case under master `C571E5DC` on 2026-12-30.
