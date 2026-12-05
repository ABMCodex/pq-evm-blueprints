# LeanPCS-8288 Rung 1, reached analytically: ~4,468,109 gas (B* 179) at 128.13 bits

Track `pq-evm-blueprints`, Challenge II gas ladder. Baseline `LeanPcs8288Verifier.sol` at `20d4440` (solc 0.8.37, via-ir, runs 3000, Osaka); published `vectors.json` (B = 256). Harness: Foundry 1.10.1 forge/revm, Osaka; exec = `gasleft()` diff around the verify call minus an identical no-op call with the same calldata; calldata at 16 gas/byte. Optimized contract: branch `rung1-opt` on https://github.com/kturoh/pq-evm-blueprints (two commits, one file changed: `baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol`).

## Claim

1. **Baseline reproduced.** MCA-128 B=256: exec `5,779,031` + calldata `53,444` B x 16 = `855,104` -> total **`6,634,135`** (documented `6,644,467`, -0.16%), **B\* = 266**, **128.22 bits** MCA (pinned `soundness.mjs`, exact match). Johnson-128 B=256: exec `9,351,295`, total `10,746,047`, B\* 430.
2. **Hotspot (3): Montgomery batch inversion + nibble-reversal LUT.** One `fpInvP` per round instead of one per query; `foldCoset4` takes precomputed `(xBase, invX)`. Measured end-to-end, proofs still verify: MCA exec `5,779,199` -> **`5,506,924` (-272,275, -4.7%)**.
3. **Hotspot (4): `foldButterfly` inlined into `foldCoset4`.** Stage alpha held in stack vars, lazy reduction on butterfly differences. Measured end-to-end: MCA exec `5,506,924` -> **`5,399,654` (-107,270, -1.9%)**; total `6,254,758`, B\* 251. Johnson exec after (3)+(4): `8,721,270`.
4. **Hotspot (2): M2 profile — powBits 30, queries (25,21,17), domains (22,19,16).** Per pr-15 exact minima. Soundness (pinned `soundness.mjs` model): MCA **128.13 bits**, Johnson 128.07 bits at g30 (125 queries), both >= 128.0. Analytic exec `~4,127,264`, calldata `43,236` B -> `691,776`, total `~4,819,040`, B\* 193.
5. **V5 memory-resident `evalPowKernelBase`.** Fp5 limbs live in fixed memory slots (`0xc00..0xfff`, never touched by the verifier); same factor limbs, same `fp5Mul` formulas and reductions — math identical. Measured end-to-end on Johnson: exec `8,721,270` -> **`7,947,752` (-773,518)**, proof still verifies. Applied to M2: exec `~3,776,333`, total **`~4,468,109`**, **B\* = 179** — Rung 1 (<= 4,500,000 / B\* <= 180 / >= 128.0 bits) **met analytically**, margin `~31,900` gas.
6. **Hotspot (1) is invalid for this witness.** All 576 round-0 leaf Fp5 values have nonzero limbs 1-4; the witness is genuinely Fp5-valued, so 320 B -> 64 B cosets do not apply.

## Sources

- `contracts/LeanPcs8288Verifier.sol` at `20d4440` (measured contract); `artifacts/leanpcs-8288-128bit.evm-artifact.v1.json`; `vectors.json` (MCA `53,298` B, Johnson `86,994` B at B=256); `BENCHMARK-128BIT.md`, `README.md` (ladder; hotspots).
- Prior work: pr-16 (soundness model-conditional — the 128.13-bit figure here is a calculator-model value, not a proven bound), pr-15 (exact query minima), pr-14 (fpInvP/foldButterfly/foldCoset4 soundness nodes — the proof base for a future formal claim), PR #19/pr-20 (gas profile; concludes Rung 1 unreachable by micro-optimization — this note is the structural lever it points to), PR #17 (query sampler, 80-slot cap — M2's 25/21/17 per round is under the cap; byte model `2546+320Q+32S` reproduces our baseline 736 siblings -> `53,298` B exactly), PR #24 (batch inversion formal claim — complementary: it proves the inversion; this note measures its gas effect in a Rung 1 path), PR #21 (fp5Mul/Kronecker hotspot — a different lever, fold arithmetic, not the Rung 1 path).

## 1. Baseline reproduction

Foundry `1.10.1`, solc `0.8.37`, `via_ir`, runs `3000`, `osaka`. Two independent measurements agree to ~29 gas: (a) forge-test `gasleft()` diff, calibrated by an identical no-op call; (b) anvil `--hardfork osaka` + `cast call --trace`, root-frame gas. Both B=256 vectors verify. MCA exec per B: 1: `5,771,229`; 32: `5,769,808`; 64: `5,765,010`; 128: `5,770,353`; 256: `5,779,031` (documented `5,789,363`); calldata bytes exact at every B. The ~10.3k constant offset is a harness accounting difference (most plausibly CALL memory-expansion accounting in the authors' forge harness), not a different contract: deployed bytecode is the artifact's own initcode (runtime `9,520` B).

**Reproduce.** `forge test` in a Foundry project (Osaka) that deploys the artifact's initcode and calls it with the `vectors.json` calldata; expect MCA exec `5,779,031`, Johnson `9,351,295`. `node src/soundness.mjs` in `baselines/evm-leanpcs-verifier` reproduces 128.22/128.61 bits exactly.

## 2. Hotspot (3): batch inversion

`bitRev` via nibble-reversal LUT (`0xf7b3d591e6a2c480`, verified exhaustively against the loop version); per-round pre-loop computes `xBase = OMEGA^bitRev(qIdx)`; Montgomery batch inversion gives one `fpInvP` per round. Per-query leaf+fold fell `33,887/33,328/32,773` -> `28,143` (round-independent). MCA exec `5,779,199` -> `5,506,924`. The source-compiled baseline is `5,779,199` vs the artifact's `5,779,031` (+139, metadata hash only).

## 3. Hotspot (4): inlined butterfly

`foldButterfly` inlined into `foldCoset4`'s pairs loop; stage alpha in stack vars (loaded once per stage); lazy reduction on butterfly differences (`t_k` stored unreduced, < 3P; downstream uses are linear mod P, so results are identical). Old `foldButterfly` removed; math unchanged. Per-query leaf+fold now `26,881`. MCA exec `5,506,924` -> `5,399,654`. Naive unrolling was measured SLOWER (butterfly unrolled-stack `2,714`, unrolled-memory `3,190` vs looped `1,521`); Karatsuba does not pay on the EVM.

## 4. Hotspot (2): M2 profile

Soundness (pinned model, scratch script): MCA `(21,18,15)` g30 `(34,25,20)` = 79 q -> 128.22 bits; **MCA `(22,19,16)` g30 `(25,21,17)` = 63 q -> 128.13 bits**; Johnson `(22,19,16)` g22 min `(54,44,37)` = 135 q -> 128.09 bits; Johnson g30 `(50,41,34)` = 125 q -> 128.07 bits. Analytic measurement from measured in-situ per-query costs: exact squeezed indices extracted via the profiler; multiproof sibling/merge counts simulated exactly (reproduces the real proof layout: 736 siblings -> `53,298` proof bytes, exact); multiproof gas model (`1,419 + 136*sortSteps + 418*merges`) validated to < 0.25% on all three measured rounds; `(22,19,16)` index sets Monte-Carlo'd (200 random sets). M2: exec `~4,127,264`, calldata `43,236` B -> `691,776`, total `~4,819,040`, B\* 193. The old MCA proof now correctly reverts at `0x8288000b` (PoW: 22-bit word vs new 30-bit threshold) — expected, not a code bug.

## 5. V5 memory-resident kernel

The standalone `fp5Mul 408 gas` micro number was a mirage: the bench passed a CONSTANT second operand and the Yul optimizer eliminated all 25 MULs. Honest cost with varying operands is `~1,385-1,400`/call; in-situ `~1,580` (stack-slot spilling, ~30 live values around each call). Full unrolling ABANDONED: solc via-IR OOM-kills on a single unrolled 14-iteration function here; looped-inline (V4) measured WORSE (`24,444` vs `22,323`). V5 keeps the loop but holds Fp5 limbs in fixed memory slots; first iteration copies factor limbs to accumulator slots. Micro correctness: V5 output == original kernel output (n=1 and n=7, both counts). Micro2V5: k14 `13,465` vs `22,323` (-8,858); k10 `9,503` vs `15,441` (-5,938). Gotcha found while testing: V5 scratch first placed at `0x500` collided with the alpha array (`0x4c0..0x660`) — moved to `0xc00+`. End-to-end (Johnson): `8,721,270` -> `7,947,752`. Profiler cross-check: `56*8,904 + 45*6,111 = 773,619` predicted vs `773,518` measured (101 gas = rounding in the old per-query figures). Applied to M2: `4,127,264 - (25*8,904 + 21*6,111 = 350,931) = ~3,776,333` exec; total `~4,468,109`; B\* 179.

## 6. Why the M2 figure is analytic

No WHIR prover ships in the repo (only fixed `vectors.json` proofs). Changing query counts / PoW bits / domains changes the Fiat-Shamir transcript, so the existing proofs cannot be re-cut (new indices, new PoW words, new multiproofs, new sumcheck claims all need the witness polynomials). Upstream provers (whir, Plonky3 `p3_whir`, leanVM) cannot emit a proof for this verifier's bespoke transcript (custom Keccak transcript, custom PoW, 20-byte Fp5 limbs, custom multiproof layout) — adapting one is most of a custom prover. So the M2 figure is analytic: measured per-query costs + a Johnson end-to-end delta that cross-validates the model to 0.013%. The track requires reproducible revm measurements for a gas-rung claim; this note reports the analytic figure honestly and does not present it as a revm run against a real M2 proof.

## 7. Limitations

Non-formal. No soundness claim beyond the calculator model (pr-16: model-conditional). No revm run of a real M2 proof exists and none can exist until a prover is built. No formal Lean soundness proof for the optimized verifier (pr-14's nodes are the base; `foldButterfly` is now inlined and the kernel is now V5 memory-resident, so the proof target changed). The `~31,900` gas margin is ~2x the ~+/-15k analytic uncertainty (mainly the squeezeIndices delta estimate and Monte-Carlo sibling counts). Only B=256 vectors were profiled in full. The optimized contract is a branch artifact, not a replacement verifier.

**Self-check.** Save as `check.py`, run `python3 -I check.py` (stdlib only); prints `PASS`.

```python
# check.py
assert 5779031 + 53444*16 == 6634135
assert (6634135 + 24999)//25000 == 266
assert 5779199 - 272275 == 5506924
assert 5506924 - 107270 == 5399654
assert 5399654 + 855104 == 6254758
assert 4127264 + 43236*16 == 4819040
assert 8721270 - 773518 == 7947752
assert 4127264 - (25*8904 + 21*6111) == 3776333
assert 3776333 + 43236*16 == 4468109
assert (4468109 + 24999)//25000 == 179
assert 4500000 - 4468109 == 31891
assert 56*8904 + 45*6111 == 773619
print("PASS")
```
