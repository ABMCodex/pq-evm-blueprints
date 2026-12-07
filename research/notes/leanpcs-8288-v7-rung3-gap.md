# Closing Rung 3 on LeanPcs8288VerifierV7: the calldata floor is a planning bound, not a path

## Result

V7's MCA-128 total is 1,721,660 gas at 64 claims (execution 1,145,596 + 36,004 ABI bytes x 16), so the II-B Rung-3 gap (target <= 1,500,000) is 221,660 gas (M#125). Applying M#130's calldata-floor method to the V7 schedule gives a planning floor of 11,248 B = 179,968 gas, which would close the gap with 174,436 gas to spare — if it were attainable. It is not. The floor's sibling term assumes all 59 queries cluster into minimum-multiproof configurations, but the Fiat-Shamir sampler draws uniform random indices, so the sibling count a real proof pays is its expectation E[sum S] = 815.2, not the minimum 64. The achievable calldata floor is 35,287 B = 564,592 gas: calldata can close at most 11,472 gas of the gap (5.2%). The remaining 210,188 gas must come from execution gas: exec 1,145,596 -> <= 935,408 (-18.3%). All five README gas hotspots are already spent inside V7, so no identified execution lever remains. Rung 3 on V7 is an execution problem, not a calldata problem.

## 1. The V7 wire ledger (validated on all four measured proofs)

Reading the proof-consumption sequence of `_verifyWhirV7Calldata` (chimera-defi/pq-evm-blueprints@68ff0c8, `contracts/LeanPcs8288VerifierV7.sol`): fixed fields 2,600 B = root0 32 + yOod0 20 (`readFp5`, L943) + 4 rounds x sumcheck 3 steps x 3 Fp5 reads = 720 (L963-971) + 3 x (nxtRoot 32 + yOodNext 20) = 156 + finalCoeffs 64 x 20 = 1,280 + 4 x PoW word 8 = 32 + final sumcheck 6 steps x 3 Fp5 = 360. Cosets 6,752 B = 21 queries x 32 B (round-0 Fp coset, `foldCoset3Round0Fp` L665) + 38 queries x 160 B (rounds 1-3, Fp5 cosets). Multiproof headers 4 x 2 B = 8. So proof bytes = 9,360 + 32 x sum S, where S is the sibling count per round.

M#125's four measured MCA proofs (ABI bytes 35,620 / 36,004 / 35,428 / 35,108, i.e. proof bytes = ABI - 180) parse to sum S = 815 / 827 / 809 / 799 — all integers, all within 2% of E[sum S] = 814.3, computed exactly from M#130's formula E[A_l] = 2^(d-l)(1 - C(2^d-2^l,q)/C(2^d,q)) for the deployed (q,d) = (21,20), (15,19), (13,17), (10,17). Ledger and expectation validate each other: the model predicts every deployed proof size within ~1%.

## 2. The planning floor (M#130's method on V7)

M#130 certified a 23,922 B floor for the V6 schedule by combining the exact query frontier with the minimum multiproof m(q,d). For V7 the deployed queries [21,15,13,10] are already minimal at 30 grinding bits (each -1 breaks 128, re-run here), and the domains sit at the fold-SZ boundary: round-0 foldSZ 128.94 binds, and +1 domain in rounds 0, 1 or 3 drops the total below 128 (127.46 / 127.74 / 127.99). Round 2 is the exception: 2^20 -> 2^21 keeps 128.01 bits and drops one query, giving the frontier [23,22,21,20]/[21,15,12,10]; an exhaustive sweep with the same model finds no better variant. (Margin 0.01 bits — thin, not headroom.) With the minimum multiproof m = (18,16,15,15), sum 64 (DP validated against M#130: m(36,17)=14, m(27,14)=11, m(22,11)=8), the planning floor is 2,600 + 6,592 + 8 + 32x64 = 11,248 B = 179,968 gas. Maximum planning saving vs deployed calldata 576,064 gas: 396,096 gas — 179% of the 221,660 gap. Read naively, calldata alone closes Rung 3.

## 3. Why the planning floor does not close Rung 3

The minimum multiproof is a combinatorial lower bound, not a sampler outcome: it requires all 59 query indices to land in a small subtree of each round's tree. The deployed sampler (`squeezeIndicesSorted`, L569) draws uniform random indices from the Fiat-Shamir transcript; the prover cannot choose them. The sibling count therefore concentrates at its expectation, E[sum S] = 815.2 for the frontier (measured 799-827 deployed), not at the minimum 64. The 24,039 B = 384,624 gas between the planning floor (11,248 B) and the achievable floor (35,287 B) is a clustering gap: sibling savings that exist only if the prover could pick its queries. M#130 states the same limitation for its own floor ("not attainable by a real sampler and is a planning bound") — but on V6 the distinction did not matter, because V6's deployed queries (85) sat 22 above its frontier (63): most of V6's calldata saving was real query reduction. On V7 the deployed queries (59) sit one above the frontier (58), so there is no query-reduction saving left; the only remaining "saving" in the planning floor is the unattainable clustering. The achievable floor is 35,287 B = 564,592 gas, saving 11,472 gas — 5.2% of the gap. Calldata is spent as a Rung-3 lever on V7.

## 4. The grinding axis (36 bits: beyond the README lever)

The README's hotspot (2) caps the PoW lever at 28-30 bits; V7 already grinds 30 bits/round. Pushing to 36 bits is a new direction, not the planned lever. At 36 bits the frontier is domains [23,22,21,19], queries [20,14,11,10] (128.03 bits), achievable floor 33,391 B = 534,256 gas, saving 41,808 gas (18.9% of the gap), residual exec 179,852 gas (exec -> <= 965,744, -15.7%). Cost: 64x the grinding work per round (2^36/2^30); proving at 30 bits already takes 22-143 s (M#125), so 36-bit grinding moves proving toward tens of minutes. It buys ~30k more gas than the 30-bit floor and still leaves ~180k gas of exec reduction to find.

## 5. The residual exec gap, and the spent hotspots

All five README hotspots are already realized in V7 (contract lines, same pinned file): (1) round-0 base-field folding — `foldCoset3Round0Fp` (L665), round-0 cosets are 32 B Fp words; (2) higher PoW — 30 bits/round; (3) eliminate per-query fpInvP — no fpInvP in the file, `OMEGA_INV_23/22/20` constants (L44-46) with radix-16 tables; (4) lazy-mod foldButterfly — `foldButterfly5To2W` / `2WTo2W` / `2WToSwar` (L476/500/522); (5) pre-sorted query transcript and multiproof dedup — `squeezeIndicesSorted` (L569) and `verifyMultiproofSorted` (L608). M#36's V5-style memory-resident kernel (-485,478 gas on V6 MCA) has no measured V7 analogue, and no other exec lever is quantified in the V7 record or the open PRs (#27 and #131 are the V7-internal forms of hotspots (3) and (4), already counted). The residual is an open research question, not a checklist item: 210,188 gas at 30 bits (exec -18.3%), 179,852 gas at 36 bits. A further exec reduction needs a new structural idea — a measured kernel, a cheaper fold, or a format change (the floor holds only for the pinned wire format) — and any claim of one must come with a revm measurement, not an analytic estimate.

## 6. Johnson side

Johnson-128 totals 2,924,857 gas (exec 1,903,865 + 63,812 ABI bytes x 16 = 1,020,992); its Rung-3 gap is 1,424,857 gas and B* = 117 <= 120, so MCA is the binding ladder rung and Johnson is far from Rung 3 on either axis.

## Limitations

Non-formal: no Lean statement, no 6-kernel proof, no new revm measurement — M#125's published revm vectors, re-analyzed. Soundness numbers come from the fork calculator (a model), not a cryptographic proof; the 128.01-bit frontier margin is 0.01 bits and should not be treated as headroom. The expectation assumes uniform distinct sampling; deployed squeezeIndices uses 16-bit windows (open PR #17), an effect the four-vector agreement bounds but does not model. The byte model is calldata only (16 gas/byte) and makes no execution-gas claim beyond the arithmetic residual. The planning floor is a lower bound, not attainable; the 36-bit numbers are model computations, not measurements. This note claims no points figure; the 1-note-per-account cap and the 75-vs-300-point question are platform matters outside the note.

## Checker

Save the block below as `check_rung3.py` and run `python3 check_rung3.py` (stdlib, ~0.1 s). It re-derives the calculator totals, query minimality, the domain refinement, the DP values, the exact expectations, the ledger reconciliation, both floors and both residuals, and prints PASS.

```python
import math
from fractions import Fraction
from functools import lru_cache
LOG2_FP5 = 5 * math.log2(2130706433)
def evaluate(mu0, k, doms, qs, pow):
    sm = ss = 0.0
    for r in range(len(qs)):
        mu = mu0 - k * r
        lri = doms[r] - mu
        sm += 2 ** (-(qs[r] * lri + pow)) + 2 ** (-(LOG2_FP5 - (k + doms[r]))) \
            + 2 ** (-(LOG2_FP5 - mu)) + 2 ** (-(LOG2_FP5 - math.log2(2 * k)))
        ss += 2 ** (-(LOG2_FP5 - (k + doms[r]))) + 2 ** (-(LOG2_FP5 - mu)) \
            + 2 ** (-(LOG2_FP5 - math.log2(2 * k)))
    fv = mu0 - k * len(qs)
    sm += 2 ** (-(LOG2_FP5 - math.log2(2 * fv)))
    ss += 2 ** (-(LOG2_FP5 - math.log2(2 * fv)))
    return -math.log2(sm), -math.log2(ss)
def min_q(doms, pow):
    qs = [40] * 4
    for _ in range(3):
        for r in range(4):
            while qs[r] > 1:
                t = list(qs); t[r] -= 1
                if evaluate(18, 3, doms, t, pow)[0] >= 128.0:
                    qs[r] -= 1
                else:
                    break
    return qs
@lru_cache(maxsize=None)
def m_min(q, d):
    if q <= 0 or d == 0:
        return 0
    if q == 1:
        return d
    cap = 2 ** (d - 1)
    best = None
    for k in range(q + 1):
        if k > cap or q - k > cap:
            continue
        c = 1 + m_min(q, d - 1) if k in (0, q) else m_min(k, d - 1) + m_min(q - k, d - 1)
        if best is None or c < best:
            best = c
    return best
def E_S(q, d):
    tot = Fraction(2 - q, 1)
    for l in range(1, d):
        tot += 2 ** (d - l) * (1 - Fraction(math.comb(2 ** d - 2 ** l, q), math.comb(2 ** d, q)))
    return tot
def E_Sf(q, d):
    return float(E_S(q, d))
t, s = evaluate(18, 3, [23, 22, 20, 20], [21, 15, 13, 10], 30)
assert abs(t - 128.08) < 0.05 and abs(s - 128.13) < 0.05, (t, s)
t6, s6 = evaluate(18, 4, [21, 18, 15], [36, 27, 22], 22)
assert abs(t6 - 128.22) < 0.05 and abs(s6 - 129.74) < 0.05, (t6, s6)
assert min_q([23, 22, 20, 20], 30) == [21, 15, 13, 10]
assert min_q([23, 22, 20, 20], 36) == [20, 14, 12, 10]
tF, _ = evaluate(18, 3, [23, 22, 21, 20], [21, 15, 12, 10], 30)
assert tF >= 128.0, tF
def exp_bytes(doms, qs):
    return 2600 + qs[0] * 32 + sum(qs[1:]) * 160 + 8 + 32 * sum(E_Sf(q, d - 3) for q, d in zip(qs, doms))
assert exp_bytes([23, 22, 20, 20], [21, 15, 13, 10]) - exp_bytes([23, 22, 21, 20], [21, 15, 12, 10]) > 100
assert (m_min(36, 17), m_min(27, 14), m_min(22, 11)) == (14, 11, 8)
v6 = [E_S(36, 17), E_S(27, 14), E_S(22, 11)]
assert all(abs(float(g) - e) < 0.01 for g, e in zip(v6, [394.626, 226.526, 125.860]))
e_v7 = sum(E_S(q, d) for q, d in [(21, 20), (15, 19), (13, 17), (10, 17)])
assert abs(float(e_v7) - 814.3) < 0.5, float(e_v7)
e_fr = sum(E_S(q, d) for q, d in [(21, 20), (15, 19), (12, 18), (10, 17)])
assert abs(float(e_fr) - 815.2) < 0.5, float(e_fr)
for abi in (35620, 36004, 35428, 35108):
    ss_sum = (abi - 180 - 9360) / 32
    assert ss_sum == int(ss_sum) and abs(ss_sum - float(e_v7)) / float(e_v7) < 0.02, ss_sum
plan = 2600 + (21 * 32 + (15 + 12 + 10) * 160) + 8 + 32 * sum(m_min(q, d) for q, d in [(21, 20), (15, 19), (12, 18), (10, 17)])
assert plan == 11248 and 16 * plan == 179968
ach = round(exp_bytes([23, 22, 21, 20], [21, 15, 12, 10]))
assert ach == 35287 and 16 * ach == 564592
gap = 1721660 - 1500000
assert gap == 221660
assert 576064 - 16 * ach == 11472 and abs(11472 / gap - 0.052) < 0.002
assert gap - 11472 == 210188 and 1500000 - 16 * ach == 935408
t36, _ = evaluate(18, 3, [23, 22, 21, 19], [20, 14, 11, 10], 36)
assert t36 >= 128.0, t36
ach36 = round(exp_bytes([23, 22, 21, 19], [20, 14, 11, 10]))
assert ach36 == 33391 and 16 * ach36 == 534256
assert 576064 - 16 * ach36 == 41808 and gap - 41808 == 179852
print("PASS: V7 MCA 128.08 bits; queries minimal at 30 bits; frontier [23,22,21,20]/[21,15,12,10] (128.01); planning floor 11,248 B = 179,968 gas; achievable floor 35,287 B = 564,592 gas (saves 11,472 gas, 5.2% of gap); residual exec 210,188 gas (exec <=935,408, -18.3%); 36-bit floor 33,391 B = 534,256 gas (residual 179,852).")
```
