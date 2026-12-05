# Release measurements

Released version: Beta 2.0.7. All strict PDR criteria accepted: **no**, open points below. These results are not a guarantee of in-game FPS.

- Catalogue and checks: **1754/1754**, including the 78 PDR situations and the 10,000-step fuzz.
- Integration: **244 cases**, status True.
- Linter: 74 files, status True.
- Soak: 1,728,000 frames, 8 simulated hours, 40 AI, 0 errors.
- Memory after collection: 16825.8 to 19311.7 KiB; drift 2485.9 KiB after the bench warm-up phase.
- Strict bench memory criterion (<256 KiB over the whole window): **False**. Drift during the last hour: **43.4 KiB**. The total variation is kept even when the last hour is more stable.
- Core at 30 AI: mean **0.530 ms**, P99 **0.735 ms**, raw maximum **1.509 ms** over 30,000 frames.
- Mean <0.3 ms: **False**. Maximum <1 ms: **False**.

The maximum is not filtered. This benchmark includes neither the real SDK nor the UI. The kinematic tests do not certify the physical driving.

Comparison with Beta 2.0.6: same load (track day, multi-class, weather), 30,000 frames measured after warm-up, independent VMs, no profiler, each version measured by its own bench on the same machine. Both benches enable the same JIT compiler cache as the app in the game (since Beta 1.40; the `compilateur JIT` log line confirms that CSP accepts it).

| AI | Mean Beta 2.0.6 / Beta 2.0.7 (ms) | P99 Beta 2.0.6 / Beta 2.0.7 (ms) | Raw peak Beta 2.0.6 / Beta 2.0.7 (ms) |
|---|---|---|---|
| 9 | 0.118 / 0.156 | 0.417 / 0.375 | 2.237 / 2.193 |
| 30 | 0.523 / 0.677 | 0.834 / 0.905 | 1.812 / 2.105 |
| 60 | 1.351 / 1.622 | 2.084 / 2.135 | 12.093 / 3.437 |

Run-to-run variability (10 to 40%) forbids turning these figures into a guaranteed FPS gain. The separate benchmark and the one after the soak have different VM histories and are shown separately.

Integration also covers wet/dry compounds, pit stops, compensation without rain tyres and the priority of native rain handling. The real cost of CSP calls, the driving and the GPU/CPU FPS remain to be observed in the game. The native counter of the diagnostics includes the adapters but not the drawing of the windows.

Open criteria: Physical tests in the game and real CSP cost; Core mean cost <0.3 ms; Core raw peak <1 ms; Total bench memory variation <256 KiB.

The exact source hashes and the structured results are in `RELEASE_STATUS.json`.
