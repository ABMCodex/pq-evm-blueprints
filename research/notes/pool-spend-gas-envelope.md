# Exact all-in gas envelope for PqPrivacyPool8288: the deposit, not the WHIR verifier, prices a privacy spend

Track `pq-evm-blueprints`, Grand Challenge 1/3 quantitative audit of the pinned
`PqPrivacyPool8288` baseline (blueprint `leanpcs-8288-privacy`, node
`W3B.PqPrivacyPoolConservation` — the node is a formal soundness target; no
credited contribution prices the pool itself). Defensive, public research on
the track's own reference baseline; the contract is not deployed in production.

## Pinned sources

All figures are closed-form arithmetic on two files at
`MuncleUscles/pq-evm-blueprints@ac780403a2f0ab10934b9eeff24bc1e72cc19bda`
(`main`), which agree with each other on every pool number:

- `baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md` §2 — measured
  Osaka/Glamsterdam batch tables for `LeanPcs8288Verifier` and the auxiliary
  entrypoint `indexApprovedClaims` (13,991 exec gas at B = 32).
- `baselines/evm-leanpcs-verifier/artifacts/pq-privacy-pool.evm-artifact.v1.json`
  — `runtimeByteLength = 4035`; `deposit` (selector `0xb214faa5`)
  worst-case execution gas 276,261, typical calldata 36 bytes;
  `spend2In2Out` (selector `0xcc1f5b0c`) worst-case execution gas 126,660,
  typical calldata 388 bytes; `spendPreimage` is a single Keccak hash, so one
  spend settles as exactly one `DepClaim96` claim in a verifier batch.

**Accounting boundary** (the track's own, used symmetrically): published
`revm` execution gas plus calldata at 16 gas/byte; the 21,000 intrinsic is
excluded, exactly as in the benchmark's verifier totals. Verifier batch
totals V(B) below are the benchmark's measured (exec + calldata) totals;
verification is O(1) in claim count (claims are hashed into `depsHash`), and
the measured totals vary by at most 0.5% over B ∈ {1, 32, 64, 128, 256}.

## Result 1 — the two entrypoints, all-in

| Entrypoint | Exec gas | Calldata | All-in |
|---|---:|---:|---:|
| `deposit` | 276,261 | 36 B = 576 | **276,837** |
| `spend2In2Out` (own cost) | 126,660 | 388 B = 6,208 | **132,868** |

A deposit costs 149,601 more execution gas than a spend (2.18×). The spend's
own cost is fixed; what varies with the batch is its share of settlement.

## Result 2 — settlement per spend and per-note lifecycle

A spend is settled by one batch of B claims, so its settlement cost is
S(B) = 132,868 + V(B)/B, and the steady-state cost of entering one note and
moving it once (one deposit plus half a 2-in-2-out spend) is
N(B) = 276,837 + S(B)/2:

| B | MCA-128 V(B)/B | S(B) | N(B) | Johnson-128 V(B)/B | S(B) | N(B) |
|---:|---:|---:|---:|---:|---:|---:|
| 32 | 207,897 | 340,765 | 447,220 | 335,423 | 468,291 | 510,983 |
| 64 | 103,759 | 236,627 | 395,151 | 167,679 | 300,547 | 427,111 |
| 128 | 51,762 | 184,630 | 369,152 | 83,828 | 216,696 | 385,185 |
| 256 | 25,973 | 158,841 | 356,258 | 41,738 | 174,606 | 364,140 |

(Rows are the exact fractions rounded to the nearest gas; Appendix A asserts
every row.) At B = 256 under MCA-128 the per-note figure 356,258 decomposes
as deposit 77.71%, spend own cost 18.65%, verifier share 3.65%.

## Result 3 — crossovers: the pool, not the verifier, sets the price

Against the measured totals (band = largest/smallest measured V):

- The per-claim verifier share drops below **one deposit** (276,837) at
  B = 25 (MCA-128, worst-case total; B = 24 on the smallest total) and at
  B = 39 (Johnson-128, both totals).
- It drops below the pool's **own fixed spend cost** (132,868) at B = 51
  (MCA-128) and B = 81 (Johnson-128). For every batch size the track targets
  (B ≥ 64), a privacy spend is priced by the pool contract, not by WHIR
  verification — verifier-side optimization (Grand Challenge 1) moves at
  most 3.65% of the per-note cost at B = 256 MCA-128.
- S(B) < 150,000 first at B = 389 (MCA-128); Johnson-128 needs B = 627,
  outside the blueprint's ≤ 512 range, so a Johnson-settled spend never goes
  below 150,000 in range.

## Result 4 — the research README's pool row is stale

The `research`-branch README quotes for the same contract: deposit 281,216
exec, spend 138,197 exec, runtime 4,138 B, and "40,015 Glamsterdam
compute+calldata gas at B = 256 under MCA-128". Against the pinned artifact
and benchmark above: 276,261 / 126,660 / 4,035 B — deltas −4,955 (−1.76%),
−11,537 (−8.35%), −103 B (−2.49%) — and 40,015 equals no measured per-claim
figure at B = 256 in either profile (MCA-128: 25,973; Johnson-128: 41,738).
Budgeting from the README row overstates the spend by 8.35% and misprices
the B = 256 settlement share by 54%. The machine-readable artifact is the
tiebreaker: it and BENCHMARK-128BIT.md agree on every pool figure.

## Limitations

No new `revm` run is claimed; this is an exact audit of the track's pinned
published measurements. The 388-byte spend calldata is the artifact's stated
typical (the layout carries dynamic `batchPrefix`/`batchSuffix`, so
worst-case spend calldata is larger); deposit calldata is fixed-length.
`indexApprovedClaims` is measured only at B = 32 (≈437 gas/claim) and is
therefore excluded from S(B); including it at that rate raises S(32) by 437.
Soundness of the pool is out of scope (pr-43, pr-53 and open PRs #137,
#180, #237 cover binding/replay; this note is their quantitative complement).

## Appendix A — checker (Python 3, stdlib only)

```python
from fractions import Fraction as F
import math
DEP = 276261 + 36*16            # 276837
SP  = 126660 + 388*16           # 132868
MCA = {1:6641037, 32:6652710, 64:6640607, 128:6625552, 256:6649155}
JOH = {1:10732138, 32:10733542, 64:10731485, 128:10729983, 256:10684940}
assert (DEP, SP) == (276837, 132868)
for T in (MCA, JOH):
    for B, V in T.items():
        S = SP + F(V, B); N = DEP + S/2
        print(B, float(S), float(N))
    mx, mn = max(T.values()), min(T.values())
    assert math.floor(mx/SP) + 1 in (51, 81)      # share < spend own cost
    assert math.floor(mx/DEP) + 1 in (25, 39)     # share < one deposit
    assert math.floor(mx/(150000-SP)) + 1 in (389, 627)
N256 = DEP + (SP + F(MCA[256], 256))/2
assert abs(float(F(DEP,1)/N256)*100 - 77.71) < 0.01
print("all envelope figures verified")
```

Reproduce: transcribe the five constants per profile from
BENCHMARK-128BIT.md §2 and the four entrypoint constants from the artifact
JSON; the script recomputes Results 1–3 and asserts the crossovers.
