# Release measurements

Released version: Beta 2.0.7.1. All strict PDR criteria accepted: **no**, open points below. These results are not a guarantee of in-game FPS.

- Catalogue and checks: **1756/1756**, including the 78 PDR situations and the 10,000-step fuzz.
- Integration: **244 cases**, status True.
- Linter: 74 files, status True.
- Soak: 1,728,000 frames, 8 simulated hours, 40 AI, 0 errors.
- Memory after collection: 9510.7 to 19985.5 KiB; drift 10474.9 KiB after the bench warm-up phase.
- Strict bench memory criterion (<256 KiB over the whole window): **False**. Drift during the last hour: **95.1 KiB**. The total variation is kept even when the last hour is more stable.
- Core at 30 AI: mean **0.723 ms**, P99 **0.995 ms**, raw maximum **3.125 ms** over 30,000 frames.
- Mean <0.3 ms: **False**. Maximum <1 ms: **False**.

The maximum is not filtered. This benchmark includes neither the real SDK nor the UI. The kinematic tests do not certify the physical driving.

Comparison with Beta 2.0.7: same load (track day, multi-class, weather), 30,000 frames measured after warm-up, independent VMs, no profiler, each version measured by its own bench on the same machine. Both benches enable the same JIT compiler cache as the app in the game (since Beta 1.40; the `compilateur JIT` log line confirms that CSP accepts it).

| AI | Mean Beta 2.0.7 / Beta 2.0.7.1 (ms) | P99 Beta 2.0.7 / Beta 2.0.7.1 (ms) | Raw peak Beta 2.0.7 / Beta 2.0.7.1 (ms) |
|---|---|---|---|
| 9 | 0.156 / 0.183 | 0.375 / 0.450 | 2.193 / 2.624 |
| 30 | 0.677 / 0.871 | 0.905 / 1.722 | 2.105 / 9.178 |
| 60 | 1.622 / 2.086 | 2.135 / 3.734 | 3.437 / 10.317 |

Run-to-run variability (10 to 40%) forbids turning these figures into a guaranteed FPS gain. The separate benchmark and the one after the soak have different VM histories and are shown separately.

Integration also covers wet/dry compounds, pit stops, compensation without rain tyres and the priority of native rain handling. The real cost of CSP calls, the driving and the GPU/CPU FPS remain to be observed in the game. The native counter of the diagnostics includes the adapters but not the drawing of the windows.

Open criteria: Physical tests in the game and real CSP cost; Core mean cost <0.3 ms; Core raw peak <1 ms; Total bench memory variation <256 KiB.

The exact source hashes and the structured results are in `RELEASE_STATUS.json`.
