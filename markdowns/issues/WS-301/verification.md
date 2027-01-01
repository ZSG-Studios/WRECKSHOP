# Verification

[Overview](README.md)

## 2027-01-01 · Offline proof pending

After independent review and MAIN's exact release, exercise `workflow-scheduling/dispatch-bundle` on the integrated source. Verify that a first envelope can still be recovered without a key, the original bare wake refuses after the original releases while a later envelope is active, the later keyed lookup succeeds, and the original keyed lookup refuses. Verify that a new envelope requires a key even when all previous envelopes have ended. Preserve the existing claim and write-conflict controls.

## 2027-01-01 · Windows offline proof

The released Windows x64 runs exercised the reviewed scheduler inputs linked in [Review](review.md). Each retained `dispatch-bundle` leaf passed. The full E09 selection contains 109 matching requested, observed and completed cases, with 163 matching source pins. The three passing commands exited zero with drained streams and empty stderr.

| Run | Result | Master SHA-256 | `dispatch-bundle` receipt SHA-256 |
| --- | --- | --- | --- |
| `B7227CBE-7C38-49F2-8A14-ED2D33E512F9` | 2/2, thread and bundle | `39F4F0AC7E8D91B35C09DAC4D1D1EF8E81CB60567FE05F3653BDED3C6AC70933` | `5E4E24962B207457A1279412C81E89B9ABB0C2C737C722BED9394A10C0C7F3BC` |
| `6223F0F8-4CDF-4403-8936-AA3E41B89958` | 3/3, helper-only, thread and bundle | `3F41D27809BCE4DE6F51FFCC96C2F518D7D56195754BB29309CD20C6C6E38592` | `4C1DD1DC8F373CAC02B58AAC2501FB35C75214A30BE5730827FE50904B375E10` |
| `A42B1CB3-E9E7-4503-8F03-7889BD5FD045` | 109/109, full workflow-scheduling suite | `BB5A16F148F45EC7754629BAE0811C5852AD816003C4B7F35E0BB081CCD5CB82` | `1CF87535D5BA2997D39BC78557F9CCA7AE2D3F5E129BCA8ECF77A454C663F5A3` |

The passing bundle verifies that a lone first wake recovers by exact thread, a delayed bare wake refuses after a successor is recorded, the successor key recovers the intended active slices, and the earlier key refuses after release. A later envelope also requires a key when all earlier envelopes have ended. The earlier H49 full command exited `-1` and its terminal SHA-256 `EDC8490C694F155E4D709E67446A162E03936A3B81692961B54BF9A92DCA634A` is retained separately. MAIN accepted the E09 offline proof on 2027-01-01. Warden checkoff remains the next action.
