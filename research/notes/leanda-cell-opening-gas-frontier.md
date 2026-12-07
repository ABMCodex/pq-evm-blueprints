# Exact L1 gas frontier for EIP-8479 LeanDA cell and slice openings

Original note and checker: Apache-2.0.

## Summary

EIP-8479 (Post-Quantum PeerDAS / LeanDA) replaces KZG blob commitments with a
Keccak-256 Merkle commitment: a blob is split into `NUMBER_OF_COLUMNS = 128`
cells, leaf `i` is `keccak256(cell i)`, and the blob commitment is the binary
Merkle root over the 128 leaves (`MERKLE_DEPTH = 7`). The track blueprint
(`PeerDasLeanDaSpec.lean`, node `DAS.RollupPointOpeningBridge`) calls for an
L1 rollup blob-opening verifier built on this cell authentication path,
replacing the EIP-4844 `0x0a` point-evaluation precompile. No contribution
on this track has priced that opening. This note computes its exact L1
cost (calldata plus `KECCAK256` gas) at the pinned draft head and across
the blueprint's range:

1. **Pinned size (draft head `6884a13b`):** one cell opening is 2,272
   calldata bytes and **37,060 gas** (36,352 calldata + 708 hashing),
   against **53,072 gas** for the `0x0a` precompile on the same boundary
   (50,000 flat fee + 192 input bytes at 16 gas/byte) — 16,012 gas (30.2%)
   less, while authenticating 2,048 codeword bytes instead of one field
   element.
2. **Frontier over the blueprint's variable sizes** (blob `2^11 .. 2^19`
   bytes, 128 cells, depth 7): the single-cell total rises from 4,170 gas
   (2 KiB) to 70,212 gas (512 KiB) and crosses the precompile total exactly
   once. It is cheaper iff the cell is at most **3,037 bytes**, so among
   power-of-two sizes exactly one — **512 KiB (cell 4,096 bytes)** — is more
   expensive than the precompile it replaces; all sizes up to and including
   the pinned 256 KiB size are cheaper.
3. **Slice openings at the pinned size:** an aligned slice of `c` cells
   with a shared multiproof costs exactly `c * 2,048 + (7 - log2 c) * 32`
   calldata bytes and `2c - 1 + (7 - log2 c)` Keccak evaluations; e.g. the
   64-cell reconstruction-threshold slice costs 2,126,848 gas (saving
   exactly 244,992 against 64 individual openings), and opening all 128
   cells (full-blob root recomputation, 255 evaluations, 58,326 hash gas)
   costs 4,252,630 gas with the blob supplied as calldata.

Every figure was produced by an executable checker (Appendix A) that
implements the EIP's `compute_blob_merkle_root`, verifies all 128
single-cell openings and every aligned slice opening against a
deterministic test blob with real Keccak-256, and asserts instrumented
hash counts equal the closed-form formulas on every row.

## Construction and accounting boundary

**Pinned sources.**

- EIP-8479 draft, `ethereum/EIPs` PR #12604, head
  `6884a13b7afebc2fab68d6354964f06df53b80f4`: `NUMBER_OF_COLUMNS = 128`,
  `BLOB_BYTES = 262144` (rate 1/2),
  `CELL_BYTES = 2048`, `MERKLE_DEPTH = 7`; leaf `i = keccak256(cell i)`;
  root by repeated pairwise `keccak256(left || right)`
  (`compute_blob_merkle_root`).
- Track blueprint `PeerDasLeanDaSpec.lean`: `NUMBER_OF_COLUMNS = 128` and
  `ValidVariableBlobBytes`, blob byte length `2^k` for `11 <= k <= 19`. The
  sweep applies the EIP construction unchanged (128 cells, rate 1/2,
  depth 7) at each `2^k`; the draft head itself fixes `2^18`, so the
  512 KiB row is a blueprint-range result, not a draft-head result.
- EIP-4844 (Final): `POINT_EVALUATION_PRECOMPILE_GAS = 50000`, input
  exactly 192 bytes. Gas schedule (Glamsterdam; unchanged for these items
  on Osaka): calldata 16 gas/byte — this track's `BENCHMARK-128BIT.md`
  convention — and `KECCAK256` at 30 + 6 gas per 32-byte input word. A
  node hash (64-byte input) costs 42 gas; a cell hash costs
  `30 + 6 * ceil(cell_bytes / 32)`.

**Boundary.** Totals count calldata for the opening payload (cell bytes +
path bytes) plus all `KECCAK256` gas of verification. Excluded,
symmetrically: the 21,000 intrinsic gas, ABI word overhead, memory
expansion, and non-hash EVM overhead. The LeanDA totals are the exact
hash-and-calldata component — a floor for a full `revm` frame — while the
precompile's 50,000 is all-in (see "Scope and limits").

## Results

### Table 1 — Single-cell opening, all admissible blob sizes

Calldata gas = 16 × calldata bytes in both tables.

| Blob bytes | Cell bytes | Calldata bytes | Hash gas | **Total gas** | vs `0x0a` total (53,072) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 2,048 (2^11) | 16 | 240 | 330 | **4,170** | −48,902 |
| 4,096 (2^12) | 32 | 256 | 330 | **4,426** | −48,646 |
| 8,192 (2^13) | 64 | 288 | 336 | **4,944** | −48,128 |
| 16,384 (2^14) | 128 | 352 | 348 | **5,980** | −47,092 |
| 32,768 (2^15) | 256 | 480 | 372 | **8,052** | −45,020 |
| 65,536 (2^16) | 512 | 736 | 420 | **12,196** | −40,876 |
| 131,072 (2^17) | 1,024 | 1,248 | 516 | **20,484** | −32,588 |
| **262,144 (2^18, EIP head)** | **2,048** | **2,272** | **708** | **37,060** | **−16,012** |
| 524,288 (2^19) | 4,096 | 4,320 | 1,092 | **70,212** | **+17,140** |

At the pinned size the path is only 224 of the 2,272 calldata bytes
(7/71 ≈ 9.9%); the cell payload dominates, so the total is driven by the
price of the authenticated data, not proof overhead. Hashing is 708 of
37,060 gas (1.9%): one cell hash (414) plus seven node hashes (42 each).

**Crossover.** With cell size `c`, the total is
`T(c) = 16 * (c + 224) + (30 + 6 * ceil(c/32)) + 294`, strictly increasing.
Integer search gives `T(3037) = 53,070 <= 53,072 < T(3038) = 53,086`: the
opening is cheaper iff `c <= 3,037` bytes, i.e. iff the blob is at most
`3,037 * 128 = 388,736` bytes.

### Table 2 — Aligned slice openings at the pinned size (cell 2,048 bytes)

A slice of `c` aligned cells carries `(7 - log2 c)` shared path nodes for
`c < 128` (none for `c = 128`) and needs `c` cell hashes, `c - 1` in-slice
combining hashes, and `7 - log2 c` climbing hashes:

| Cells `c` | Calldata bytes | Hash gas (calls) | **Total gas** | Saving vs `c` single openings |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 2,272 | 708 (8) | **37,060** | 0 |
| 2 | 4,288 | 1,122 (9) | **69,730** | 4,390 |
| 4 | 8,352 | 1,992 (12) | **135,624** | 12,616 |
| 8 | 16,512 | 3,774 (19) | **267,966** | 28,514 |
| 16 | 32,864 | 7,380 (34) | **533,204** | 59,756 |
| 32 | 65,600 | 14,634 (65) | **1,064,234** | 121,686 |
| 64 | 131,104 | 29,184 (128) | **2,126,848** | 244,992 |
| 128 | 262,144 | 58,326 (255) | **4,252,630** | 491,050 |

The `c = 64` row is the reconstruction threshold of the rate-1/2 layout
(any 64 of 128 cells reconstruct the blob; see pr-29 for sampling):
authenticating a full reconstruction set costs 2,126,848 gas with the
cells as calldata. The `c = 128` row is full-blob root recomputation:
255 Keccak evaluations (128 leaf + 127 internal), 58,326 hash gas.

## Scope and limits

- **Different statements.** A LeanDA cell opening authenticates 2,048 bytes
  of the Reed–Solomon codeword against the blob commitment; the `0x0a`
  precompile proves one field-element evaluation of the blob polynomial.
  The comparison is the per-opening L1 price of each scheme's
  authentication primitive — what the settlement design must budget — not
  a claim the proofs are interchangeable. LeanDA additionally needs its
  STARK (EIP-8288 `LEANDA_SCHEME`) for the encoding relation; this note
  prices only the Merkle opening component.
- **Asymmetry of the boundary.** The precompile's 50,000 is all-in; the
  LeanDA totals exclude non-hash overhead, so a deployed verifier's frame
  will exceed them (pr-20 measured a ≈21.5% overhead share in a different
  verifier's frame on this track). The Table 1 classification is robust:
  a flat 25% overhead allowance changes no row's status (pinned size
  becomes 46,325, still below 53,072; 512 KiB is above regardless).
- **Out of scope.** Multi-blob batches; non-aligned multiproofs;
  blob-gas accounting; WHIR/STARK verification; formal soundness of
  the opening (pr-13 / PR #13 territory).

## Relation to prior work on this track

- **pr-29** (credited): exact hypergeometric withholding frontier for the
  same layout — sampling probability, no opening cost; it also flagged
  the blueprint-vs-draft drift relied on here.
- **pr-13** (expired) / **PR #13** (open): formal Keccak column-opening
  soundness/completeness — proofs, no gas accounting.
- **pr-20** (credited): measured gas profile of the `LeanPcs8288Verifier`
  WHIR verifier — different contract and proof system; cited only for
  boundary context.
- **pr-15 / pr-16** (credited): WHIR soundness-calculator audits — a
  different component (PCS openings, not DAS cell authentication).
- **PR #68** (open): an analytical gas sketch for batched sampled-cell
  verification with multi-proof pruning — generic in cell count/depth,
  no pinned totals, no precompile comparison; this note is exact at
  the pinned EIP-8479 size under a symmetric no-overhead boundary.

No credited work prices the EIP-8479 cell/slice opening exactly; that
accounting is the incremental contribution.

## Reproduction

Appendix A is the checker (Python 3, `eth_hash` for Keccak-256).
It builds a deterministic test blob per size, constructs the tree as
the EIP pseudocode does, verifies
every single-cell opening (all 128 indices, all nine sizes) and every
aligned slice opening (all start positions, `c ∈ {1,2,4,8,16,32,64,128}`),
and asserts instrumented counts equal the formulas. Running it prints
both tables and the crossover, ending with the pass line.

## Appendix A — checker

```python
#!/usr/bin/env python3
# Checker: EIP-8479 construction (PR #12604 head 6884a13b; 128 cells,
# leaf = keccak256(cell), depth-7 pairwise Keccak root). Gas: calldata
# 16/byte; KECCAK256 = 30 + 6/word. Comparator: 50,000 + 192*16 = 53,072.
import math
from eth_hash.auto import keccak
N, D, KZG = 128, 7, 50000 + 192 * 16
def kgas(n): return 30 + 6 * ((n + 31) // 32)
def blob(n):
    out, j = bytearray(), 0
    seed = b"leanda-cell-opening-gas-frontier/test-blob/v1"
    while len(out) < n:
        out += keccak(seed + j.to_bytes(8, "little")); j += 1
    return bytes(out[:n])
def levels(data, cb):
    lv = [[keccak(data[i * cb:(i + 1) * cb]) for i in range(N)]]
    while len(lv[-1]) > 1:
        row = lv[-1]
        lv.append([keccak(row[i] + row[i + 1]) for i in range(0, len(row), 2)])
    return lv
class M:
    def __init__(self): self.calls = 0; self.gas = 0
    def k(self, data):
        self.calls += 1; self.gas += kgas(len(data)); return keccak(data)
def climb(m, lv, node, idx, lvl):
    while lvl < D:
        sib = lv[lvl][idx ^ 1]
        node = m.k(node + sib) if idx % 2 == 0 else m.k(sib + node)
        idx //= 2; lvl += 1
    return node
for k in range(11, 20):
    bb, cb = 2 ** k, 2 ** k // N
    data = blob(bb); lv = levels(data, cb); root = lv[-1][0]
    cd = cb + D * 32; tot = cd * 16 + kgas(cb) + D * kgas(64)
    for i in range(N):
        m = M(); node = climb(m, lv, m.k(data[i * cb:(i + 1) * cb]), i, 0)
        assert node == root and m.gas == kgas(cb) + D * kgas(64) and m.calls == 8
    print("blob", bb, "cell", cb, "calldata", cd, "total", tot, "vs KZG", tot - KZG)
data = blob(262144); lv = levels(data, 2048); root = lv[-1][0]
for c in (1, 2, 4, 8, 16, 32, 64, 128):
    pn = 0 if c == N else D - int(math.log2(c))
    cd = c * 2048 + pn * 32; calls = c + (c - 1) + pn
    tot = cd * 16 + c * kgas(2048) + (calls - c) * kgas(64)
    for start in range(0, N, c):
        m = M()
        nodes = [m.k(data[(start + j) * 2048:(start + j + 1) * 2048]) for j in range(c)]
        while len(nodes) > 1:
            nodes = [m.k(nodes[i] + nodes[i + 1]) for i in range(0, len(nodes), 2)]
        node = climb(m, lv, nodes[0], start // c, int(math.log2(c)))
        assert node == root and m.calls == calls and m.gas == tot - cd * 16
    print("slice", c, "calldata", cd, "total", tot, "calls", calls)
c = 0
while 16 * (c + 1 + D * 32) + kgas(c + 1) + D * kgas(64) <= KZG: c += 1
print("crossover: max cell", c, "B (blob", c * N, "B) cheaper than", KZG)
print("All instrumented verifications passed; formulas == instrumented counts everywhere.")
```
