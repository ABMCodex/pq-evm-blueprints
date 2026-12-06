# SPHINCS- Yul Verifier Gas Audit: the 150k Cap Depends on Which Gas It Counts

Research note for the pq-evm-blueprints track (Policy v7, node
`W3D.SphincsMinus3204YulVerifier`). All numbers are computed from the
pinned baselines and credited records in Section 2. No Yul verifier
for this parameter set exists in the baselines yet, so this note
audits the target and its published estimate, not an implementation.

## 1. Headline results

- The node title's `~148.8k` figure is exactly the pinned parameter
  study's `standard_plus_compute_gas`: **97,486** gas of ASM-model
  execution plus **51,264** gas of signature calldata
  (3,204 B x 16 gas/B) = **148,750**. It excludes the 21,000 intrinsic,
  so as a transaction total it is **169,750**, not 148.8k.
- The Lean target (`SphincsMinusRefines`) defines the cap on
  **execution gas** (`gasCap = 150,000`). On that definition the ASM
  model passes with 52,514 headroom, and the wallet.yul-calibrated
  model passes narrowly with 10,803. On a total-transaction reading
  both fail. The node title matches neither definition.
- The ASM model is unvalidated against any measured verifier. Fed the
  C13 parameters reconstructed from pr-50's wire format it predicts
  **123,509** execution gas against **226,209** measured in the pinned
  wallet artifact: it underpredicts by 1.83x. The README's "~127,000
  EVM gas" for C13 sits within 3% of 123,509, so the README figure is
  the ASM model, not a measurement.
- Fixed costs alone are **73,640** gas (21,000 intrinsic + ~52,640
  calldata for a ~3,290 B verify call): 49.1% of a 150k total cap, and
  unmovable without a smaller signature. Under a total-cap reading the
  execution budget is 76,360 gas, i.e. at most **242 gas per hash**
  all-in over 316 hashes. The only measured implementation achieves
  ~440 gas per hash; the ASM model assumes ~309. Closing the gap needs
  a ~45% per-hash cost reduction from implementation work, not from
  the parameter set.
- The hash ledger reconciles exactly. The study counts **315** verifier
  hashes: 1 Hmsg + 154 FORS+C + 147 WOTS+C + 13 XMSS path. The ledger's
  **316** is one hash more, unexplained in every source read (Section 4).

## 2. Sources and the validation gate

Sources (config HEAD 620c1f65, protocol commit 20d4440e):
`blueprints/pq-rollup-consensus-and-accounts.blueprint.json` (W3-D
nodes); `baselines/pq-rollup-consensus-and-accounts/` (README, Lean
spec, contracts); `baselines/evm-leansphincs-wallet/` (wallet.yul,
artifact JSON, vectors.json);
`MuncleUscles/post-quantum-signatures#132` (merged; the credited
3,204 B / 316-hash set); the pinned parameter study
`nconsigny/EVM-SPHINCs-Parameters@00d42449` (`costs.sage`);
credited pq-evm-blueprints records pr-50 (threshold-wallet gas audit,
300 points), pr-86 (hybrid-account replay, 400 points), pr-91
(stateless PQ-VRF), pr-35 (EIP-8504 to EIP-8288 forward compat).

Validation gate: every number in Sections 3-6 is recomputed here from
those sources, not quoted from a summary.

- Hash count: 1 + 154 + 147 + 13 = 315 (study), ledger 316.
- Byte count: 2,464 + 720 + 20 = 3,204.
- ASM model: ops 316 -> 36,117.58 + 194.204 x 316 = 97,486.
- Wallet.yul anchors: C13 1-of-1 execution 226,209, calldata 60,640,
  total 286,849 (artifact); 2-of-3 total 548,512; EthLib 1-of-1 total
  402,291. Every row satisfies `calldataGas = 16 x calldataBytes`,
  confirming Glamsterdam 16 gas/B.
- C13 ASM check: ops 450 -> 123,509 vs 226,209 measured.

Caveat on anchors: the track documents several different execution
figures for the same C13 call (pr-50 flags 209,109 / 223,135 /
226,209). This note anchors on the pinned artifact, as pr-50 does;
the wallet.yul README's 283,775 for 1-of-1 C13 likewise does not match
the artifact total (286,849).

## 3. The parameter set

The credited set (post-quantum-signatures#132, merged) is
`(n,h,d,k,a,z,w,l,T) = (16,13,1,10,16,16,16,32,335)` at `q_s = 2^16`:
**3,204 signature bytes, 316 ledger hashes**. The study counts 315
verifier hash calls and 6,170,357 expected signing hashes (including
190,206 for FORS+C and WOTS+C grinding). Height 13 passes the
compressed FORS predicate at 128 bits and fails the plain one; height
14 passes both at 3,220 B but exceeds the 10-million signing envelope
(10,381,045). The Lean spec pins the same tuple (`sphincsMinus3204`)
and records 145 remaining WOTS+C chain steps
(`l*(w-1) - T = 32*15 - 335 = 145`), plus `7,856 / 3,204 >= 2.45`
against NIST SLH-DSA-128s.

## 4. Hash decomposition (study 315, ledger 316)

From `costs.sage:compute_verification_time` for scheme `W+C_F+C`:

| Component | Formula | Hashes |
|---|---:|---:|
| Hmsg | 1 | 1 |
| FORS+C | (k-1) leaves + (k-1)*a path + 1 root compression = 9 + 144 + 1 | 154 |
| WOTS+C | (w-1)*l - swn + 2 = 145 chain steps + counter hash + pk compression | 147 |
| XMSS path | h = 13 | 13 |
| **Total** | | **315** |

Two reconciliations. First, the #132 body says "ten height-16 FORS
trees", but FORS+C verifies **9** paths: the 10th tree's path is the
one omitted by grinding (z = 16 forced bits), exactly as pr-50's C13
wire format carries 7 paths plus the tree-7 leaf secret. The signature
still carries all 10 leaf secrets (Section 5). Second, the ledger's
316th hash has no named source: candidates are the 10th FORS tree's
root hash or the message-randomization hash. At ~242-440 gas per hash
it moves no verdict; it is recorded here because the formal verifier
must itemize it.

Pure KECCAK256 opcode gas for the 315 study hashes is only **13,350**
(Hmsg 48 + FORS+C 6,492 + WOTS+C 6,264 + XMSS 546, at 30 + 6 gas per
word on the study's tweak sizes). That is the opcode floor: pr-50
shows raw keccak opcode gas is only ~9% of measured execution, so no
verdict can be read off the opcode schedule alone.

## 5. Byte budget (3,204 reconciles)

| Component | Bytes |
|---|---:|
| FORS+C: 10 leaf secrets x 16 B + 9 paths x 16 nodes x 16 B | 2,464 |
| WOTS+C: 32 chain nodes x 16 B + 13 path nodes x 16 B | 720 |
| Header (randomness + counter) | 20 |
| **Total** | **3,204** |

The 20-byte header is the one unconfirmed element: no source read
itemizes it (C13's header is 24 B in pr-50's wire format). A 4-byte
difference moves calldata by 64 gas and no verdict.

## 6. The gas budget and the cap-definition finding

Fixed costs of a `verify(pk, msg, sig)` call, Glamsterdam pricing
(16 gas/B, validated on every artifact row by pr-50):

| Item | Gas |
|---|---:|
| Intrinsic | 21,000 |
| Calldata, ~3,290 B (sig 3,204 + pk 32 + msg 32 + ~22 framing) | ~52,640 |
| **Fixed subtotal** | **~73,640** |

Three execution models for the 316 hashes:

| Model | Execution | + calldata + intrinsic | Vs 150k |
|---|---:|---:|---|
| Opcode floor (13,350, Section 4) | 13,350 | 86,990 | passes, but not a real implementation |
| Study ASM model (ops 316) | 97,486 | 171,126 | passes execution cap, fails total cap by 21,126 |
| Wallet.yul rate (~440 gas/hash) | ~139,197 | ~212,837 | passes execution cap by 10,803, fails total cap by 62,837 |

The ASM model is `36,117.58 + 194.204 x ops`, with
`ops = (k-1)*(a+1) + 3 + d*((w-1)*l - swn + 2 + h/d) = 156 + 160
= 316`. Its docstring says it is fit "to measured verifier gas",
but it does not reproduce the only measured verifier on this track:
for C13, reconstructed from pr-50's wire format (2 layers, 12-node
path per layer, k = 8, a = 16, w = 8, swn = 151), it gives ops 450
and **123,509** execution gas against **226,209** measured, a 1.83x
underprediction. The README's "~127,000 EVM gas" for C13 is within
3% of 123,509, identifying the README figure as the ASM model output.

The wallet.yul rate comes from pr-50's validated fit: per-signer
execution `S_C13 = 198,664` gas over 451 keccaks (message 1, FORS+C
121, WOTS+C 328 over two layers, leaf 1, path depth), i.e. ~440 gas
per keccak all-in. That rate is an upper bound for the new verifier:
it bundles per-signer work beyond the keccak loop. The true execution
cost of a fresh Yul verifier therefore lies between the 13,350 opcode
floor and ~139,197, with the ASM 97,486 inside that range but
unvalidated. The node title's 148,750 (= 97,486 + 51,264 sig-only
calldata) is the ASM figure plus calldata, not execution gas and not
a transaction total.

Binding constraint. Under a total-cap reading the execution budget is
150,000 - 73,640 = **76,360** gas, i.e. **242 gas per hash** all-in.
The measured rate is ~440, the ASM model assumes ~309 (97,486/316).
Every 10 gas saved per hash is worth 3,160 gas; every 100 B cut from
the signature is worth 1,600 gas of calldata. The levers, in order:

1. Per-hash overhead: scratch-memory reuse, fewer CALLDATACOPYs, no
   per-hash MSTORE expansion. The only lever large enough (~45%
   reduction needed vs the measured rate), and pure implementation
   work; nothing in the parameter set supplies it.
2. Signature size: the sigBytes <= 2,950 rung (from the PQ ladder)
   would save ~4,064 gas of calldata; it needs a new parameter point,
   not a verifier change.
3. Calldata pricing is fixed by the fork: Prague 4/16 differs from
   Glamsterdam 16/B by almost nothing here, since a random signature
   is ~99.6% non-zero bytes.

Downstream: the rollup baseline measures
`HybridPq4337Account.validateUserOp` at 35,929 gas PQ-only after the
sunset, against a mock verifier. A real verifier adds its execution
cost, putting sunset-phase validation at roughly **133k-175k** gas.
pr-86 already credited the account's ERC-1271 replay flaw (400
points); the verifier cost is the remaining open number for its
deployability.

## 7. What is original vs transcribed

Transcribed (with verification): the parameter tuple, hash and byte
counts, and the C13 ladder figures from post-quantum-signatures#132
and the PQ track README; the W3-D node statement and Lean target from
the pq-evm-blueprints baselines; the wallet.yul anchors and the
per-signer fit from credited pr-50; the study's verify/ASM formulas
from `costs.sage`.

Original to this note: the exact hash decomposition (154 + 147 + 13
+ 1 = 315) and the ledger's +1 hash as unitemized; the byte budget
(2,464 + 720 + 20); the proof that ~148.8k is the study's
`standard_plus_compute_gas` (97,486 + 51,264 = 148,750) excluding the
intrinsic; the ASM calibration check (123,509 vs 226,209, 1.83x); the
fixed-cost floor (73,640) and the 242-gas-per-hash budget; and the cap
definition verdict, stated three different ways across the node, the
README, and the Lean target.

## 8. Open rungs

1. Implement the Yul verifier and measure it with revm. No such
   implementation exists in the baselines: the rollup contracts ship
   only `IPqSignatureVerifier` and a mock. The Lean target requires
   `EthLib.Execution.Evm` refinement plus a reproducible measurement;
   stipulated constants earn nothing.
2. Itemize the ledger's 316th hash, and confirm the 20-byte header
   composition, so the next verifier's hash schedule is exact.
3. Validate or replace the ASM model against the new measurement; if
   it stays 1.8x optimistic, the 150k execution rung is the binding
   one and the hybrid account's ~133k-175k validation cost follows.
4. Settle the cap definition in the node text: execution gas
   (Lean target) or transaction total (node title's implied reading).
   Until then, "within 150k" has two answers 21k-63k apart.

## 9. Provenance

- post-quantum-signatures#132 (merged): the 3,204 B / 316-hash set
  and the 315-vs-316 count. Verified live.
- nconsigny/EVM-SPHINCs-Parameters@00d42449, `costs.sage`: verify and
  ASM formulas; gas constants as cited in-file. Verified live.
- pq-evm-blueprints baselines (config HEAD 620c1f65): W3-D node,
  rollup README measurements, Lean spec `SphincsMinusRefines`.
- Credited pr-50 (300 points): wallet.yul anchors, per-signer fit,
  16 gas/B validation. Reused with attribution; this note prices a
  different verifier, not the wallet. pr-86, pr-91, pr-35: context
  only. No open PR on this node as of 2026-12-06 00:36 WAT; adjacent
  open PR #104 is a different node (W3-A wallet).
