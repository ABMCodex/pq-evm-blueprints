# LeanPCS-8288 verifier gas profile: hotspots, one verified micro-improvement, and the tested floor

Track `pq-evm-blueprints`, Challenge II gas ladder. Baseline `LeanPcs8288Verifier.sol` at `20d4440` (solc 0.8.37, via-ir, runs 3000, Osaka); vectors: published `vectors.json` (`B = 256`). Harness: https://github.com/pobblyboo/leanpcs-8288-gas-profile-bench (see its README).

## Claim

1. **Frame gas reproduces the published TOTAL, not the published exec.** Artifact: MCA total `6,644,467` (exec `5,789,363` + calldata `855,104`); Johnson `10,759,524` (`9,364,772` + `1,394,752`). Byte-identical build (except the 43-byte metadata trailer; 9,520 B) measures frame **`6,651,090` (MCA)** / **`10,760,318` (Johnson)** — within `+0.10%` / `+0.01%` of the published totals (`+0.11%` / `-0.01%` on B=1). The gap to the published exec (`861,727` / `1,395,546`) equals the published calldata component to `6,623` / `794` gas: the published exec is a derived figure (total minus calldata), not a directly measured frame. This note claims **frame-level figures and deltas** against the published total. Controls (§1) rule out call overhead, a per-byte call charge, and entrypoint effects; the exact boundary behind the published exec is undocumented, so the note does **not** claim the published accounting is wrong.
2. **First complete in-context gas profile** (§2): MCA `foldButterfly` 29.5%, `W_total` 24.1%, setup/sampling/round overhead 21.5%, multiproof 6.6%, `evalFinalPolyBase` 6.2%, `foldCoset4` misc 3.9%, `fpPow` 3.4%, `fpInvP` 2.8%, section-5 sumcheck 1.8%, leaf keccak 0.3%. Johnson same shape. Metered components + residual reconcile EXACTLY to the frame. Query totals already summed across rounds (MCA `85` / `1,275` butterflies; Johnson `138` / `2,070`).
3. **One verified micro-improvement: unroll `fpInvP`'s 24-squaring loop** (§3). In-context `fpInvP` `2,169` → `869`/call (gross `1,300`/call). Net, proofs still verifying: **MCA `45,333` (0.68%), Johnson `5,942` (0.05%)** — net far below gross: the unrolled code disturbs via-ir inlining/stack allocation in `foldCoset4`. Patch: `patches/fpInvP-unroll.patch` in the harness repo.
4. **Further micro-optimizations fail or hurt** (§5, all measured): `foldButterfly` k-loop unroll **cannot compile** (Yul "stack too deep", 3 slots over); `evalFinalPolyBase` Horner ×4 **costs `+68,837`** (MCA); memory-spilled `fp5Mul` **slower** (`1,636` vs `1,293`/call); Karatsuba `fp5Mul` a wash (`≈210` vs `≈205`); batch inversion assessed, not attempted (max gross 2.8%, two-pass restructure).
5. **Headroom of the strategies tested here is ~1% combined; none approaches Rung 1** (§6). Rung 1 (`≤4.5M` total) needs a `32%` frame cut; the best tested micro-optimization saves `0.68%`. NO claim about untested strategies (fewer queries, different folding/verification) — out of scope.

## Sources

- `contracts/LeanPcs8288Verifier.sol` at `20d4440` (measured contract).
- `artifacts/leanpcs-8288-128bit.evm-artifact.v1.json` (totals/exec/calldata above; runtime `9,520` B; per-B figures in `glamsterdamBenchmarks`).
- `artifacts/vectors.json` (B=256: MCA `53,298` B, Johnson `86,994` B; B=1: `53,554` / `86,578` B); `BENCHMARK-128BIT.md`, `README.md` (ladder; hotspots).
- Prior work: pr-16, pr-15, pr-14. None publishes an in-context profile or measured micro-optimization delta.

## 1. Methodology, controls, and reproduction

Foundry `1.10.1`, solc `0.8.37`, `via_ir`, runs `3000`, `osaka`. Published `B = 256` vectors throughout (B=1 shape check).

**Harness.** Foundry project (harness repo); test contract reads a vector JSON, calls `verify8288BatchProfile(...)` in a `gasleft()` window, minus separately measured caller overhead (identical `sink(bytes)` no-op, same calldata): `85,948` (MCA) / `209,425` (Johnson). Deterministic; raw frames vary `±~2K` with caller memory layout, so deltas are reported within one contract.

**Bytecode check.** Build byte-identical to published `runtimeHex` except final 43 bytes (metadata trailer); `9,520` B both. Both B=256 vectors verify (`PASS`), as do B=1.

**Instrumentation.** Instrumented copy with `gas()` meters at `foldCoset4`, `fpPow`, `fpInvP`, `foldButterfly`, leaf-read, `verifyMultiproof`, final section (slots `0x7000`–`0x7120`), returned by `measureGas()`; `_verifyWhirCalldata` `pure` → `view` here only.

**Controls.** C1 Meter effect: instrumented frame exceeds baseline by `7,457` (MCA, `0.11%`) / `12,751` (Johnson, `0.12%`) — meters plus codegen disturbance, measured. C2 Call overhead: `sink` no-op, same calldata, `85,948` / `209,425` — far below the gap. Layout-matched zero-filled proof: `81,268` vs `85,948` real (`-5.4%`) — call cost is value-independent, ruling out a per-byte charge on the call. C3 Entrypoint: `verify8288Batch` raw `6,736,749` vs Profile `6,737,038` (`289` apart). C4 Reconciliation: metered + residual sum EXACTLY to frame (MCA `6,651,090`, Johnson `10,760,318`); residual = frame minus metered (§2). C5 Cross-check: standalone vs in-context — butterfly `1,486` vs `1,537` (`3.3%`); `fpInvP` `1,986` vs `2,169` (`8.4%`); `fpPow` (22-bit) `2,777` vs `2,690` (`3.2%`). C6 Published total: frame vs published total, all four vectors: `+0.10%`, `+0.11%`, `+0.01%`, `-0.01%`.

**Ablation is invalid here.** A dummy return fails: folded values are checked per query (round-2 check) and in the final sumcheck, so any dummy triggers an early `fail` and confounds component cost with skipped tail work (early runs gave absurd deltas); discarded.

**Fork check.** `"prague"` / `"cancun"` give byte-identical frame gas.

**Reproduce.** Clone the harness repo, `git submodule update --init`, `forge test` (25 tests, all pass; output in `traces/forge-test-full.txt`). Expect MCA execGas `6737038` (frame `6651090`), Johnson `10969743` (frame `10760318`).

**Self-check.** Save as `check.py`, run `python3 -I check.py` (stdlib only); prints `PASS`.

```python
# check.py
MCA=6651090;J=10760318
m={"b":1959675,"w":1600103,"u":1428672,"e":411576,"m":442441,"f":257125,"p":228653,"i":184365,"s":120630,"l":17850}
n={"b":3181590,"w":2432031,"u":2356219,"e":692196,"m":840751,"f":417450,"p":391149,"i":299322,"s":120630,"l":28980}
assert sum(m.values())==MCA and sum(n.values())==J
assert abs(m["b"]/1275-1537)<2 and abs(m["i"]/85-2169)<2
assert 2169-869==1300 and 45333/MCA<.007 and 5942/J<.0006
assert (MCA-5789363)-855104==6623 and (J-9364772)-1394752==794
assert abs((MCA-4500000)/MCA-.323)<.005
print("PASS")
```

## 2. The gas profile

MCA-128, B=256 (85 queries: 36+27+22; frame 6,651,090). Johnson-128, B=256 (138 queries: 56+45+37; frame 10,760,318).

| Component | MCA gas | MCA % | Johnson gas | Johnson % | Per unit |
|---|---|---|---|---|---|
| `foldButterfly` (1,275 / 2,070 calls) | 1,959,675 | 29.5% | 3,181,590 | 29.6% | 1,537/call |
| Final `W_total` (section 6) | 1,600,103 | 24.1% | 2,432,031 | 22.6% | — |
| Setup / sampling / round overhead | 1,428,672 | 21.5% | 2,356,219 | 21.9% | — |
| `evalFinalPolyBase` (× 64 iters) | 411,576 | 6.2% | 692,196 | 6.4% | 75.7 / 78.4 / iter |
| `verifyMultiproof` (3 calls) | 442,441 | 6.6% | 840,751 | 7.8% | 147,480 / 280,250 / call |
| `foldCoset4` misc | 257,125 | 3.9% | 417,450 | 3.9% | 3,025/call |
| `fpPow` | 228,653 | 3.4% | 391,149 | 3.6% | 2,690 / 2,834 / call |
| `fpInvP` | 184,365 | 2.8% | 299,322 | 2.8% | 2,169/call |
| Section-5 sumcheck | 120,630 | 1.8% | 120,630 | 1.1% | — |
| Leaf read + keccak (255 / 414 leaves) | 17,850 | 0.3% | 28,980 | 0.3% | 70/leaf |
| **Total (metered + residual)** | **6,651,090** | **100%** | **10,760,318** | **100%** | — |

Per-call costs near-identical across profiles; shape is driven by query counts. The 21.5–21.9% residual is header/transcript parsing, sampling, gamma updates, PoW check, round-2 loop overhead — mostly calldata reads and `keccak256`. Standalone benchmarks agree within ~3–8% (C5).

## 3. Implemented optimization: unroll `fpInvP`'s 24-squaring loop

`fpInvP` computes `x^(P-2)` (`P = 2130706433`); its tail is a 24-iteration squaring loop, replaced here with 24 straight-line `mulmod` statements — the only change apart from the contract name (plus one removed blank line). Published vectors still verify.

MCA B=256: frame `6,651,090` → `6,605,757` (saved `45,333`, 0.68%). Johnson B=256: `10,760,318` → `10,754,376` (saved `5,942`, 0.05%). MCA B=1: `6,648,267` → `6,603,561` (saved `44,706`, 0.67%).

In-context `fpInvP` `2,169` → `869`/call (gross `1,300`/call: MCA `110,500`, Johnson `179,400`). Net is far smaller: the unrolled code disturbs via-ir inlining/stack allocation in `foldCoset4` (MCA `65,167` eaten; Johnson `173,458`).

## 4. What the README's hotspots actually cost (in context)

1. **Round-0 folding / `foldButterfly` — 29.5%.** 15 butterflies per `foldCoset4` at `1,537`/call (5 `mulmod`s + schoolbook `fp5` `≈210` + extraction `~80` + `mstore`/`mload` `~60`).
2. **Final `W_total` (section 6) — 24.1%.** `~916` `fp5Mul` calls (`~1,300` each) in Horner evaluations.
3. **`fpPow` + `fpInvP` — 6.2% combined** (`2,690` / `2,169` per call). Eliminating both saves at most 6.3%.
4. **`evalFinalPolyBase` round-2 check — 6.2%.** 64-coefficient Horner per query (`75.7`/iter); see §5.
5. **Multiproof + leaf hashing — 6.9% combined.** `keccak256`-dominated, inherent to Merkle path length.

Hotspots #1–#2 change soundness parameters / proof format and were not attempted: they need a soundness argument and proof-format change.

## 5. Negative results (measured)

- **`foldButterfly` k-loop unroll — cannot compile.** Unrolling the 5-iteration limb loop fails (Yul "stack too deep, 3 slots over"): the final `fp5` multiply needs 19 variables live; the loop form is load-bearing.
- **`evalFinalPolyBase` Horner ×4 unroll — costs +68,837 gas (MCA).**
- **`fp5Mul` memory-spill variant — slower (1,636 vs 1,293 gas/call).** Spilling `c5–c8` costs more in `mstore`/`mload` than it saves.
- **Karatsuba for `fp5Mul` — a wash (not implemented).** Schoolbook `≈210` vs Karatsuba `≈205`; at `mul = 5` / `add = 3` it saves nothing.
- **Batch (Montgomery) inversion — assessed, not attempted.** Max saving is the whole `fpInvP` total (2.8%), for a two-pass restructure with ~27 KB staging; net uncertain.

## 6. Headroom and Rung 1 — only the strategies tested here

Rung 1 (`≤ 4,500,000` total) needs a `2,144,467` cut from the published total — a `32%` cut from this harness's frame gas. Best tested net saving: `0.68%` (MCA) / `0.05%` (Johnson); eliminating `fpPow` + `fpInvP` saves at most `6.3%`; `foldButterfly` (29.5%) and `W_total` (24.1%) resist the attempted unrolls (§5). No tested combination approaches `32%`. Untested levers — fewer queries (sounder bound), a different folding strategy, or a different verification approach — are out of scope; this note claims nothing about whether they can reach Rung 1.

## 7. Limitations

Non-formal; no soundness claim. The exact boundary behind the published exec is undocumented (their forge tests are not in the repo): the note reports the reconciliation (frame ≈ published total within `±0.12%`, four vectors), not a refutation; the small frame−total residual (`6,623` / `794` gas) is not fully explained — partly the Profile wrapper's event + `tstore` (`~2K`), the rest within layout variation. The 21.5% residual is not further decomposed. The `fpInvP` net is profile-dependent (0.68% / 0.05%). Only `B = 256` was profiled in full. The optimized contract is a harness artifact; the patch is for review, not a replacement verifier.

## Attribution

Harness, instrumentation, profile, micro-benchmarks, controls C1–C6, `fpInvP` unroll with whole-contract measurements, failed attempts, Karatsuba/batch-inversion assessments — all in the harness repo above; the note is this file. Drafting was AI-assisted; every claim was re-checked by re-running the harness.
