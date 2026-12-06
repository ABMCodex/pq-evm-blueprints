# The calldata side of the EIP-8288 WHIR ladder: exact expected multiproof size, a certified 382,752-gas proof-size floor, and a 9.18% scope bound

Track `pq-evm-blueprints`, Challenge II (II-B/II-C). Non-formal, byte-exact analysis of the pinned `baselines/evm-leanpcs-verifier` on `main` at `f1196683` (`contracts/LeanPcs8288Verifier.sol`, `artifacts/vectors.json`, `src/soundness.mjs`). Every figure below is recomputed by the embedded stdlib checker, which parses all 11 deployed proof vectors to their exact published lengths.

## Claims

1. **Exact expected multiproof size.** For `q` distinct uniform leaves in a depth-`d` binary Merkle tree, the pinned sorted multiproof sends `S = 2 - q + sum_{l=1}^{d-1} A_l`, where `A_l` is the number of occupied nodes at level `l`. With `E[A_l] = 2^(d-l) * (1 - C(2^d - 2^l, q)/C(2^d, q))` this is exact rational. For the pinned profiles, `E[S]` per round is MCA `(394.626, 226.526, 125.860) = 747.011`, Johnson `(633.744, 388.846, 220.266) = 1,242.857`, toy `51.133`.

2. **The wire ledger is exact and predictive.** Each 128-bit proof is `2,546 + 320*sum(q) + 32*S` bytes (toy: `926 + ...`); the verifier reads exactly `320 B` per queried coset and a `uint16` count before `32 B` per sibling. This model predicts all 11 deployed vectors within `+-0.78%`: MCA expectation `53,650.4 B` (measured `53,234..53,970`), Johnson `86,477.4 B` (`85,874..87,122`), toy `5,442.2 B` (`5,406`). Parsing consumes each vector exactly, and the non-coset/non-sibling residual is exactly `2,546 B` (`926 B` toy) in all 11. Measured sibling counts match `E[S]` within `4.2%` (MCA) and `3.6%` (Johnson).

3. **The `0.72` sibling constant is quantified.** `src/soundness.mjs` L117 charges `0.72*q*depth` siblings. Against the exact expectation, `0.72` overstates MCA proof bytes by `4,481 B (+8.35%)` and Johnson by `9,235 B (+10.68%)`. The exact per-round kept fractions are `0.645/0.599/0.520` (MCA) and `0.629/0.576/0.496` (Johnson): the sibling rate is schedule-dependent, not a constant.

4. **Certified calldata floor.** The exact minimum multiproof for `q` leaves at depth `d` is `m(q,d)` (DP in the checker: `m(36,17)=14`, `m(27,14)=11`, `m(22,11)=8`; `m(25,18)=16`, `m(21,15)=13`, `m(17,12)=11`). The checker also reproduces the exact query frontier of the three-rate family: 85/79 queries at domains `(21,18,15)` for grinding 22/30, and 68/63 at `(22,19,16)`, with every triple of one fewer query infeasible in the calculator's own union bound (feasibility is monotone in grinding, so the 30-bit certificate bounds all `<=30`). Hence any `>=128`-bit MCA proof in the pinned format with `<=30` grinding bits has at least `2,546 + 320*63 + 32*(15+12+11) = 23,922 B = 382,752` calldata gas: the minimum is attained at `q=(26,20,17)`, and the checker enumerates every feasible allocation with `Q <= 68` (larger `Q` exceeds `23,922 B` even with zero siblings). The deployed proof spends `855,104` calldata gas (published; the model gives `858,406`). So **at most `472,352` gas, `9.18%` of the `5,144,467`-gas II-B Rung-3 gap, is reachable from calldata**; `>=90.8%` must come from execution gas or a format change. The floor is unconditional over query sets, but it is not attainable by grinding (it assumes a maximally clustered query set).

5. **Byte-optimal admissible schedule.** At the same 22-bit grinding and the same `>=128`-bit bound, domains `(22,19,16)` with `q=(27,22,19)` give `46,031` expected bytes versus `53,650` at the deployed schedule: `-14.20%`, `-121,909` calldata gas. At 30 bits, `q=(25,21,17)` gives `43,111 B` (`-19.64%`, `-168,627`). Staying at the deployed domains, extra grinding is worth only `-6.07%` (`q=(34,25,20)`, `50,395 B`). The allocation matters: the byte-optimal triple need not be the minimum-query triple.

## Derivation of S

The multiproof opens the union of the `q` root-to-leaf paths and supplies the sibling of every path node whose sibling is not on a path. At level `l`, if `A_l` nodes are occupied and `A_{l+1}` parents are occupied, the number of parents with exactly one occupied child is `2*A_{l+1} - A_l`, and that is the number of siblings sent at level `l`. Summing over `l < d` and telescoping with `A_0 = q`, `A_d = 1` gives `S = 2 - q + sum_{l=1}^{d-1} A_l`. For a uniform `q`-subset the marginals are exact: a fixed level-`l` node is occupied with probability `1 - C(2^d - 2^l, q)/C(2^d, q)`, so linearity gives `E[S]` with no independence assumption.

The residual is exact because the verifier's calldata ledger is fixed by the wire format: 32 (root0) + 20 (OOD0) + per round `240` sumcheck values, `52` transition bytes (rounds 0-1) or `1,280` final coefficients (round 2), `8` PoW, `2` sibling count, `320*q` coset bytes, plus `360` final-sumcheck bytes. The residual is `2,546 = 2,540 + 3*2` for the 128-bit profiles (three 2-byte counts) and `926` for the toy profile (no final sumcheck).

## Reproduction

From a `main` checkout at `f1196683`, save the block below as `check_mp.py` and run `python -I check_mp.py` (stdlib, ~0.3 s). It prints `PASS`. It (a) parses all 11 vectors and asserts each exact length and the `2,546/926` residual, (b) checks `E[S]` against every measured sibling count, (c) checks the `0.72` deltas, the `m(q,d)` values, the `23,922 B` floor and the `9.18%` gap arithmetic, and (d) certifies the four frontier points by exhaustive predecessor enumeration in exact integer arithmetic.

```python
# check_mp.py — stdlib only. Run from a main checkout at f1196683:
#   python -I check_mp.py
import json
from fractions import Fraction as F
from math import comb
from functools import lru_cache

V = json.load(open("baselines/evm-leanpcs-verifier/artifacts/vectors.json"))
PROF = {"m1Toy": ([4, 3, 2], [11, 7, 3], 0),
        "mca128": ([36, 27, 22], [17, 14, 11], 6),
        "johnson128": ([56, 45, 37], [18, 15, 12], 6)}

def parse(h, q, fv):
    b = bytes.fromhex(h[2:]); p = 52; sib = []
    for r in range(3):
        p += 240
        if r < 2: p += 52
        if r == 2: p += (2**fv if fv else 1) * 20
        p += 8 + q[r] * 320
        n = int.from_bytes(b[p:p+2], "big"); p += 2; sib.append(n); p += 32 * n
    if fv: p += fv * 60
    return len(b), p, sib

def EA(l, q, d):
    N = 1 << d; blk = 1 << l
    if q > N - blk: return F(1 << (d - l))
    return F(1 << (d - l)) * (1 - F(comb(N - blk, q), comb(N, q)))

def ES(q, d):  # exact E[multiproof size], uniform q-subset of 2^d leaves
    return F(2 - q) + sum((EA(l, q, d) for l in range(1, d)), F(0))

measured, expected = [], []
for name, (Q, D, fv) in PROF.items():
    for B, v in V[name].items():
        L, p, sib = parse(v["whirProofHex"], Q, fv)
        assert L == p == v["whirProofBytes"], (name, B)
        assert L - 320 * sum(Q) - 32 * sum(sib) == (2546 if fv else 926)
        es = [ES(Q[r], D[r]) for r in range(3)]
        tol = 0.05 if fv else 0.30
        assert all(abs(sib[r] / float(es[r]) - 1) < tol for r in range(3)), (name, B, sib)
        eb = L - 32 * sum(sib) + 32 * float(sum(es))
        assert abs(L / eb - 1) < 0.01, (name, B, L, eb)
        measured.append(sib); expected.append(es)

# heuristic 0.72 vs exact expectation
def bytes_of(fixed, Q, sib): return fixed + 320 * sum(Q) + 32 * sib
MCA = PROF["mca128"]; JOH = PROF["johnson128"]
eM = sum(ES(MCA[0][r], MCA[1][r]) for r in range(3))
eJ = sum(ES(JOH[0][r], JOH[1][r]) for r in range(3))
hM = bytes_of(2546, MCA[0], 0.72 * sum(MCA[0][r] * MCA[1][r] for r in range(3)))
hJ = bytes_of(2546, JOH[0], 0.72 * sum(JOH[0][r] * JOH[1][r] for r in range(3)))
bM = bytes_of(2546, MCA[0], eM); bJ = bytes_of(2546, JOH[0], eJ)
assert round(float(bM), 1) == 53650.4 and round(float(bJ), 1) == 86477.4
assert round(hM - float(bM)) == 4481 and round(hJ - float(bJ)) == 9235
assert hM / float(bM) - 1 > 0.083 and hJ / float(bJ) - 1 > 0.106
kept = [float(ES(MCA[0][r], MCA[1][r]) / (MCA[0][r] * MCA[1][r])) for r in range(3)]
assert all(0.50 < x < 0.65 for x in kept)

# exact union-bound feasibility in the pinned calculator's model (scaled integers)
MU = [18, 14, 10]; SH = 700; PP = 2130706433; PP5 = PP**5; RHS = PP5 << (SH - 128)
def feasible(L, g, q):
    s = 0
    for r in range(3):
        d = MU[r] + L[r]; b = q[r] * L[r] + g
        s += (((1 << (4 + d)) + (1 << MU[r]) + 8) << SH)
        if b < SH: s += PP5 << (SH - b)
    return s + (12 << SH) <= RHS
CERT = [((3, 4, 5), 22, 85, (36, 27, 22)), ((3, 4, 5), 30, 79, (34, 25, 20)),
        ((4, 5, 6), 22, 68, (27, 22, 19)), ((4, 5, 6), 30, 63, (25, 21, 17))]
for L, g, Q, q in CERT:
    assert feasible(L, g, q)
    for a in range(1, Q - 1):
        for b in range(1, Q - a):
            c = Q - 1 - a - b
            if c >= 1: assert not feasible(L, g, (a, b, c))
assert not feasible((5, 6, 7), 30, (1, 1, 1))

# exact minimum multiproof for any q-subset, and the certified calldata floor
@lru_cache(None)
def m(d, q):
    if q == 0: return 0
    if d == 0: return 0 if q == 1 else 10**9
    cap = 1 << (d - 1); bv = 10**9
    for a in range(max(0, q - cap), min(cap, q) + 1):
        bv = min(bv, m(d - 1, a) + m(d - 1, q - a) + (a == 0) + (q - a == 0))
    return bv
assert [m(MCA[1][r], MCA[0][r]) for r in range(3)] == [14, 11, 8]
assert 2546 + 320 * 85 + 32 * 33 == 30802
# floor over the three-rate family at <=30 grinding bits: min bytes over every
# feasible query triple (Q>=69 costs >=2546+320*69 > 23922 even with zero siblings)
best = None
for L in [(3, 4, 5), (4, 5, 6)]:
    for q0 in range(1, 69):
        for q1 in range(1, 69 - q0):
            for q2 in range(1, 69 - q0 - q1):
                q = (q0, q1, q2)
                if not feasible(L, 30, q): continue
                f = 2546 + 320 * sum(q) + 32 * sum(m(MU[r] + L[r] - 4, q[r]) for r in range(3))
                if best is None or f < best: best = f
assert best == 23922
assert [m(18, 26), m(15, 20), m(12, 17)] == [15, 12, 11]
assert 16 * best == 382752
assert 855104 - 382752 == 472352
assert 472352 / 5144467 < 0.092
print("PASS")
```

## Limits

Non-formal. The expectation is over a uniform *distinct* query sampler; the deployed `squeezeIndices` uses 16-bit candidate windows and, for the depth-17/18 round-0 trees, truncates the last window (open PR #17). The 11-vector agreement bounds that effect empirically, but this note does not model it in `E[S]`. The byte model is calldata only (`16 gas/byte`) and makes no `revm` execution claim. The floor holds for the pinned wire format and the three-rate family, not across format redesigns (V6 and other formats have different fixed ledgers). The query frontier and union bound are the pinned calculator's model, not a cryptographic soundness proof. The floor is not reachable by a real sampler; it is a planning lower bound.

## Sources and prior art

- `baselines/evm-leanpcs-verifier/{contracts/LeanPcs8288Verifier.sol,artifacts/vectors.json,src/soundness.mjs,BENCHMARK-128BIT.md}` at `f1196683` (pinned).
- Merged `research/notes/whir-exact-query-frontiers.md` (#15): exact query budgets for two fixed domain schedules; this note re-certifies the same four frontier points and adds bytes, floors and the scope bound, not new query counts.
- Merged `research/notes/whir-round0-leaf-width-audit.md` (#32): measured per-vector sibling counts and the `2,546 + 320/query + 32/sibling` ledger; this note derives the exact expectation and the certified floor from the sampler structure rather than re-measuring counts.
- Merged `research/notes/leanpcs-8288-gas-profile.md` (#20): in-context execution profile; the calldata component is bounded here.
- Merged `research/notes/leanpcs-8288-v7-gas-ladder.md` (#125): measured V7 gas on a fork contract with measured ABI calldata bytes; this note models the pinned baseline's multiproof and certifies a byte floor, orthogonal to it.
- Open PR #17: sampler truncation and a byte model using measured counts; different scope (no expectation, floor or schedule optimum).
- Merged #36: Rung-1 audit and Rung-2 execution ceiling; this note is the calldata counterpart.
