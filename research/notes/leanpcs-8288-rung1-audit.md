# Audit of PR #26 (LeanPCS-8288 Rung 1): independent reproduction, corrections, and Rung-2 gap analysis

Track `pq-evm-blueprints`, Challenge II gas ladder. Subject: PR #26 by kturoh
(Rung 1, ~4,468,109 gas, B\* 179 at 128.13 bits) and branch `rung1-opt`
(https://github.com/kturoh/pq-evm-blueprints, one commit `e799bbd`, one file:
`baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol`, +205/-62 vs `20d4440`).

Method: independent reproduction on pinned commit `20d4440` (solc 0.8.37, via-ir, runs 3000, Osaka). Exec gas is a **root-frame** value: runtime placed with
`anvil_setCode`, `exec = eth_estimateGas - 21,000 - calldata cost` (16/nonzero, 4/zero
byte). Cross-checked by `debug_traceCall`: root `gasUsed` equals the estimate exactly.
All proofs verify.

## Claim


1. **Baseline reproduced exactly.** MCA exec per B: 1: `5,771,229`; 32: `5,769,808`;
   64: `5,765,010`; 128: `5,770,353`; 256: `5,779,031` — identical to #26 on all five.
   MCA B=256 total `6,634,135`, B\* 266, 128.22 bits MCA (pinned `soundness.mjs`).
   Johnson B=256 exec `9,351,266` vs #26's `9,351,295` (-29 gas); B\* 430.
2. **Hotspots (3)+(4) confirmed; absolute numbers corrected -168.** Combined saving
   exactly `379,545` (272,275 + 107,270), measured on a (3)+(4)-only build: MCA
   `5,399,486` (not `5,399,654`), Johnson `8,721,094` (not `8,721,270`). Proofs verify.
   The -168 is a baseline error in #26 (section 5); the savings are exact.
3. **V5 kernel confirmed, saving exact.** Johnson on the committed branch:
   `7,947,576` vs #26's `7,947,752` (-176, 0.002%), proof verifies. V5 saving is
   `8,721,094 - 7,947,576 = 773,518` — **exactly** #26's claimed -773,518. On MCA
   (pre-M2 build) V5 saves `485,478` (predicted 485,541).
4. **M2 soundness confirmed via the pinned model.** M2 (domains 22,19,16; queries
   25,21,17; powBits 30): MCA **128.13 bits** — exact match. Also reproduced:
   MCA-128 128.22, Johnson-128 128.61, Johnson g30 128.07, Johnson g22-min 128.09.
   The 25+21 question is resolved: only rounds 0 and 1 call `evalPowKernelBase`;
   round 2 uses `evalFinalPolyBase`, so V5 correctly uses q0+q1 = 25+21.
5. **Rung 1 met analytically, margin corrected to ~32,059.** #26's `check.py` prints
   PASS. Applying the -168 correction: M2 exec `~4,127,096`, after V5 `~3,776,165`,
   total `~4,467,941`, B\* 179, margin `~32,059` (vs #26's 31,891). Verdict unchanged.
6. **Two corrections to #26 (both favourable).** (a) The source-compiled baseline is
   `5,779,031`, identical to the artifact — not `5,779,199`. The runtimes differ only
   in the metadata hash, which is never executed. The "+139" and the +168 do not
   exist; every absolute number in #26's (3)/(4) chain is +168 too high. (b) The
   ~10.3k artifact gap is a **fork difference** (artifact labelled `fork: glamsterdam`),
   not "harness accounting" as #26 section 1 hypothesizes.
7. **The committed branch's MCA path cannot be end-to-end verified.** profileId=1 is
   now M2 (pow 30); the old MCA proof correctly reverts `0x8288000b`, as #26 notes.
   No M2 proof exists. The (3)+(4) MCA figure was verified on a pre-M2 intermediate
   build, not the committed branch. The Johnson path (profileId=2) verifies end-to-end.
8. **Rung 2: no feasible path from the current levers.** Gap from the corrected M2
   total (`~4,467,941`) to Rung 2 (<= 3,000,000) is `~1,467,941`. Ceilings (section 6):
   powBits to 40 saves ~120-350k; to 48 saves ~220-640k; to 64 saves ~420k-1.2M but
   needs 2^64 PoW grinding (prover-infeasible). Micro-optimization: ~200-400k.
   Combined realistic ceiling ~350-780k, leaving ~690k-1.12M unclosed.
## Sources


- `contracts/LeanPcs8288Verifier.sol` at `20d4440`; `artifacts/leanpcs-8288-128bit.evm-artifact.v1.json`
  (fork glamsterdam, solc-0.8.37-via-ir-runs3000-osaka, runtime 9,520 B); `vectors.json`;
  `BENCHMARK-128BIT.md`, `README.md` (ladder; hotspots).
- PR #26 (audited note + branch `rung1-opt`; #26 says "two commits", the branch has one).
- Prior work: pr-15 (300); pr-16 (300); pr-14 (560, formal — proof target changed, so
  pr-14 does not cover the optimized verifier); pr-20 (300); pr-2 (700); pr-7 (500);
  PR #24; PR #21; PR #17 (`2546+320Q+32S`). No competing audit of #26 exists among the
  17 records (`pnp list`, live); #26 is still open, not yet credited.
## 1. Baseline reproduction



Anvil `--hardfork osaka`. Runtime via `anvil_setCode`. `exec = eth_estimateGas - 21,000
- calldataCost`. `debug_traceCall` root `gasUsed` equals the estimate exactly.

| vector | exec measured | #26 claim | delta | verifies |
|---|---|---|---|---|
| MCA B=1 | 5,771,229 | 5,771,229 | 0 | true |
| MCA B=32 | 5,769,808 | 5,769,808 | 0 | true |
| MCA B=64 | 5,765,010 | 5,765,010 | 0 | true |
| MCA B=128 | 5,770,353 | 5,770,353 | 0 | true |
| MCA B=256 | 5,779,031 | 5,779,031 | 0 | true |
| Johnson B=256 | 9,351,266 | 9,351,295 | -29 | true |

Johnson B=1/32/64/128: 9,330,194 / 9,285,735 / 9,317,219 / 9,341,345, all verifying.
The -29 is the same "two methods agree to ~29 gas" #26 section 1 reports. Immaterial. Calldata: #26 prices
it at 16 gas/byte (ladder convention). Actual cost is lower (MCA B=256: 850,892 vs
855,104; Johnson B=256: 1,387,912 vs 1,394,752) because the proofs contain zero bytes
— #26's totals are conservative by a few thousand gas, a convention, not an error.

## 2. Optimization verification



| build | MCA B=256 | Johnson B=256 | verifies |
|---|---|---|---|
| baseline (artifact) | 5,779,031 | 9,351,266 | true |
| (3)+(4)-only, old MCA profile | 5,399,486 | 8,721,094 | true |
| all opts (incl. V5), old MCA profile | 4,914,008 | — | true |
| committed rung1-opt branch | reverts 0x8288000b | 7,947,576 | Johnson true |

(3)+(4) saving: MCA `5,779,031 - 5,399,486 = 379,545` = 272,275 + 107,270 — exactly
#26's deltas. Johnson (3)+(4) saving: `630,172` (#26 implied 630,025). The intermediate
builds revert only the M2 profile change (powShift 226->234, q 25/21/17 -> 36/27/22,
rate schedule restored) and, for the (3)+(4)-only build, the V5 dispatch. The `bitRev`
LUT, batch inversion, inlined `foldButterfly`, and V5 kernel are all confirmed
end-to-end (proofs verify, gas falls by the claimed amounts). No dangerous technique is
used; the V5 scratch (`0xc00..0xda0`) is documented and does not collide.
## 3. M2 profile: soundness and arithmetic



Soundness re-run with the pinned model (`node src/soundness.mjs`):

| profile | MCA bits | Johnson bits | meets |
|---|---|---|---|
| MCA-128 (21,18,15) q(36,27,22) g22 | 128.22 | 74.68 | MCA |
| Johnson-128 (22,19,16) q(56,45,37) g22 | 128.75 | 128.61 | both |
| M2 (22,19,16) q(25,21,17) g30 | 128.13 | 79.25 | MCA |

All match #26 exactly (also reproduced: Johnson g30 (50,41,34) 128.07, Johnson g22-min
(54,44,37) 128.09). M2 meets the ladder's >= 128.0-bit bar on the MCA bound, as the
baseline does (its Johnson bound is only 74.68). The 128.13 figure is a calculator-model
value (pr-16: model-conditional), not a proven bound.

Arithmetic: #26's `check.py` prints PASS. Corrected Rung 1 figures (applying -168):

| step | #26 | corrected |
|---|---|---|
| (3)+(4) MCA exec | 5,399,654 | 5,399,486 (measured) |
| M2 analytic exec (before V5) | ~4,127,264 | ~4,127,096 |
| M2 exec after V5 | ~3,776,333 | ~3,776,165 |
| M2 total | ~4,468,109 | ~4,467,941 |
| B\* | 179 | 179 |
| margin to 4,500,000 | ~31,891 | ~32,059 |

The M2 exec figure is analytic: derived from the measured (3)+(4) exec by query-count
scaling with a multiproof gas model (`1,419 + 136*sortSteps + 418*merges`, stated
validated to < 0.25%) and a 200-set Monte-Carlo of the index sets. The scratch script
is not in the repo, so this audit could not re-run it; it verifies the arithmetic, the
starting point, the soundness, and the V5 delta, and accepts the analytic scaling with
#26's stated ~+/-15k uncertainty. The corrected margin (~32,059) is ~2x that.
## 4. Hotspot (1) invalid — agreed



#26's hotspot (1) invalidity (all 576 round-0 leaf Fp5 values have nonzero limbs 1-4,
so 320 B -> 64 B cosets do not apply).

## 5. Corrections to #26 (detail)



(a) **Source-compiled baseline.** #26 section 2: "The source-compiled baseline is
`5,779,199` vs the artifact's `5,779,031` (+139, metadata hash only)." Measured here:
the source-compiled runtime (same pinned settings) gives MCA B=256 exec `5,779,031`
and Johnson `9,351,266` — identical to the artifact. The two runtimes differ only in
the final metadata hash (`a26469706673...`), which is never executed and costs no gas.
The +168 (and the prose +139) does not exist. Favourable direction: the true Rung 1
margin is ~32,059, not ~31,891.
(b) **Artifact offset.** The ~10.3k gap is a fork difference (glamsterdam vs Osaka),
not harness accounting (section 1).
(c) **Commit count.** #26 says "two commits, one file changed". The branch has one
commit (`e799bbd`); one file changed is correct.
(d) **Johnson B=256.** #26 reports 9,351,295; the root-frame figure is 9,351,266
(-29) — a reporting choice, not an error.

## 6. Rung-2 gap analysis



Rung 2 requires total <= 3,000,000 (B\* <= 120). Gap from the corrected M2 total
(`~4,467,941`): `~1,467,941` gas (33%). Ceilings per lever, from the pinned model and
measured per-query costs (~20k marginal to ~58k upper bound from the MCA->M2 transition):

**Lever A — higher powBits (fewer queries).** Minimum queries for >= 128 MCA bits at
domains (22,19,16):

| powBits | min queries | total | vs M2 (63) | est. gas saved |
|---|---|---|---|---|
| 30 (M2) | (25,21,17) | 63 | — | — |
| 36 | (24,19,16) | 59 | -4 | ~80-230k |
| 40 | (23,19,15) | 57 | -6 | ~120-350k |
| 64 | (17,14,11) | 42 | -21 | ~420k-1.2M |

powBits 40 is the realistic ceiling (2^40 grinding is heavy but feasible); 64 (2^64)
is prover-infeasible. Realistic ceiling from this lever: ~120-350k.

**Lever B — further micro-optimization.** The structural levers are spent. What remains
is Keccak hashing (fixed), multiproof verification, and fixed costs — not the dominant
share. Realistic ceiling: ~200-400k (optimistic).

**Lever C — smaller calldata.** Proof bytes scale with queries (`2546+320Q+32S`); Lever
A already captures most of it. A structurally smaller proof needs a different PCS.

**Combined realistic ceiling: ~350-780k, leaving ~690k-1.12M of the ~1,467,941 gap
unclosed.** Even the extreme (prover-infeasible) powBits 64 case closes at most ~1.2M.
**Conclusion: no concrete Rung-2 path exists from the current levers. A new structural
idea is required.** This extends pr-20's conclusion for Rung 1 to Rung 2.

## 7. Limitations



Non-formal. The Rung 1 total is analytic (corrected `~4,467,941`, B\* 179): no revm run
of a real M2 proof exists until a WHIR prover is built for this verifier's bespoke
transcript (custom Keccak transcript, custom PoW, 20-byte Fp5 limbs, custom multiproof
layout). The M2 analytic scaling was not re-run here (no scratch script in the repo).
Soundness (128.13 bits MCA) is a calculator-model value (pr-16: model-conditional), not
a proven bound. No formal Lean proof for the optimized verifier exists (pr-14's nodes
are the base; the proof target changed); the Lean proofs in pr-14/pr-2/pr-7 were cited,
not re-verified (no Lean toolchain here; out of scope). The corrected margin (~32,059)
is ~2x the ~+/-15k uncertainty. Only B=256 vectors were profiled in full. The Rung-2
ceilings are estimates, not measurements of a Rung-2 build.

**Self-check** (`python3 -I check.py`, stdlib only; prints `PASS`):

```python
assert 5779031 + 53444*16 == 6634135
assert (6634135 + 24999)//25000 == 266
assert 5779031 - 272275 == 5506756
assert 5506756 - 107270 == 5399486
assert 5399486 + 855104 == 6254590
assert 8721094 - 773518 == 7947576
assert 4127096 - (25*8904 + 21*6111) == 3776165
assert 3776165 + 43236*16 == 4467941
assert (4467941 + 24999)//25000 == 179
assert 4500000 - 4467941 == 32059
assert 56*8904 + 45*6111 == 773619
print("PASS")
```
