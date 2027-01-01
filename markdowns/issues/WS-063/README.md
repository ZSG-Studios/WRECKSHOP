# WS-063 — Stage 1 performance qualification

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Testing & Validation

**Next** After MAIN releases the pinned 144 Hz Steady reference, verify closed Host timing and both original clients’ physical presentation.

## Finding

The milestone performance matrix lacks matching physical presentation, declared client workload and settled dedicated-server measurements. The Stage 1 reference run measures the shared-machine workload. Dedicated-server qualification, ordinary-client qualification, crowded-client qualification, and the strict frame pair retain their own evidence requirements.

## Repair and review

Rendering prepares the reference workload. MAIN binds the build, workload and recorder, and Testing & Validation verifies the result. World & Physics matched the reviewed paired measurement fixture and reader inputs to the original offline receipt.

[Repair](repair.md) · [Review](review.md)

## Verification

The Windows performance suite passed 29/29 on its original inputs. Synthetic controls covered accounting, unavailable coverage and the 99% threshold. The shared 144 Hz reference still requires 3,600 completed Host ticks with zero boundary debt and both original clients’ qualifying physical presentation over the common 60-second window. The live result and physical coverage are Unknown.

[Verification](verification.md)

## History

### Prior register intake

> The milestone performance matrix lacks matching physical presentation, declared client workload and settled dedicated-server measurements.
>
> Use the existing H12/R16 limits. MAIN binds the required profile and qualified workload before actual measurements. Keep server, ordinary client and crowded client proof distinct from the strict frame pair. MAIN: Rendering now prepares the WS-063 plan; Testing stays the verifier. BATCH-H2: `steady-mode-table` passed, qualified (some refusals accept any error).

### 2027-01-01

World & Physics verified the offline rendering receipt and matching reader inputs. The older BATCH-H2 qualification remains historical. Physical Stage 1 reference evidence is still due.
