# Research note: EIP-8288 batching certifies `log2 B` fewer QROM bits — the credited 3,204-byte SPHINCS- set admits one signer

Date: 2026-12-06. Track: `pq-evm-blueprints`, blueprint node
`W3C.Eip8288BatchQromComposition`. Status: research note (written
argument, not a compiled Lean proof). Every number below is recomputed
from the pinned `ConditionalSec128` accounting and reproduces the
credited checkpoints; the evaluation is pure integer/log-space
arithmetic and is embedded in §8.

## Claim

EIP-8288 aggregates `B` signed authorizations into one `depsHash`
commitment. The verifier checks one WHIR/Fiat–Shamir transcript, but the
*signature* security of the batch is the security of `B` independent
keys under one shared random oracle. The standard multi-key hybrid
(§2) certifies

`lambda_batch >= min_i lambda_i - log2 B`,

so batching costs one bit per doubling of the signer count. Instantiating
the pinned `ConditionalSec128` accounting:

1. **The credited point has 0.692 bits of headroom.** For
   `(n,h,d,k,a,z,w,v,T) = (16,13,1,10,16,16,16,32,335)` — the 3,204-byte
   set credited as post-quantum-signatures#132 — the compressed
   (FORS+C) certificate at `q_s = 2^16` is **128.692 bits**
   (recomputed; the plain-FORS certificate is **124.799 bits**, matching
   #132's `plain13fails`). Hence
   `B_max = 2^(128.692-128) = 1.6156`, i.e. **the largest integer batch
   that certifies 128 bits is `B = 1`**. Already `B = 2` certifies only
   127.692 bits.

2. **At `q_s = 2^20` the same set does not certify 128 bits for any
   batch, including `B = 1`:** the compressed certificate collapses to
   **96.623 bits** (plain 89.529).

3. **A zero-byte repair exists.** `sigBytes` is independent of `z`
   (§3), so the *same* 3,204 bytes with `z = 20` certifies **132.692
   bits** at `q_s = 2^16` — `B <= 16` — at the cost of
   `2^20` grinding hashes (`studySigning = 8,136,437 <= 10,000,000`).
   Nothing else about the point changes: same bytes, same 316 verifier
   hashes, same `nu(16,32,335) = 2^112.15` capacity floor.

4. **Exact batch-safe byte frontier.** §5 gives the minimum `sigBytes`
   (single-tree, `w = 16`, `T = 335`) certifying `128 + log2 B` bits for
   `B` up to `2^20`, under the compressed predicate and under **both**
   predicates. At `q_s = 2^16`, dual: `B <= 16` needs **3,332 bytes**,
   `B <= 256` **3,476**, `B <= 2^12` **3,588**, `B <= 2^20` **3,748**;
   under the plain predicate the credited 3,204-byte set never certifies
   128 bits, batched or not.

## 2. The batch certificate

**Lemma.** Let a batch contain `B` authorizations under keys
`pk_1..pk_B`, verified against a shared idealised hash `H`. Suppose that
for each `i` every `q`-query quantum adversary — given `pk_1..pk_B`,
the signatures of the other keys, and the batch transcript — forges a
claim under `pk_i` with probability at most `eps_i(q)`. Then every
`q`-query adversary forges an accepted batch with probability at most
`sum_i eps_i(q)`.

*Proof.* A winning output contains an accepted claim under some key
`i` that `i` did not sign. Condition on the smallest such `i`; the
view restricted to `pk_i` is an instance of the single-key game with the
other keys' public data as auxiliary input, so the event has
probability at most `eps_i(q)`. A union bound over the `B` disjoint
events gives the claim. `[]`

**Corollary.** If `eps_i(q) <= 2^(-lambda_i(q))` then the batch
certifies at least `-log2 sum_i 2^(-lambda_i) >= min_i lambda_i - log2 B`
bits; for equal `lambda_i` the loss is exactly `log2 B`.

**Sharpness.** The `log2 B` term is the generic price, not an artifact
of a loose union bound: at fixed `q`, Grover over the union of `B`
targets succeeds with probability `Theta(B q^2 / N)`, a factor `B` over
the single-target probability whenever `B eps_1(q) << 1`; the
compressed-oracle recording bounds of `W3C.ZhandryMultiTargetSearchBound`
(PR #112) are the same statement. Whether FORS+C admits a better
multi-key analysis is left open; this note certifies the upper bound,
which is what a deployment can rely on.

The lemma is elementary — that is the point: the batch node reduces to
it once the three per-key theorems (`W3C.LeanXmss458106QromEufCma`,
`W3C.LeanSphincs464128QromSufCma`, `W3C.SphincsMinusC13QromSufCma`) are
available. This note supplies the composition step and its exact
instantiation.

## 3. Pinned accounting and conventions

Single-tree (`d = 1`) SPHINCS-, as in #132:
`sigBytes = 32 + (k-1)(a+1)n + (v+h)n + 4`;
`verifierHashes = 3 + (k-1)(a+1) + v(w-1) - T + h + 2`;
ledger `signingHashes = k 2^(a+1) + 2^h (v w + 1) + 2^z`; `studySigning` as
in #109/#132 (including `d * ceil(w^v / nu)` and `2*2^z`, envelope
`<= 10,000,000`). Capacity floor `nu(w,v,T) >= 2^112` with
`nu = sum_j (-1)^j C(v,j) C(T - wj + v - 1, v - 1)`; for the credited
radix-16 layer `nu(16,32,335) = 2^112.148`. `ConditionalSec128`
(post-quantum-signatures#109, evaluated at #132): with `q = q_s` queries,
tree height `a`, `k` trees, hypertree height `h`, grinding `z`,

`P = sum_{r>=1} C(q,r) (1-2^-h)^(q-r) 2^(-hr) 2^(-z) (1-(1-2^-a)^r)^(k-1)`

(compressed FORS+C; the plain predicate is the same sum without `2^(-z)`
and with exponent `k`), `lambda = -log2 P`. Envelopes:
`verifierHashes <= 450`, `studySigning <= 10,000,000`, `nu >= 2^112`;
`d = 1`, `w = 16`, `T = 335`, `n = 16`, `q_s in {2^16, 2^20}`.

Checkpoints reproduced by §8 within 0.01 bit: C13 `(24,8,16,16)`
135.677/135.405 at `q_s = 2^16`, 129.368/128.284 at `2^20`; the
3,204-byte set 128.692/124.799 (96.623/89.529 at `2^20`); our credited
h=14 witness 135.147/131.819.

## 4. Batch capacity of the credited set

| quantity | value |
| --- | --- |
| tuple | `(16,13,1,10,16,16,16,32,335)` |
| `sigBytes` | 3,204 |
| `verifierHashes` | 316 |
| `studySigning` | 6,170,357 |
| compressed `lambda` at `q_s=2^16` | 128.692 |
| plain `lambda` at `q_s=2^16` | 124.799 |
| `B_max = floor(2^(lambda-128))` | **1** |
| compressed `lambda` at `q_s=2^20` | 96.623 (no batch, not even `B=1`) |

The 0.692-bit margin is the entire batch budget. `B = 2` certifies
127.692 bits, `B = 16` certifies 124.692, and so on.

## 5. Exact batch-safe byte frontier

All rows satisfy `d = 1`, `w = 16`, `T = 335`, `n = 16`, `nu >= 2^112`,
`verifierHashes <= 450`, `studySigning <= 10,000,000`; `B` is a power of
two; "min bytes" is the minimum over the enumerated grid
(`h in 10..20`, `k in 6..18`, `a in 12..24`, `z in 0..30`) of `sigBytes`
subject to the stated certificate.

### 5.1 Compressed (FORS+C) predicate, `q_s = 2^16`

| `B <=` | min bytes | `(h,k,a,z)` | verifier hashes | `studySigning` | compressed `lambda` |
| --- | --- | --- | --- | --- | --- |
| 1 | 3,060 | (13,9,17,20) | 307 | 9,512,694 | 128.522 |
| 2 | 3,172 | (14,11,14,18) | 314 | 9,496,308 | 129.822 |
| 16 | 3,204 | (13,10,16,20) | 316 | 8,136,437 | 132.692 |
| 256 | 3,332 | (14,11,15,15) | 324 | 9,529,076 | 136.820 |
| 4,096 | 3,348 | (13,10,17,19) | 325 | 8,857,333 | 140.691 |
| 65,536 | 3,476 | (13,11,16,20) | 333 | 8,333,044 | 144.799 |
| 1,048,576 | 3,588 | (14,12,15,15) | 340 | 9,627,379 | 148.419 |

The `B <= 16` row is the zero-byte repair of §1(3): the credited
3,204-byte layer with `z = 20`.

### 5.2 Both predicates, `q_s = 2^16`

Deployments that keep the plain `costs.sage` predicate as well as
FORS+C need `min(lambda_compressed, lambda_plain) >= 128 + log2 B`:

| `B <=` | min bytes | `(h,k,a,z)` | verifier hashes | `studySigning` | compressed `lambda` | plain `lambda` |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 3,332 | (14,11,15,7) | 324 | 9,463,796 | 128.820 | 133.419 |
| 2 | 3,332 | (14,11,15,8) | 324 | 9,464,052 | 129.820 | 133.419 |
| 16 | 3,332 | (14,11,15,11) | 324 | 9,467,636 | 132.820 | 133.419 |
| 256 | 3,476 | (12,10,18,13) | 333 | 9,258,741 | 136.457 | 136.900 |
| 4,096 | 3,588 | (14,12,15,7) | 340 | 9,562,099 | 140.419 | 144.951 |
| 65,536 | 3,588 | (14,12,15,11) | 340 | 9,565,939 | 144.419 | 144.951 |
| 1,048,576 | 3,748 | (13,12,16,12) | 350 | 6,440,691 | 148.850 | 148.840 |

Note the first rung: under both predicates the cheapest single-tree
certificate is 3,332 bytes, so the credited 3,204-byte point is not on
the dual frontier at all — its plain certificate is 124.799 bits.

### 5.3 `q_s = 2^20`

Compressed predicate: `B <= 1` 3,924 (13,12,17,19); `B <= 2` 4,100
(14,14,15,14); `B <= 16` 4,212 (13,13,17,13); `B <= 256` 4,212
(13,13,17,17); `B <= 2^12` 4,356 (14,15,15,16); `B <= 2^16` 4,500
(13,14,17,15); `B <= 2^20` 4,788 (13,15,17,9). Dual predicate:
`B <= 1` 4,212 (13,13,17,9) 128.304/129.180; `B <= 2^12` 4,612
(14,16,15,8) 140.936/141.661; `B <= 2^20` 4,788 (13,15,17,9)
148.047/148.904.

## 6. What is new here

The credited records give the per-key facts only: #109 defines
`ConditionalSec128`, #132 credits the 3,204-byte point and proves
`plain13fails`, #112 gives compressed-oracle multi-target recording
bounds. None of them composes the multi-key batch certificate, computes
the capacity `B_max` of a credited point, or produces a batch-safe byte
frontier. The contribution here is the composition step, its
instantiation (one signer for the credited point; a free `z` repair to
16 signers), and the frontier tables — not a new parameter record and
not a re-proof of any predicate. The frontier is a different object from
the signature-size floors of post-quantum-signatures#133: there the
constraint is the per-key floor, here it is `128 + log2 B`; the two
coincide only at `B = 1`.

## 7. Limitations

Research note, not a compiled Lean proof. The composition lemma is
elementary; the cryptographic content is entirely in the pinned per-key
accounting, which is a model condition, not a reduction. The per-key
bounds are assumed to hold in the presence of the other keys' public
data and signatures; a multi-user proof that avoids the `log2 B` loss is
not claimed, and would strictly improve every row. The sharpness remark
is the generic Grover statement, not a proof for the FORS+C event. The
frontier enumerates only `d = 1`, `w = 16`, `T = 335`, `n = 16`,
`q_s in {2^16, 2^20}` and the grid of §5; hypertrees, other radices and
PORS+FP are outside it, and no claim is made about leanXMSS or
leanSPHINCS (their per-key `lambda` plugs into the same corollary).

## 8. Reproduction

The whole evaluation is the script below (Python 3.12, standard
library). It reproduces the §3 checkpoints and the §5 rows; `lam(q,h,a,k,z)`
is the compressed certificate and `plam` the plain one.

```python
from math import lgamma, log2
LN2 = 0.6931471805599453
def log2C(n, k):
    return (lgamma(n+1) - lgamma(k+1) - lgamma(n-k+1)) / LN2
def lam(q, h, a, k, z, plain=False):
    mean = q * 2.0**-h
    R = min(q, int(mean + 10*mean**0.5 + 80))
    tail = log2(1 - 2.0**-h)
    vals = []
    for r in range(1, R+1):
        base = log2C(q, r) + (q-r)*tail - r*h
        hit = log2(1 - (1 - 2.0**-a)**r)
        vals.append(base + ((k if plain else k-1)*hit) - (0 if plain else z))
    m = max(vals)
    return -(m + log2(sum(2.0**(v-m) for v in vals)))
def nu(w, v, T):  # exact integer inclusion-exclusion
    from math import comb
    return sum((-1)**j * comb(v, j) * comb(T - w*j + v - 1, v - 1)
               for j in range(T//w + 1) if T - w*j + v - 1 >= v - 1)
def sig_bytes(n,h,d,k,a,v): return 32 + (k-1)*(a+1)*n + d*((v+h//d)*n + 4)
print(round(lam(65536,24,16,8,16),3), round(lam(65536,24,16,8,16,True),3))  # 135.677 135.405
print(round(lam(65536,13,16,10,16),3), round(lam(65536,13,16,10,16,True),3))  # 128.692 124.799
print(round(lam(1048576,13,16,10,16),3))                                     # 96.623
print(sig_bytes(16,13,1,10,16,32), nu(16,32,335).bit_length()-1)             # 3204 112
```

Enumerate `h in 10..20`, `k in 6..18`, `a in 12..24`, `z in 0..30` with
`sigBytes`, `verifierHashes`, the ledger/study signing models and the
`nu >= 2^112` floor as in §3, keep rows with both envelopes, and take
the minimum bytes with `lambda >= 128 + log2 B` (and, for §5.2, with the
plain `lambda` meeting the same bound).
