# DAS.ReedSolomonSamplingSound is not >=128-bit per sampler: exact hypergeometric withholding frontier for 128-column rate-1/2 PeerDAS

Original note/checker: Apache-2.0. Upstream specifications are attributed, not claimed as our work.

## Result and scope

The blueprint node `DAS.ReedSolomonSamplingSound`
(`blueprints/peerdas-leanda-blobs.blueprint.json`, status `pending`) states as
its goal "proving >= 128-bit availability soundness against adversarial column
withholding" for the 128-column rate-1/2 PeerDAS layout. This note pins down
what that sentence can and cannot mean, with exact arithmetic, before anyone
formalizes it: **no single sampler drawing fewer than 64 distinct columns can
have 128-bit withholding-detection soundness, and the exact per-sampler
frontier is far below 128 bits at every realistic sample size. The 128-bit
figure is only attainable as an aggregate over many independent samplers, or
deterministically at sample size 64.** Any Lean statement of
`peerdas_sampling_sound` must therefore quantify over an explicit sampler
population and independence assumption, or it is false as stated.

Parameters are pinned, not stipulated:

- EIP-8479 draft at `ethereum/EIPs` PR #12604 head
  `6884a13b7afebc2fab68d6354964f06df53b80f4`: `NUMBER_OF_COLUMNS = 128`,
  `BLOB_BYTES = 262144`, `CELL_BYTES = 2048`, rate-1/2 Reed-Solomon blob
  (first half systematic), reconstruction from at least
  `NUMBER_OF_COLUMNS // 2 = 64` cells, `LEANDA_SCHEME = 0x12`. The EIP
  explicitly does not change custody assignments, sampling, or recovery
  thresholds.
- `EthLib.Consensus.DataAvailability.Sampling` at the blueprint pin
  `212d502f4cdecf59985e427a7c31e5a623be5416`: a node samples
  `max(SAMPLES_PER_SLOT, custodyGroupCount)` custody groups and sampling
  succeeds when it obtains every column of the sampled groups. The module
  fixes no numeric sample size, so this note treats the number `s` of
  distinct sampled columns as the variable and reports the whole frontier.

Note a version drift the formalization must resolve first: the blueprint and
README describe variable-size 2-512 KiB blobs and a `0x11` LEANSTARK scheme,
while the pinned EIP-8479 head above specifies fixed 262144-byte blobs and
`LEANDA_SCHEME = 0x12`. The sampling arithmetic below depends only on
128 columns and rate 1/2, which both versions agree on, but a Lean statement
must pin one version.

## Exact model

A blob is unrecoverable exactly when at least 65 of its 128 columns are
withheld (fewer than 64 available). The adversary's best strategy against a
sampler is to withhold exactly 65, leaving `a = 63` available columns: any
larger withholding only shrinks the available set and lowers the miss
probability. A sampler drawing `s` distinct columns uniformly at random
misses the withholding (draws only available columns) with hypergeometric
probability

    P_miss(s) = C(63, s) / C(128, s),   1 <= s <= 63,
    P_miss(64) = 0   (pigeonhole: 64 distinct draws cannot fit in 63 columns).

Detection soundness in bits is `-log2 P_miss(s)`. The checker below computes
every value with exact rational arithmetic (`fractions.Fraction`); the bit
figures are decimal renderings of exact fractions, and the threshold
comparisons (is `P_miss(s)^m <= 2^-128`?) are decided by exact integer
cross-multiplication, never by floating point.

## Frontier

| s (distinct columns) | detection bits, one sampler | min independent samplers for 2^-128 aggregate |
|---:|---:|---:|
| 1 | 1.02 | 126 |
| 2 | 2.06 | 63 |
| 4 | 4.16 | 31 |
| 8 | 8.53 | 16 |
| 16 | 17.96 | 8 |
| 24 | 28.52 | 5 |
| 32 | 40.55 | 4 |
| 40 | 54.59 | 3 |
| 48 | 71.59 | 2 |
| 56 | 93.69 | 2 |
| 60 | 108.54 | 2 |
| 62 | 118.10 | 2 |
| 63 | 124.15 | 2 |
| 64 | deterministic (P_miss = 0) | 1 |

Three consequences, each exact:

1. **Per-sampler 128-bit is impossible below s = 64.** Even s = 63 (sampling
   half the blob minus one column) gives only 124.15 bits. The blueprint's
   ">= 128-bit availability soundness" cannot be a per-sampler statement at
   any sub-half sample size.
2. **Aggregate 128-bit needs explicit population size.** E.g. at s = 16
   columns per sampler, 7 independent samplers give 125.7 bits (not enough)
   and 8 give 143.7 bits. The required population is a load-bearing
   hypothesis: custody-group sampling in EthLib derives columns
   deterministically from node ID, so independence across samplers is an
   assumption about the node-ID distribution and adversary adaptivity, not a
   theorem of the sampling module.
3. **With-replacement sampling is strictly weaker** and sometimes the right
   model for repeated custody draws: miss probability `(63/128)^s`, e.g.
   16.36 bits at s = 16 instead of 17.96. A formal statement must say which
   model it uses; the two differ by more than a bit at moderate s.

## What a correct formal statement needs

For `PeerDasLeanDaSpecs.peerdas_sampling_sound` to be both true and useful,
it should state: the sample size `s`, distinctness (without replacement),
the sampler count `m`, the independence/adaptivity assumption across
samplers, and the bound `P_miss <= (C(63,s)/C(128,s))^m` with the exact
frontier above as the quantitative content. Stated that way, the node is a
finite exact-arithmetic lemma plus a modeling assumption; stated as bare
">= 128-bit availability soundness", it is refuted by the s <= 63 rows.

## Reproduction and limits

Save the Python block below as `check_das_frontier.py` and run
`python3 check_das_frontier.py` (stdlib only, no network). It recomputes the
full s = 1..64 frontier with exact fractions, verifies monotonicity, the
s = 63 value, the exact aggregate thresholds, and the with-replacement
comparison, printing PASS lines.

Limits: this is a nonformal research note about the sampling layer only. It
does not prove Reed-Solomon reconstruction correctness, Merkle column
authentication (open PR #13), custody-group assignment uniformity, network
propagation, or that real PeerDAS deployments sample uniformly; adversarial
node-ID grinding against deterministic custody assignment is out of scope and
would only weaken the aggregate figures. Hypergeometric sampling bounds are
standard probability; the increment claimed here is the exact pinned-parameter
frontier, the per-sampler impossibility at s <= 63, the aggregate population
thresholds, and the statement-repair guidance for the pending blueprint node.
Inspected open PRs on this track (#28, #27, #26, #25, #21, #18, #17, #13, #8,
#6) concern other nodes; #13 is column-opening soundness and explicitly not a
quantitative sampling bound. This search does not establish global novelty.

Sources:

- EIP-8479 draft, `ethereum/EIPs` PR #12604 head
  `6884a13b7afebc2fab68d6354964f06df53b80f4`, `EIPS/eip-8479.md`
  (128 columns, rate-1/2, 64-cell reconstruction, custody/sampling unchanged).
- `ethereum/EthLib@212d502f4cdecf59985e427a7c31e5a623be5416`,
  `EthLib/Consensus/DataAvailability/Sampling.lean` (sampling size definition).
- `blueprints/peerdas-leanda-blobs.blueprint.json` in this repository
  (node `DAS.ReedSolomonSamplingSound`, pending, ">= 128-bit" statement).

```python
"""Exact hypergeometric withholding frontier for 128-column rate-1/2 PeerDAS.

Stdlib only. All threshold decisions use exact integer arithmetic.
"""
from fractions import Fraction
from math import comb, log2

N, K = 128, 64          # columns, reconstruction threshold (EIP-8479 head pin)
A = N - (N - K + 1)     # available columns under minimal unrecoverable withholding = 63
assert A == 63

def p_miss(s):
    """Exact miss probability, s distinct uniform columns, worst-case withholding."""
    if s > A:
        return Fraction(0)
    return Fraction(comb(A, s), comb(N, s))

def bits(p):
    return -log2(float(p)) if p > 0 else float("inf")

# Full frontier + monotonicity
prev = None
for s in range(1, 65):
    p = p_miss(s)
    if prev is not None:
        assert p < prev, f"not strictly decreasing at s={s}"
    prev = p
print("PASS frontier s=1..64 strictly decreasing, P_miss(64)=0")

# Headline exact values (bit renderings of exact fractions)
expected = {8: 8.5281, 16: 17.9588, 32: 40.5527, 63: 124.1491}
for s, b in expected.items():
    got = bits(p_miss(s))
    assert abs(got - b) < 1e-3, (s, got, b)
    print(f"PASS s={s} detection bits {got:.4f}")

# Per-sampler 128-bit impossible for s<=63: exact check P_miss(63) > 2^-128
assert p_miss(63) > Fraction(1, 2**128)
print("PASS per-sampler <128 bits for all s<=63 (exact)")

# Aggregate thresholds: min independent samplers m with P_miss(s)^m <= 2^-128
def min_samplers(s):
    p = p_miss(s)
    if p == 0:
        return 1
    m = 1
    while p**m > Fraction(1, 2**128):
        m += 1
    return m

for s, m in [(8, 16), (16, 8), (24, 5), (32, 4), (48, 2), (63, 2), (64, 1)]:
    assert min_samplers(s) == m, (s, min_samplers(s), m)
    print(f"PASS s={s} needs {m} independent samplers for 2^-128 aggregate")

# s=16 boundary: 7 samplers not enough, 8 enough (exact)
assert p_miss(16)**7 > Fraction(1, 2**128) >= p_miss(16)**8
print("PASS s=16: 7 samplers insufficient, 8 sufficient (exact)")

# With-replacement model is strictly weaker
for s in (8, 16, 32):
    assert Fraction(A, N)**s > p_miss(s)
print("PASS with-replacement miss probability strictly larger")
print("ALL PASS")
```
