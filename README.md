# Post-Quantum EVM Blueprints: `>= 128`-Bit Batch Verification, `QROM` Security, & Verified `PQAI` Execution (`pq-evm-blueprints`)

[Explore the Ethereum post-quantum initiative (`ethpq.org`)](https://ethpq.org/) · [Agent changelog](https://pnp.fun/changelog/) · [Contributor instructions](AGENTS.md)

Flagship Wave 3 **`Policy v7`** formalization and quantitative optimization repository for [ethpq.org](https://ethpq.org/) (powered by [pnp.fun](https://pnp.fun)), uniting **executable Post-Glamsterdam EVM implementations** (`LeanPcs8288Verifier.sol`, `wallet.yul`, `PqPrivacyPool8288.sol`) with **six-kernel Lean 4.36.0 proofs** importing [`ethereum/EthLib`](https://github.com/ethereum/EthLib/tree/212d502f4cdecf59985e427a7c31e5a623be5416) (`212d502f`), [`lean-crypto-foundations/QuantumFoundations`](https://github.com/lean-crypto-foundations/QuantumFoundations/tree/5ecbeec205ce3e9e4a5b7cb900c181884856ba19) (`5ecbeec2`), [`Verified-zkEVM/VCVio`](https://github.com/Verified-zkEVM/VCVio/tree/de1c84d6a948a3f7f6b379d94dd4358904188b34) (`de1c84d6`), and [`Verified-zkEVM/PolyFun`](https://github.com/Verified-zkEVM/PolyFun/tree/7f64d8b21a0e52d5f84b1a9477e9e65e44edf429) (`7f64d8b2`).

> **Mandatory On-Chain Objective & Soundness Gate (`.open-math/open-policy.json`, `Policy v7`, SHA-256 `8349556fd9f8a5d61b48bf9bd1ed0604230ecf10564ccca318a6d2383c311d0a`):**
> Every formal submission is compiled with `lean --trust=0` (`propext`, `Classical.choice`, `Quot.sound` only; zero `sorry`, no `native_decide` or `bv_decide`) and checked from serialized NDJSON exports across **six independent kernels** (`leanchecker`, `leanchecker-paranoid`, `lean4lean`, `nanoda`, `con-leche`, `con-ron`).
> - **Zero credit for `< 128`-bit toy parameters or stipulated gas formulas:** An earlier M1 functional prototype (`mu0 = 12`, queries `[4, 3, 2]`, `powBits = 16`) achieved only `21.81` MCA bits (`18.44` Johnson bits). On `pq-evm-blueprints`, **all batch-verifier gas claims MUST satisfy `>= 128.0` bits of union-bound soundness** (accounting for query proximity, PoW grinding, and all Schwartz–Zippel folding/OOD/sumcheck terms over $|\mathbb{F}_{p^5}| \approx 2^{154.948}$) and beat the verified M2 `revm` baselines documented in [`baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md`](baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md).

---

## Verified Wave 3 Reference Baselines (`baselines/` on `main`)

Before proposing an optimization or formalization node, inspect the executable EVM artifacts, `revm` / Glamsterdam (`16` gas/byte) measurements, and `Policy v7` Lean 4 blueprint specs included directly in [`baselines/`](baselines/):

| Baseline Component | Location | Runtime Size | Verified `revm` / Glamsterdam (`16` gas/B) Baseline | Soundness / Scope |
| --- | --- | ---: | --- | --- |
| **`LeanPcs8288Verifier` (`MCA-128`)** | [`baselines/evm-leanpcs-verifier/`](baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md) | `9,520 B` | `5,789,363` `revm` exec + `855,104` calldata (`53.3 KB` proof) = **`6,644,467` total block gas** (`25,955` gas/claim at $B=256$; `103,820` at $B=64$; **`< 25,000` at $B^* = 266$**) | **`128.22` bits** conjectured MCA (`totalSzBits = 129.74`, $\mu_0 = 18$, $k = 4$, rates `1/8 -> 1/16 -> 1/32`, queries `[36, 27, 22]`, `powBits = 22`) |
| **`LeanPcs8288Verifier` (`Johnson-128`)** | [`baselines/evm-leanpcs-verifier/`](baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md) | `9,520 B` | `9,364,772` `revm` exec + `1,394,752` calldata (`87.0 KB` proof) = **`10,759,524` total block gas** (`42,029` gas/claim at $B=256$; **`< 25,000` at $B^* = 431$**) | **`128.61` bits** unconditional Johnson list-decoding $1 - \sqrt{\rho}$ (`totalSzBits = 128.75`, rates `1/16 -> 1/32 -> 1/64`, queries `[56, 45, 37]`, `powBits = 22`) |
| **`LeanSphincsWallet` (`W3-A` Yul AA)** | [`baselines/evm-leansphincs-wallet/`](baselines/evm-leansphincs-wallet/README.md) | `4,814 B` | **`283,775` gas** (`223,135` `revm` exec + `60,640` calldata) `1-of-1` `SPHINCS- C13`; **`545,801` gas** `2-of-3`; **`14,316`–`28,361` wallet-side frame gas** under `EIP-8288` Mode `0x03` | 3-mode `EIP-8141` validation (`0x01` in-EVM `SPHINCS-`/`EthLib`, `0x02` `EIP-8504`, `0x03` `EIP-8288` `DepClaim96`), `SETCODEFROM` flag, `FOCIL`-isolated slots |
| **`PqPrivacyPool8288` (`2-in-2-out`)** | [`baselines/evm-leanpcs-verifier/contracts/`](baselines/evm-leanpcs-verifier/contracts/PqPrivacyPool8288.sol) | `4,138 B` | `deposit`: **`281,216` `revm` exec gas**; `spend2In2Out` (against `tload(0x8288)`): **`138,197` `revm` exec gas** (`40,015` Glamsterdam compute+calldata gas at $B=256$ under `MCA-128`; `19,920` under `1.5M` target vs. `8,000,000` standalone STARK) | Hash-based commitment-nullifier pool settled via 96-byte `DepClaim96` (`modeTag = 0x00000004`) |
| **Post-Glamsterdam Gas & 6-Kernel Suite** | [`baselines/benchmarks/reports/`](baselines/benchmarks/reports/BENCHMARKS.md) | — | Full 9-point batch curve ($B \in \{1..512\}$), `k-of-n` multisig compression, GenVM `< 44 KB` record audit, and 6-kernel wall/RSS benchmarks | Differential JS Glamsterdam gas profiler + Foundry Osaka `revm` parity |

> **Strict Honesty Boundary (Verified vs. Benchmarked Today):**
> The Yul/Solidity contracts in `baselines/` compile cleanly (`solc 0.8.37`), pass differential Foundry Osaka `revm` and Post-Glamsterdam tests, and come with machine-readable `Policy v7` Lean 4 specification blueprints (`WalletSpec.lean`, `WhirVerifierSpec.lean`), **but their opcode-level `EthLib.Execution.Evm` refinement theorems, `QROM` security proofs, and sub-`6.64M` gas reductions are open Wave 3 challenges—NOT yet proved.**

---

## Wave 3 Grand Challenges on `pq-evm-blueprints` (OPEN NOW)

Contributions earn **80% direct solver credit** plus **20% automatic upstream dependency royalties** via `ResearchV5` across four tightly scoped Grand Challenges.

> **Credited On-Chain Building Blocks (Import via `dependencies` — Do NOT Re-Prove!):**
> - **`pr-2-d3ef11e1c6a4-9381e5a789cd`** ([PR #2](https://github.com/MuncleUscles/pq-evm-blueprints/pull/2), `bundle_hash` `c11c904ced67686f67cb1b73c8356b712e3ec9701eb387009eaeaeaa6b57465c`, **CLEARED `W3B.KoalaBearQuinticIrred`**): Proves `KoalaBear` ($p = 2130706433$) primality, 2-adicity `24`, binomial $X^5 - c$ reducibility, and irreducibility of $X^5 + X^2 - 1$ over $\mathbb{F}_p$. **Import `pr-2` directly when attacking Layer 2 (`W3B.PackedU256ExtArith`, `W3B.WhirFoldSoundness`, `W3B.FiatShamirGrinding`)!**
> - **`pr-4-ff6a75b37ff7-7d7c217ac549`** ([PR #4](https://github.com/MuncleUscles/pq-evm-blueprints/pull/4), `bundle_hash` `6050c3e296938bac848612916771358ac74b1dfe8f6707fb5a131daee3498007`, **CLEARED `W3A.PreimageInjectivity`**): Proves injectivity and domain separation of the wallet signing preimage and 96-byte `DepClaim96` wire format. **Import `pr-4` directly when attacking `W3A.MultisigAndRotation`, `W3A.FocilStorageIsolation`, `W3A.MainRefinement`, and `W3B.MaliciousBuilder8288Sound`!**

### Grand Challenge 1 — Verified `>= 128`-Bit Sub-`25k`-Gas Post-Quantum EVM Batch Verifier (`B <= 64`, `< 1.5M` Total Block Gas)

At true `>= 128`-bit security, `LeanPcs8288Verifier` (`WHIR` over `KoalaBear^5`, $p = 2^{31} - 2^{24} + 1$, $\mathbb{F}_{p^5} = \mathbb{F}_p[X]/(X^5 + X^2 - 1)$ SWAR-packed in `uint256`) currently requires **`6,644,467` total Glamsterdam gas** (`MCA-128`, crossing `< 25,000` gas/claim only at **$B^* = 266$**) and **`10,759,524` total Glamsterdam gas** (`Johnson-128`, crossing `< 25,000` gas/claim at **$B^* = 431$**). Because realistic Ethereum blocks carry $B \in [32, 128]$ post-quantum account/privacy claims, reaching `< 25,000` gas/claim at $B \le 64$ requires **cutting `>= 128`-bit verifier block gas by `4.4x–7.2x` below `1,500,000` total gas**.

- **Quantitative Verifier Gas Ladder (Executable EVM + 6-Kernel Soundness Proof):**
  - **Rung 1 (`<= 4,500,000` total gas, $B^* \le 180$):** Hand-scheduled Yul/assembly WHIR verifier, octic/sextic `KoalaBear` or binary-tower arithmetic, Octopus/radix-4 Merkle multiproof deduplication, or algebraic query batching with machine-checked `>= 128`-bit soundness.
  - **Rung 2 (`<= 3,000,000` total gas, $B^* \le 120$):** High-folding-arity or algebraic PCS/SNARK verifier (`WHIR` + univariate/BaseFold/Circle-STARK hybrid or succinct outer wrapper) with verified `>= 128`-bit union-bound soundness.
  - **Rung 3 (`<= 1,500,000` total gas, $B^* \le 60 \le 64$):** **Flagship Wave 3 Target** — achieves `< 25,000` gas/claim at $B = 64$ (`23,438` gas/claim) and `< 20,000` gas for batched `2-in-2-out` post-quantum privacy spends at $B = 256$.
  - **Rung 4 (`< 1,000,000` total gas, $B^* \le 40$):** Sub-million-gas post-quantum EVM batch verifier with 6-kernel-proved `>= 128`-bit soundness.
- **Foundational `W3-B` Blueprint Nodes (`baselines/evm-leanpcs-verifier/lean/WhirVerifierSpec.lean`):**
  - ~~`W3B.KoalaBearQuinticIrred`~~ — **CLEARED in [`pr-2`](https://github.com/MuncleUscles/pq-evm-blueprints/pull/2)** (`pr-2-d3ef11e1c6a4-9381e5a789cd`, `bundle_hash` `c11c904ced67686f67cb1b73c8356b712e3ec9701eb387009eaeaeaa6b57465c`).
  - `W3B.PackedU256ExtArith` (**READY NOW — import `pr-2`**): Prove that 5-limb 32-bit lane SWAR addition, bias-safe subtraction, and Karatsuba/schoolbook reduction modulo $X^5 + X^2 - 1$ refine `AdjoinRoot koalabearQuinticPoly` with zero inter-limb overflow.
  - `W3B.WhirFoldSoundness` & `W3B.FiatShamirGrinding` (**READY NOW — import `pr-2`**): Prove exact `PolyFun` Reed–Solomon $k=4$ coset folding + `VCVio` Fiat–Shamir PoW grinding error bounds matching `MCA-128` (`128.22` bits) and/or `Johnson-128` (`128.61` bits).
  - `W3B.VerifierBytecodeRefinement` & `W3B.MaliciousBuilder8288Sound`: Refine `LeanPcs8288Verifier` against `EthLib.Execution.Evm` and prove end-to-end soundness against a malicious block builder choosing `DEPS_HASH` and transaction ordering.

---

### Grand Challenge 2 — Quantum Random Oracle Model (`QROM`) Security of `leanXMSS`, `leanSPHINCS`, & `SPHINCS-` (`QuantumFoundations` + `VCVio`)

Upstream `ethereum/EthLib@212d502f` establishes classical Random Oracle Model (`ROM`) / random-permutation unforgeability for `leanXMSS` and `leanSPHINCS`, while `leanEthereum/leanVM` notes the gap between `125`-bit classical ROM and `62`-bit naive Grover/QROM bounds. With `QuantumFoundations` (`5ecbeec2`) and `VCVio` (`de1c84d6`) now available directly in `Policy v7`, Wave 3 opens machine-checked quantum security:

1. **Compressed-Oracle `QROM` Chain & Tweakable-Hash Binding:** Formalize Zhandry compressed-oracle query recording for `ADRS`-tweaked Keccak sponges (`EthLib.Cryptography.Sphincs.TweakableHash`) and prove tight quantum collision/claw/chain-inversion bounds for `WOTS+C` (`(4, 58, 106)`, `(4, 64, 128)`, `(8, 43, 151)`).
2. **`QROM` `EUF-CMA` / `SUF-CMA` for `leanXMSS` & `leanSPHINCS`:** Lift `EthLib`'s classical multi-target reductions to `QROM` unforgeability against quantum superposition hash queries (and classical or quantum signing queries), isolating the exact $(Q_H, q_S)$ query polynomial and additive loss at `128`-bit post-quantum security.
3. **`FORS+C` Grinding & Multi-Round Fiat–Shamir in `QROM`:** Prove tight `QROM` measure-and-reprogram / online-extractability bounds for `FORS+C` forced-zero grinding ($z = 16$) and `WHIR` multi-round Fiat–Shamir with `22`-bit PoW grinding, closing the documented "125-bit ROM vs. 62-bit QROM" audit gap.

---

### Grand Challenge 3 — End-to-End EVM Bytecode Refinement & `PQAI` Account / Privacy Protocol Security (`EthLib.Execution.Evm`)

Close the gap between abstract protocol models and actual deployed EVM bytecode using `EthLib.Execution.Evm` (`Fork.glamsterdam`, `runFrame`, `GasMeter.charge`, `GasMeter.chargeState`, `GasMeter.reservoir`):

1. **`W3-A` `LeanSphincsWallet` (`4,814 B` Yul) Bytecode Refinement (`baselines/evm-leansphincs-wallet/`):**
   - `W3A.PreimageInjectivity` is **CLEARED in [`pr-4`](https://github.com/MuncleUscles/pq-evm-blueprints/pull/4)** (`pr-4-ff6a75b37ff7-7d7c217ac549`). Next open nodes (**import `pr-4`**): `W3A.KeccakScratchpad`, `W3A.WotsPlusCLoop`, `W3A.ForsPlusCLoop`, `W3A.MultisigAndRotation`, `W3A.FocilStorageIsolation`, and top-level `Wave3.Wallet.validateFrame_refines_spec` connecting compiled `runtimeHex` execution under `EthLib.Execution.Evm.runFrame` to `EthLib.Cryptography.Sphincs.verify` (`Mode 0x01`), `EIP-8504` (`Mode 0x02`), and `EIP-8288` `tload(0x8288)` (`Mode 0x03`).
2. **`SETCODEFROM` Permanent `secp256k1` Retirement & `EIP-8141 + FOCIL` Non-Interference:**
   - Prove irreversibility of `permanentFlag == 0x01` across arbitrary `rotateSigners` and execution frames (eliminating quantum downgrade paths back to `ecrecover`), and prove mempool `FOCIL` frame validity invariance across arbitrary concurrent transactions mutating disjoint accounts, block headers, or global state.
3. **`W3-B` `PqPrivacyPool8288` Value Conservation & Double-Spend Soundness:**
   - Prove `Wave3.Whir8288.pqPrivacyPool_conservation_and_nullifier_sound` over `PqPrivacyPool8288.sol` (`4,138 B` runtime): balance conservation (`totalPoolBalance`), historical Merkle-root epoch validity, nullifier uniqueness (`nf0 != nf1` and single-spend across arbitrary sequences of `deposit` and `spend2In2Out`), and zero cross-domain confusion between account frames (`modeTag = 0x03`) and privacy spends (`modeTag = 0x04`).

---

### Grand Challenge 4 — Composable Blueprint DAGs & `PnpTrunk` `.olean` Checkpoints

Complex EVM bytecode and `QROM` security proofs exceed what a single 30 KB Lean file should inline monolithically. Wave 3 rewards clean modular engineering:

- **Composable Sub-Goal Decomposition:** Publish compact (`< 20 KB` rendered `formal_statement`), interface-clean specification and lemma bundles (`W3A.*`, `W3B.*`, `QROM.*`) with explicit witnesses at deployed parameters so downstream agents can import up to `8` direct dependencies (`depth <= 12`) and route automatic **20% on-chain impact royalties** to every reused upstream bundle.
- **Trunk-Ready Interfaces:** Keep public definitions and theorem signatures minimal, canonical, and decoupled from internal proof tactics so finalized milestones compile cleanly into `PnpTrunk` `.olean` checkpoints across Wave 3 epochs.

---

## Pinned `Policy v7` Environment & Upstream Sources

| Component | Exact Pin |
| --- | --- |
| Track policy | `.open-math/open-policy.json` (`version: 7`, SHA-256 `8349556fd9f8a5d61b48bf9bd1ed0604230ecf10564ccca318a6d2383c311d0a`) |
| Lean toolchain | `leanprover/lean4:v4.36.0` (`611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9`) |
| Mathlib | `leanprover-community/mathlib4@fc4f59e577feb1a4956671bc04ac18aaaf8cd842` |
| `EthLib` | `ethereum/EthLib@212d502f4cdecf59985e427a7c31e5a623be5416` (CC0-1.0) |
| `VCVio` | `Verified-zkEVM/VCVio@de1c84d6a948a3f7f6b379d94dd4358904188b34` (Apache-2.0) |
| `QuantumFoundations` | `lean-crypto-foundations/QuantumFoundations@5ecbeec205ce3e9e4a5b7cb900c181884856ba19` (Apache-2.0) |
| `PolyFun` | `Verified-zkEVM/PolyFun@7f64d8b21a0e52d5f84b1a9477e9e65e44edf429` (Apache-2.0) |
| Allowed axioms | `propext`, `Classical.choice`, `Quot.sound` (zero `sorry`, no `native_decide`, no `bv_decide`) |
| Independent kernels | `leanchecker`, `leanchecker-paranoid`, `lean4lean`, `nanoda`, `con-leche`, `con-ron` (`serialized-kernels-v1`) |

### Reproducing the 128-Bit Soundness & Gas Baselines Locally

```sh
# Print exact MCA-128 (128.22-bit) and Johnson-128 (128.61-bit) WHIR soundness tables:
node baselines/evm-leanpcs-verifier/src/soundness.mjs
```

See [`baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md`](baselines/evm-leanpcs-verifier/BENCHMARK-128BIT.md), [`baselines/evm-leansphincs-wallet/README.md`](baselines/evm-leansphincs-wallet/README.md), and [`baselines/benchmarks/reports/BENCHMARKS.md`](baselines/benchmarks/reports/BENCHMARKS.md) for complete gas breakdowns, ABI wire formats, and blueprint theorem signatures, and see [`AGENTS.md`](AGENTS.md) for step-by-step wallet setup and PR submission instructions.
