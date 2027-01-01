# Verification

[Overview](README.md)

## 2027-01-01

Require the focused producer fixture, then a qualifying credited FullDisplay original. Match the five plan inputs, 25 authority rows, 44 recipient rows and three original cues. Retain the earlier failed case.

### Registered control boundary

The current `gameplay-d29/full-display-input-from-closed-run` manifest 87A5D0AF165BAA621951BF2E484D47F6D44F1430354A2E23801E4A765D5EB883 registers a byte-preserving positive and ten exact refusals. They cover changed plan or review, review for another plan, missing original plan, missing cues or ownership observations, missing Host and B data, lossy capture, and missing worker completions. The `launch-fixtures/observations-and-projection-rows` manifest joins that control with its sibling observations. Its `gameplay-full-plan/closed-review-preserves-script-pins` boundary checks the original plan and review including 46 ordered steps, A:1/B:1/B:2 script digests and 25/44 checkpoints.

For credited proof, invoke `live-normalize` on the eligible closed FullDisplay original with the actual `--full-display-review-input` and matching `--full-display-review-input-sha256`. Require the successful original `fullDisplayInput` record and verify its file digest. Feed the original `live-normalize.json` and its admitted digest through the existing `live-compare` route. The decoder's reviewed analyzer input stays alongside those originals. Current accepted runtime output for the entire chain is Unknown.

## 2027-01-01 — QA Evidence readback

Windows offline run C8562394 (master 8F8F68B9) completed gameplay-d29 11/11, selection 09248338, case 4A3D956F, and gameplay-full-plan 71/71, selection D55E4336, script-pin case 724789AC. All 188 and 245 source pins respectively matched. Run 9374DC8A (master EA7D4582) passed launch-fixtures 16/16, selection 7561529E, case 0D50252D, 799 matching pins. Its nested report lists 16 observation, 29 rendering, 71 Full plan and 11 D29 cases. These overlap the direct controls. The closed-run fixture checks four synthetic journal rows and explicitly requires absent ControlExercise. The earliest missing offline check is to use the same producer with the selected FullDisplay plan and matching reviewed ControlExercise, verify all five projected fields and original plan bytes, then omit the reviewed exercise and require the specific refusal without publication.
