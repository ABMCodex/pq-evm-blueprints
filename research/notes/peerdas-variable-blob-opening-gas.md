# Exact L1 Cell-and-Merkle Opening Gas Envelope for Variable-Size PeerDAS Blocks

Original note and checker: Apache-2.0.

## Summary

Two prior notes establish the pieces of variable-size `EIP-8479` / `EIP-8521` PeerDAS accounting:

- **PR #57 (variable-blob feasibility):** For commitments `n` and units `u = sum t_i` with `t_i in {1, 2, 4, ..., 512}` (`1,024 * t_i` nominal bytes, `16 * t_i` bytes/cell across 128 columns) and blob-gas budget `B`, a pair `(n, u)` is feasible iff `n <= u <= 512*n`, `floor(u/512) + popcount(u mod 512) <= n`, and `4064*n + 1024*u <= B`. PR #57 excluded L1 cryptographic verification.
- **PR #81 (single-blob L1 opening frontier):** Under Glamsterdam calldata (`16` gas/byte) plus `KECCAK256` (`30 + 6 * ceil(bytes / 32)`), a single 256 KiB cell opening (`t=128`) costs `37,060` gas (`53,072` for `0x0a`), and an aligned 64-cell slice costs `2,126,848` gas, leaving mixed-size blocks and non-contiguous subsets unpriced.

Combining PR #57 feasibility with PR #81's L1 gas boundary and PR #33's `d = 16` sampler geometry yields an exact closed-form L1 opening gas identity for any nonempty queried column set `S <= {0..127}` of size `d = |S|` with minimal Merkle multiproof sibling count `sigma(S)`:

```text
G(t_1, ..., t_n; S) = 259*d*u + (554*sigma(S) + 72*d - 42)*n + 3*d*n_1
```

where `n_1 = #{i : t_i = 1}` counts minimum `16 B/cell` blobs. Maximizing `G` over all feasible multisets at PR #57's budgets `B = M * 135,136` (`M in {1, 6, 9, 14}`) reveals three structural phenomena:

1. **Word-rounding slack amplification (`n_1` effect):** Single-column opening (`d = 1, sigma = 7`) at `M = 1` peaks at **`108,932` gas** (`n=26, u=28, n_1=24`) — **2.94x** PR #81's single-blob `37,060` and **2.05x** `0x0a` (`53,072`). Spending leftover `2,848` blob-gas slack to double two `t=1` blobs adds `512` calldata gas with unchanged `36`-gas leaf hashing, beating `(26, 26, 26)` (`108,420`) by `+512`.
2. **Corner flip at PR #33's `d = 16` width:** Across `4064*n + 1024*u = B`, worst-case `G` flips from `max-u` to `max-n` when `554*sigma(S) > (30589/32)*d + 42`. At `d = 16` (threshold `sigma > 27.68`), aligned custody (`sigma=3`) peaks at `max-u` (`533,204` at `M=1`; `7,572,516` at `M=14`), while dispersed sampling (`{0, 8, ..., 120}`, `sigma=48`) flips to `max-n` (`837,436` at `M=1`, `+57.1%`; `11,849,154` at `M=14`, `+56.5%`).
3. **Strict interior optimum at `M = 6` (`d = 64` checkerboard):** At `M = 6` (`B = 810,816`), `max-u` (`n=3, u=776`) leaves `1,984` unused blob gas (`< 4,064`), yielding `12,983,042` gas on `{0, 2, ..., 126}` (`sigma=64`). Stepping to **`(n=4, u=774, n_1=0)`** trades `2` units (`-33,152`) for `1` commitment (`+40,022`), reaching **`12,989,912` gas** (`+6,870` above `max-u`).

## Exact derivation

**Multiproof tree identity.** In `EIP-8479`'s canonical 128-leaf binary tree (`depth = 7`), a nonempty subset `S` (`d = |S|`) with `sigma(S)` minimal 32-byte siblings combines `d + sigma(S)` nodes via binary merges down to `1` root, requiring exactly `iota(S) = d + sigma(S) - 1` 64-byte `KECCAK256` calls (`42` gas each):

| Query pattern `S` | `d` | `sigma(S)` | `iota(S)` | Role |
| --- | ---: | ---: | ---: | --- |
| Single `{0}` | 1 | 7 | 7 | Point opening (PR #81) |
| Aligned 16 `{0..15}` | 16 | 3 | 18 | Contiguous window |
| Dispersed 16 `{0,8,...,120}` | 16 | 48 | 63 | Sampler width (PR #33) |
| Aligned 64 `{0..63}` | 64 | 1 | 64 | Slice opening (PR #81) |
| Checker 64 `{0,2,...,126}` | 64 | 64 | 127 | Max-sibling reconstruction |

**Per-blob sum.** Matching PR #81's L1 boundary (cell bytes + sibling bytes at `16` gas/byte plus leaf and merge `KECCAK256`; excluding `21,000` intrinsic gas, ABI framing, memory expansion, and non-hash opcodes, and orthogonal to execution-layer PR #21 WHIR and PR #212 `MCOPY`):
- Cell calldata: `16 * d * (16 * t_i) = 256*d*t_i`.
- Sibling calldata: `16 * 32 * sigma(S) = 512*sigma(S)`.
- Leaf `KECCAK256`: `d * (30 + 6 * ceil(t_i / 2)) = 30*d + 3*d*t_i + 3*d*1_{t_i = 1}` (since `ceil(1/2)=1` adds `+3` vs even `t_i >= 2`).
- Merge `KECCAK256`: `42*(d + sigma(S) - 1)`.

Summing over `i = 1..n` gives `G = 259*d*u + (554*sigma(S) + 72*d - 42)*n + 3*d*n_1`, matching PR #81 at `n=1` (`t=1,d=1 -> 4,170`; `t=128,d=1 -> 37,060`; `t=128,d=64 aligned -> 2,126,848`). At fixed feasible `(n, u)`, `G` is maximized by the largest `n_1 in [0, n]` with `rem_n = n - n_1, rem_u = u - n_1` satisfying `(rem_n == rem_u == 0)` or (`rem_u` even, `2*rem_n <= rem_u <= 512*rem_n`, `floor(rem_u/512) + popcount((rem_u/2) mod 256) <= rem_n`).

**Corner-flip boundary.** Trading `1` commitment for `4064/1024 = 127/32` units along `4064n + 1024u = B` increases `G` toward `max-n` whenever `554*sigma + 72*d - 42 > (127/32)*259*d`, i.e., `554*sigma(S) > (30589/32)*d + 42`.

## Block-level maxima across PR #57 budgets

For `B = M * 135,136`, `max-u` occurs at `(1, 128, 0)`, `(3, 776, 0)`, `(4, 1168, 0)`, `(5, 1824, 0)` and `max-n` occurs at `u = n_1 = n = floor(B/5088)`.

| `M` (`B`) | Pattern `S` | Max `G` | `(n, u, n_1)` | `max-u` | `max-n` |
| ---: | --- | ---: | --- | ---: | ---: |
| 1 (`135,136`) | `d=1` (`sigma=7`) | **108,932** | `(26, 28, 24)` | 37,060 | 108,420 |
| 1 (`135,136`) | `d=16` aligned (`sigma=3`) | **533,204** | `(1, 128, 0)` | 533,204 | 181,064 |
| 1 (`135,136`) | `d=16` dispersed (`sigma=48`) | **837,436** | `(26, 28, 24)` | 558,134 | 829,244 |
| 1 (`135,136`) | `d=64` aligned (`sigma=1`) | **2,126,848** | `(1, 128, 0)` | 2,126,848 | 569,088 |
| 1 (`135,136`) | `d=64` checker (`sigma=64`) | **2,161,750** | `(1, 128, 0)` | 2,161,750 | 1,476,540 |
| 6 (`810,816`) | `d=1` (`sigma=7`) | **663,286** | `(159, 160, 158)` | 212,708 | 663,030 |
| 6 (`810,816`) | `d=16` aligned (`sigma=3`) | **3,224,060** | `(3, 776, 0)` | 3,224,060 | 1,107,276 |
| 6 (`810,816`) | `d=16` dispersed (`sigma=48`) | **5,075,242** | `(159, 160, 158)` | 3,298,850 | 5,071,146 |
| 6 (`810,816`) | `d=64` aligned (`sigma=1`) | **12,878,336** | `(3, 776, 0)` | 12,878,336 | 3,480,192 |
| 6 (`810,816`) | `d=64` checker (`sigma=64`) | **12,989,912** | **`(4, 774, 0)`** | 12,983,042 | 9,029,610 |
| 9 (`1,216,224`) | `d=1` (`sigma=7`) | **996,630** | `(239, 239, 239)` | 318,144 | 996,630 |
| 9 (`1,216,224`) | `d=16` aligned (`sigma=3`) | **4,851,280** | `(4, 1168, 0)` | 4,851,280 | 1,664,396 |
| 9 (`1,216,224`) | `d=16` dispersed (`sigma=48`) | **7,622,666** | `(239, 239, 239)` | 4,951,000 | 7,622,666 |
| 9 (`1,216,224`) | `d=64` aligned (`sigma=1`) | **19,381,248** | `(4, 1168, 0)` | 19,381,248 | 5,231,232 |
| 9 (`1,216,224`) | `d=64` checker (`sigma=64`) | **19,520,856** | `(4, 1168, 0)` | 19,520,856 | 13,572,810 |
| 14 (`1,891,904`) | `d=1` (`sigma=7`) | **1,548,100** | `(371, 375, 369)` | 491,956 | 1,547,070 |
| 14 (`1,891,904`) | `d=16` aligned (`sigma=3`) | **7,572,516** | `(5, 1824, 0)` | 7,572,516 | 2,583,644 |
| 14 (`1,891,904`) | `d=16` dispersed (`sigma=48`) | **11,849,154** | `(371, 375, 369)` | 7,697,166 | 11,832,674 |
| 14 (`1,891,904`) | `d=64` aligned (`sigma=1`) | **30,260,224** | `(5, 1824, 0)` | 30,260,224 | 8,120,448 |
| 14 (`1,891,904`) | `d=64` checker (`sigma=64`) | **30,434,734** | `(5, 1824, 0)` | 30,434,734 | 21,069,090 |

## Scope

Applies to PR #57 `EIP-8521` feasibility (`t_i <= 512`, up to `1024 KiB` codeword) under PR #81's L1 calldata-plus-Keccak boundary (`excluding intrinsic, ABI framing, memory expansion, and non-hash opcodes`). Any hard commitment-count cap further narrows `n`.

## Appendix A — Executable checker

```python
from collections import defaultdict

def multiproof(cols):
    layer, sig, iota = set(cols), 0, 0
    for _ in range(7):
        nxt = set()
        for v in layer:
            if (v ^ 1) not in layer: sig += 1
            nxt.add(v >> 1)
        iota += len(nxt); layer = nxt
    assert iota == len(cols) + sig - 1
    return sig, iota

def min_c512(u):
    q, r = divmod(u, 512)
    return q + r.bit_count()

def max_n1(n, u):
    if not (n <= u <= 512 * n and min_c512(u) <= n): return None
    for n1 in range(n, -1, -1):
        rn, ru = n - n1, u - n1
        if rn == 0:
            if ru == 0: return n1
            continue
        if 2 * rn <= ru <= 512 * rn and ru % 2 == 0:
            q, r = divmod(ru // 2, 256)
            if q + r.bit_count() <= rn: return n1
    raise AssertionError((n, u))

def witness(n, u, n1):
    res, rn, ru = [1] * n1, n - n1, u - n1
    for i in range(rn):
        left = rn - 1 - i
        for e in range(9, 0, -1):
            t, r2 = 1 << e, ru - (1 << e)
            if 2 * left <= r2 <= 512 * left:
                q, r = divmod(r2 // 2, 256)
                if q + r.bit_count() <= left:
                    res.append(t); ru = r2; break
    assert len(res) == n and sum(res) == u and res.count(1) == n1
    return res

def direct_gas(ts, d, sig):
    iota = d + sig - 1
    return sum(16*d*(16*t) + 512*sig + d*(30 + 6*((16*t + 31)//32)) + 42*iota for t in ts)

G = lambda d, sig, u, n, n1: 259*d*u + (554*sig + 72*d - 42)*n + 3*d*n1

dp = defaultdict(set); dp[(0, 0)] = {0}
for n in range(1, 135136 // 5088 + 1):
    uc = min(512 * n, (135136 - 4064 * n) // 1024)
    nxt = defaultdict(set)
    for (pn, pu), s in dp.items():
        if pn == n - 1:
            for e in range(10):
                t = 1 << e
                if pu + t <= uc:
                    for k in s: nxt[(n, pu + t)].add(k + (t == 1))
    for k, v in nxt.items(): dp[k] |= v
for (n, u), s in dp.items():
    if n > 0: assert max(s) == max_n1(n, u)

expected = {
    (1,1):(108932,(26,28,24)), (1,160):(533204,(1,128,0)), (1,161):(837436,(26,28,24)),
    (1,640):(2126848,(1,128,0)), (1,641):(2161750,(1,128,0)),
    (6,1):(663286,(159,160,158)), (6,160):(3224060,(3,776,0)), (6,161):(5075242,(159,160,158)),
    (6,640):(12878336,(3,776,0)), (6,641):(12989912,(4,774,0)),
    (9,1):(996630,(239,239,239)), (9,160):(4851280,(4,1168,0)), (9,161):(7622666,(239,239,239)),
    (9,640):(19381248,(4,1168,0)), (9,641):(19520856,(4,1168,0)),
    (14,1):(1548100,(371,375,369)), (14,160):(7572516,(5,1824,0)), (14,161):(11849154,(371,375,369)),
    (14,640):(30260224,(5,1824,0)), (14,641):(30434734,(5,1824,0)),
}
patterns = [(1,[0]), (160,list(range(16))), (161,[8*i for i in range(16)]), (640,list(range(64))), (641,[2*i for i in range(64)])]
for M in (1, 6, 9, 14):
    B = M * 135136
    for pid, cols in patterns:
        d = len(cols); sig, _ = multiproof(cols)
        best = max((G(d, sig, u, n, max_n1(n, u)), (n, u, max_n1(n, u)))
                   for n in range(1, B // 5088 + 1)
                   for u in range(n, min(512*n, (B - 4064*n)//1024) + 1)
                   if max_n1(n, u) is not None)
        assert best == expected[(M, pid)], (M, pid, best)
        n, u, n1 = best[1]
        assert direct_gas(witness(n, u, n1), d, sig) == best[0]
print("PASS: all 20 block-level envelope optima and M=1 DP equivalence verified.")
```
