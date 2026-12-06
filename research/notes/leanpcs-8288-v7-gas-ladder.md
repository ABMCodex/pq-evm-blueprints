# LeanPcs8288VerifierV7: measured Challenge II gas record (II-B and II-C)

Track `pq-evm-blueprints`, Challenge II. Read and measured 2026-12-06. Code: `baselines/evm-leanpcs-verifier` at
https://github.com/chimera-defi/pq-evm-blueprints/tree/68ff0c8776e19897488c75dc0c856dbc59ce983d
(a fork of this repository, base `6c59adb9`; files `contracts/LeanPcs8288VerifierV7.sol`, `src/whir-v7.mjs`,
`src/whir-v4-helper.c`, `test/V7Gas.t.sol`, `artifacts/vectors-v7.json`, `BENCHMARK-128BIT.md` sections 5 to 8).

## What this is

A WHIR verifier over KoalaBear^5 for the same EIP-8288 batch statement as `LeanPcs8288Verifier.sol`, with a real
prover and real proofs, measured in `revm` (Foundry, Osaka). It is a new contract with its own transcript label
(`leanPCS-WHIR-KoalaBear5-v7`) and proof format, not a patch of the baseline bytes; a baseline proof does not verify.
Earlier figures for reduced schedules (#26, audited in #36) were analytic; these are real proofs. Runtime 22,083 B
(limit 24,576).

| | V6 (fork PR 2) | V7 |
| --- | --- | --- |
| Folding, rounds | k = 3, 4 | k = 3, 4 |
| `logDomains` | `[23,22,20,18]` | `[23,22,20,20]` |
| Grinding per round | 24 bits | 30 bits |
| Queries MCA-128 | `[22,16,14,13]` | `[21,15,13,10]` |
| Queries Johnson-128 | `[44,32,28,25]` | `[42,30,26,19]` |

Code changes against the baseline: zero-Fp5 round-0 fold, Merkle multiproof over sorted distinct indices, lazy 64-bit
reductions in the Fp5 kernels, a one-word multiplier for fixed factors, Horner sums for the gamma combination and the
final polynomial. The transcript order is root0, gPub, zOod0, absorb yOod0, gamma0 (`contracts/LeanPcs8288VerifierV7.sol`
L929 to L953), which keeps the fixes asked for by #122 and #123.

## Measured gas (total = execution + 16 gas per ABI calldata byte; ABI bytes = proof bytes + 180)

Command: `cd baselines/evm-leanpcs-verifier && forge test --no-isolate -vv`, solc 0.8.37, via-ir, optimizer runs 3000,
Osaka, run here on a clean worktree of `68ff0c8`; 11 of 11 tests pass. Every proof verifies.

| Profile | B | Execution | ABI calldata B | Total |
| --- | --- | --- | --- | --- |
| MCA-128 | 1 | 1,142,782 | 35,620 | 1,712,702 |
| MCA-128 | 64 | 1,145,596 | 36,004 | 1,721,660 |
| MCA-128 | 64 (second depsHash) | 1,141,243 | 35,428 | 1,708,091 |
| MCA-128 | 256 | 1,138,597 | 35,108 | 1,700,325 |
| Johnson-128 | 64 | 1,903,865 | 63,812 | 2,924,857 |
| Johnson-128 | 64 (second depsHash) | 1,901,576 | 63,524 | 2,917,960 |

Against V6 (worst vector of each profile, same harness): MCA 2,250,780 to 1,721,660 (-23.5 percent), Johnson
4,000,245 to 2,924,857 (-26.9 percent). Against the baseline `LeanPcs8288Verifier` at B = 64 in the same harness
(6,640,607 MCA, 10,731,485 Johnson): -74.1 percent and -72.7 percent (V7 first vectors).

## Thresholds in `blueprints/bounties.v1.json` and BOUNTIES.md

Measured gas only:

- II-B (MCA-128): Rung 1 (<= 4,500,000) and Rung 2 (<= 3,000,000) are below. Rung 3 (<= 1,500,000) is NOT met
  (1,700,325 to 1,721,660).
- II-C (Johnson-128): Rung 1 (<= 6,000,000) and Rung 2 (<= 3,000,000) are below: 2,917,960 and 2,924,857.
  B\* = ceil(2,924,857 / 25,000) = 117 <= 120 by the 25,000 gas per B\* of the rung table. Rung 3 is NOT met.

## Soundness figures

`node src/soundness.mjs` (profiles `V7_MCA_128`, `V7_JOHNSON_128`, added in the fork): MCA profile, Schwartz-Zippel
128.13 and MCA 128.08 bits; Johnson profile, Schwartz-Zippel 128.13, MCA 128.13 and Johnson 128.07 bits. The model
adds the grinding bits of each round to that round's query term (README.md:9 and BOUNTIES.md:43 list PoW grinding in the
union bound, README.md:52 names powBits 22 to 28..30 as a hotspot, and no cap on grinding bits was found) and the Johnson profile uses the same fold term as
the MCA profile. Every query count is the smallest that keeps its total at or above 128.0 in this model, except
Johnson round 0 (41 gives 128.01, 42 is kept). These are calculator outputs, not an independent derivation and not a
machine-checked theorem.

## OPEN (not shown here)

- A machine-checked epsilon_total <= 2^-128 for either profile.
- A 6-kernel soundness or equivalence theorem paired with this gas record (BOUNTIES.md gates 2 and 3). The `W3B`
  nodes remain open. No payout gate is claimed.
- For II-C, the condition of zero unproven proximity conjectures: the Johnson figure above comes from the calculator
  model and is not shown to rest on proven list-decoding.

## Checks run

- `forge test` (11 tests: accept 6 V7 proofs, 16 reject cases with recorded codes, profile and transient state, and
  the V4, V6 and index-squeeze suites); `node --test tests/leanpcs-v4.test.mjs tests/leanpcs-v7.test.mjs` (11 of 11;
  the prover regenerates the 64-claim MCA proof byte for byte).
- Independent review by gpt-6.1-sol (high, read-only, on the frozen commit), reported in fork PR 4: no wrong accept
  and no honest reject found in the contract; final pass approve.
- The V4 and V6 vectors commit `a + b*X`, which is constant after the first fold, so a verifier with a wrong Fp5
  butterfly also passes them. All V7 vectors commit a polynomial with 8 non-zero coefficients;
  `artifacts/vectors-v4-wide.json` holds two such proofs for the V6 parameters, which V6 accepts
  (`test/WideWitness.t.sol`: MCA 2,260,016, Johnson 3,970,660).

## Limits

- Non-formal; no Lean theorem (see OPEN).
- Proving takes 22 to 143 s per proof on 12 threads because of the 30-bit grinding; the vectors are deterministic.
- Only two Johnson proofs were measured; proof size moves by about 500 B between proofs (about 8k gas).
- The last round reuses the 2^20 domain (rate 1/2048). The verifier is one 1,265-line Yul-heavy file.
- #130 certifies a calldata floor of 23,922 B (382,752 gas) for a 128-bit MCA proof with at most 30 grinding bits on
  the deployed schedule; V7 changes the schedule (four rounds, last domain 2^20), so that floor is not applied here
  and its checker was not run on V7. V7 MCA proofs are 35.1 to 36.0 kB.

## Reproduce

Clone the fork at `68ff0c8776e19897488c75dc0c856dbc59ce983d`, `cd baselines/evm-leanpcs-verifier`, then
`node src/soundness.mjs`, `node --test tests/leanpcs-v4.test.mjs tests/leanpcs-v7.test.mjs`, `forge test --no-isolate -vv`
(Foundry with Osaka and solc 0.8.37; `foundry.toml` pins the profile). Regenerating the V7 vectors:
`OMP_NUM_THREADS=12 node src/whir-v7.mjs --suite`.
