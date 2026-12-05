# Gas Audit of the k-of-n Threshold leanSPHINCS Wallet

Research computation for the pq-evm-blueprints track (Policy v7, front 3).
All numbers are computed from the pinned track baselines named in Section 2.

## 1. Headline results

- The 4,814 B figure in the track objective is the **runtime bytecode length
  of the wallet contract** `wallet.yul`, not a signature size. Reproduced
  exactly from the pinned artifact (Section 2).
- Standalone (in-EVM, mode 1) verification of the baseline configuration,
  SPHINCS- C13 1-of-1, costs **286,849 gas** total (226,209 execution +
  60,640 calldata at 16 gas/byte), reproduced byte-for-byte and
  keccak-for-keccak from the contract source.
- Verification cost is linear in the threshold k with only a logarithmic
  path term in n: the marginal cost of one more C13 signer is **258,472
  gas** at depth 0 rising to **266,450 gas** at depth 10 (n = 1000). The
  EthLib profile costs **373,914 gas** per marginal signer at depth 0.
- EIP-8288 batch settlement (LeanPcs8288Verifier, MCA-128) becomes cheaper
  than individual verification at batch size **B\* = 26** for the 1-of-1
  baseline (B\* = 25 with the Merkle frame variant), **B\* = 13** for
  2-of-3, and **B\* = 1** once the individual total passes about 6.67M gas
  (C13 34-of-50 and above).
- The track's own synthesis table (BENCHMARKS.md Section 3) understates
  multisig byte counts by 20 + 34k bytes against the real wire format, and
  its 3-of-5 and 5-of-9 gas rows cannot be reproduced from the track's
  measured anchors (Section 6).

## 2. Sources and the validation gate

Sources (config clone, `baselines/`): `evm-leansphincs-wallet/src/wallet.yul`;
`evm-leansphincs-wallet/artifacts/leansphincs-wallet.evm-artifact.v1.json`
(revm-measured anchors) and `artifacts/vectors.json`;
`evm-leanpcs-verifier/BENCHMARK-128BIT.md`; `benchmarks/reports/BENCHMARKS.md`;
Policy v7 objective via `pnp inspect` (protocol commit 20d4440e).

Validation gate: **42 of 42 checks pass**, including:

- `len(runtimeHex)` of the wallet artifact is exactly **4,814 bytes**
  (initcode 4,900). The wallet README states it the same way and BOUNTIES.md
  prices "opcode-level refinement of the 4,814 B LeanSphincsWallet" (IV-A).
- Every measured row satisfies `calldataGas = 16 * calldataBytes` and
  `total = execution + calldata`, confirming the Glamsterdam schedule of
  **16 gas/byte** from the data.
- The mode-1 calldata byte counts and keccak counts of all three measured
  rows are reproduced exactly from the `wallet.yul` source (Sections 3, 4).
- The batch model reproduces the track's published crossovers
  `ceil(6,644,467 / 25,000) = 266` (MCA-128) and
  `ceil(10,759,524 / 25,000) = 431` (Johnson-128).

Caveat on anchors: the track documents three different execution figures
for the identical 1-of-1 C13 call (209,109 in the BENCHMARKS.md
workstream-live table, 223,135 in its headline text, 226,209 in the pinned
wallet artifact). This audit anchors on the pinned artifact, whose byte
and keccak structure reproduces exactly from source. The spread is about
8 percent and moves no crossover by more than 1.

## 3. Wire format (from source)

`validateFrame` calldata is a 50-byte header (selector 1, authMode 1,
nonceLane 8, nonceSeq 8, framesPayloadHash 32) plus a mode witness.
Mode 1 witness: profileId (1 B), witnessCount (1 B, equals stored k), then
per signer in strictly increasing index order: signerIdx (2 B), public key
(32 B), Merkle authentication path of 32 * depth(n) bytes against the
signer-set root in slot 1 (depth(n) is `calcTreeDepth`: 0 for n = 1,
ceil(log2 n) otherwise), and one leanSPHINCS signature.

Signature lengths are hard-coded in the source (`sigLen`) and the byte
consumption of each verifier sums to them exactly:

- **Profile 0x00, SPHINCS- C13: 3,704 B** = 24 B header + FORS+C 1,920 B
  (7 trees of (16 B leaf secret + 16 nodes of 16 B), plus the tree-7 leaf
  secret) + WOTS+C hypertree 1,760 B (2 layers of 43 chain nodes and a
  12-node path, 16 B each).
- **Profile 0x01, EthLib: 7,738 B** = 26 B header + FORS 4,224 B (24 trees
  of (16 + 10 * 16) B) + WOTS+C 3,488 B (three layers of 64 chain nodes
  plus paths of 8, 8 and 10 nodes).

All five fixture signatures in `vectors.json` have exactly these lengths.
"Verification" means one `validateFrame` mode-1 call: common frame checks,
then per signer the message hash, FORS+C and WOTS+C verification, the
signer leaf hash and the Merkle path climb, ending in the root equality
check. It excludes the frame payload execution, which the wallet does not
price either.

## 4. Cost model

Calldata bytes are **exact** (closed form from the wire format):

    bytes(k, n) = 50 + 2 + k * (34 + 32 * depth(n) + sigLen)
    calldata gas = 16 * bytes(k, n)

Keccak counts are **exact** (counted operation by operation in the source;
they reproduce all three measured rows):

    keccak(k, n) = 2 + k * (451 + depth(n))        C13
    keccak(k, n) = 2 + k * (492 + depth(n))        EthLib

(C13 per signer: message hash 1, FORS+C 121, WOTS+C 328 over two layers,
leaf 1, path depth. EthLib: message hash 2, FORS 265, WOTS+C 224 over
three layers, leaf 1, path depth.)

Execution gas beyond the measured anchors is an **estimate**, an affine
fit through the measured anchors of the same artifact:

    exec(k, n) = F + k * S_profile + k * depth(n) * P
    F = 27,545   S_C13 = 198,664   S_EthLib = 249,562   P = 285.75 per level

The fit reproduces both measured C13 totals exactly (286,849 and 548,512)
and the measured EthLib 1-of-1 total (402,291). Replacing P by a raw-opcode
estimate of 75 gas per path level moves any grid total by under 0.5
percent. Raw keccak opcode gas is only about 9 percent of measured
execution, so execution cannot be derived from the opcode schedule alone;
the fit to measured anchors is the honest model.

## 5. Grid

Grid: n in {1..10, 12, 16, 20, 25, 32, 50, 64, 100, 128, 256, 512, 1000}
and for each n, k in {1, 2, 3, ceil(n/2), ceil(2n/3), n} deduplicated;
232 rows computed. Selected rows (C13; M = measured, E = estimate):

| Config | Calldata (B) | Calldata gas | Exec gas | Total gas | B\* MCA-128 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1-of-1 (baseline) | 3,790 | 60,640 | 226,209 M | 286,849 | 26 |
| 2-of-3 | 7,656 | 122,496 | 426,016 M | 548,512 | 13 |
| 3-of-5 | 11,554 | 184,864 | 626,109 E | 810,973 | 9 |
| 5-of-9 | 19,382 | 310,112 | 1,026,580 E | 1,336,692 | 6 |
| 8-of-16 | 30,980 | 495,680 | 1,626,001 E | 2,121,681 | 4 |
| 16-of-16 | 61,908 | 990,528 | 3,224,457 E | 4,214,985 | 2 |
| 25-of-50 | 98,302 | 1,572,832 | 5,037,008 E | 6,609,840 | 2 |
| 34-of-50 | 133,672 | 2,138,752 | 6,840,414 E | 8,979,166 | 1 |
| 100-of-100 | 396,252 | 6,340,032 | 20,093,970 E | 26,434,002 | 1 |
| 1000-of-1000 | 4,058,052 | 64,928,832 | 201,549,045 E | 266,477,877 | 1 |

EthLib profile: 1-of-1 total **402,291** measured, B\* = 18; 2-of-3 total
779,396 (estimate), B\* = 9; 5-of-9 total 1,913,902 (estimate), B\* = 4.

Two structural facts. First, per-signer cost is nearly flat in n (the path
adds at most 10 levels), so aggregate authorization grows linearly in k
and the signer set size is almost free: custody policy, not gas, limits n.
Second, at n = 1000 a full-threshold authorization is a 4.06 MB calldata
payload; any realistic block gas limit binds long before the algebra does,
which is precisely the gap EIP-8288 batching closes.

## 6. EIP-8288 batch crossover, and corrections to BENCHMARKS.md

The credited batch model (BENCHMARK-128BIT.md, forge-measured at 16
gas/byte) is a LeanPCS batch verifier whose total gas is essentially
constant in batch size B, because the B claims are hashed into the block
`depsHash`: MCA-128 total 6,644,467 gas; Johnson-128 total 10,759,524 gas
(measured totals at B in {1, 32, 64, 128, 256} vary by under 0.25 percent).
Each claim is a 96-byte DepClaim96 triple. The wallet-side cost of riding
a batch is its mode-3 frame check, measured in the same artifact: 28,361
gas (direct submode, any B) and 14,316 gas (Merkle submode, at B = 16).
Following the track's own amortization, per-wallet batch cost is
`G_batch(B) = G_verifier / B + G_frame`, and batch settlement is strictly
cheaper than individual verification G_ind exactly when
`B* = floor( G_verifier / (G_ind - G_frame) ) + 1`:

| Config | G_ind | B\* MCA-128 | B\* Johnson-128 |
| --- | ---: | ---: | ---: |
| C13 1-of-1 | 286,849 | 26 | 42 |
| C13 2-of-3 | 548,512 | 13 | 21 |
| C13 3-of-5 | 810,973 | 9 | 14 |
| C13 5-of-9 | 1,336,692 | 6 | 9 |
| EthLib 1-of-1 | 402,291 | 18 | 29 |
| EthLib 2-of-3 | 779,396 | 9 | 15 |

Cross-check: with no frame cost and the track's 283,775 standalone figure,
the formula gives B\* = 24, exactly BENCHMARKS.md Section 2's published
crossover. Adding the frame cost the track itself uses in Section 3 and
the pinned artifact's measured total gives the honest 25 or 26.

BENCHMARKS.md Section 3 checked row by row:

- Its byte counts reproduce exactly under `k * 3704 + 32 * (k * depth(n) + 1)`,
  which omits the 50-byte frame header, the 2-byte witness header and the
  34-byte per-entry headers. Exact sizes are larger by 20 + 34k bytes:
  7,656 not 7,568 (2-of-3), 11,554 not 11,432 (3-of-5), 19,382 not 19,192
  (5-of-9).
- Its gas rows do not reproduce. 2-of-3 is 545,801 there against 548,512
  measured. Worse, 3-of-5 is published as 389,670, **less than the 2-of-3
  row**, although verifier work strictly increases in k; the model gives
  810,973 (estimate). The 5-of-9 row (650,952) implies about 151 gas per
  keccak against 469 to 499 measured at the anchors; the model gives
  1,336,692 (estimate). The Section 3 savings percentages inherit these
  errors; the batch side of that table does check out.

## 7. Relation to credited work, scope, limitations

Of 27 ledger records (19 credited), the only wallet-adjacent one is
**pr-4** (credited formal, 300 points): injectivity of the 87-byte signing
preimage and the 96-byte DepClaim96 encoding, with no gas content.
**pr-20** profiles LeanPCS-8288 verifier gas on the verifier side only.
No record prices threshold-wallet verification as a function of (k, n) or
states a batch crossover for it; front (3) of the objective names the
threshold wallet explicitly, and its only published numbers are the
BENCHMARKS.md rows corrected above. (pr-44's "threshold" is an unrelated
EIP-8479 reconstruction threshold and was rejected.)

Scope: the wallet baseline is marked archived in the track README, retired
as an active target in favour of the draft EIP-8141, 8504, 8288 and 8298
specifications. This audit prices the pinned baseline the Policy v7
objective still names, under the schedule the track still uses; it does
not claim the draft specs inherit these constants.

Limitations: execution gas beyond the measured anchors is an affine
estimate, not a revm measurement; calldata bytes and keccak counts are
exact. The Merkle frame was measured only at B = 16, so the crossover
leads with the B-independent direct frame. The artifact's Merkle execution
figure at B = 16 (11,372) is lower than its direct B = 1 figure (27,545);
the source does not explain this and the audit reports it as measured
without building on it.
