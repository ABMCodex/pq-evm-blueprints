# Wave 3 Reproducible 128-Bit Post-Glamsterdam EVM & 6-Kernel Benchmarks

- **Schema:** `benchmark-report.v1` · **Fork:** `glamsterdam` · **Calldata cost:** `16 gas/byte`
- **Soundness Baselines:** `MCA-128` (`128.22` bits, queries `[36, 27, 22]`, `powBits = 22`, `53.3 KB` proof) & `Johnson-128` (`128.61` bits unconditional list-decoding, queries `[56, 45, 37]`, `powBits = 22`, `87.0 KB` proof)
- **Generated:** `2026-12-04T14:57:57.424Z`

## 1. Wave 3 Synthesis World-Record Targets (`>= 128`-Bit Soundness)

| Target Metric | Grand Challenge Target | Measured 128-Bit Baselines | Notes |
| --- | ---: | ---: | --- |
| `targetGasRecord` | **< 1,500,000 block gas** (`23,438` /claim at $B=64$) | `MCA-128`: **6,644,467** ($B^*=266$) · `Johnson-128`: **10,759,524** ($B^*=431$) | `25,955` gas/claim at $B=256$ (`MCA-128`); target achieves $B^* = 61 \le 64$ |
| `targetByteRecord` | **96 B/claim** (`DepClaim96`) | `pr-111`: 3,288 B · `SPHINCS- C13`: 3,704 B | `MCA-128` proof `53,298 B` (`208.77 B`/claim at $B=256$) |
| `targetGateRecord` | **<= 38,399 ANDs** | Upper 38,400 (`pr-10`) / Lower 1,602 (`pr-29`) | `Goal10_KeccakUpper` 24-round `Keccak-f[1600]` (+ `PolyRMFE 32 d` below `53`) |

## 2. 128-Bit Batch Scaling ($B \in \{1, 4, 8, 16, 32, 64, 128, 256, 512\}$)

| Batch $B$ | ECDSA /tx | `W3-A` Wallet 1-of-1 | `MCA-128` Block Gas | `MCA-128` /claim | `Johnson-128` /claim | Wave 3 Target (`1.5M`) /claim | `leanSTARK` Floor |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 4,160 | 283,775 | 6,644,467 | **6,644,467** | 10,759,524 | 1,500,000 | 4,000 |
| 4 | 4,160 | 283,775 | 6,644,467 | **1,661,117** | 2,689,881 | 375,000 | 4,000 |
| 8 | 4,160 | 283,775 | 6,644,467 | **830,559** | 1,344,941 | 187,500 | 4,000 |
| 16 | 4,160 | 283,775 | 6,644,467 | **415,280** | 672,471 | 93,750 | 4,000 |
| 32 | 4,160 | 283,775 | 6,644,467 | **207,640** | 336,236 | 46,875 | 4,000 |
| 64 | 4,160 | 283,775 | 6,644,467 | **103,820** | 168,118 | 23,438 | 4,000 |
| 128 | 4,160 | 283,775 | 6,644,467 | **51,910** | 84,059 | 11,719 | 4,000 |
| 256 | 4,160 | 283,775 | 6,644,467 | **25,955** | 42,030 | 5,860 | 4,000 |
| 512 | 4,160 | 283,775 | 6,644,467 | **12,978** | 21,015 | 2,930 | 4,000 |

- **Per-claim on-chain indexing option (`indexApprovedClaims`):** `435` `revm` exec gas + `1,536` calldata gas (`96 B`) = `+1,971` gas/claim when claims are explicitly indexed into transient storage rather than read directly from `tload(0x8288)`.
- **`W3-A` `leanSPHINCS` Yul AA/Multisig Wallet (`4,814 B` runtime):** `283,775` `revm` total gas (`223,135` exec + `60,640` calldata) for standalone `SPHINCS- C13` `1-of-1`, `545,801` gas for `2-of-3`, and **`14,316`–`28,361` wallet-side frame gas** under `EIP-8288` Mode `0x03`.

### Crossover Batch Sizes $B^*$ (`>= 128`-Bit `EIP-8288 + leanPCS` Amortized Verifier Gas)

| Profile & Target Threshold | Exact Crossover $B^*$ | Gas / Claim at $B^*$ | First Grid $B \in \{1..512\}$ |
| --- | ---: | ---: | ---: |
| `MCA-128` Beat `W3-A` Standalone Wallet ($< 283{,}775$ gas) | **$B^* = 24$** | 276,853 | $B = 32$ |
| `MCA-128` Beat Bare `SPHINCS- C13` ($< 127{,}000$ gas) | **$B^* = 53$** | 125,368 | $B = 64$ |
| **`MCA-128` Vitalik Sub-25k Target ($< 25{,}000$ gas)** | **$B^* = 266$** | 24,980 | $B = 512$ |
| `MCA-128` Sub-25k incl. `+1,971` Claim Indexing | **$B^* = 289$** | 24,963 | $B = 512$ |
| **`Johnson-128` Unconditional Sub-25k Target ($< 25{,}000$ gas)** | **$B^* = 431$** | 24,965 | $B = 512$ |
| **Wave 3 Grand Challenge (`1.5M` Block Gas) Sub-25k Target** | **$B^* = 61$** | 24,591 | $B = 64$ |

## 3. `k-of-n` `leanSPHINCS` Multisig Compression (Raw EVM vs 128-Bit `EIP-8288 + leanPCS` + `14,316` Mode `0x03` Frame)

| Multisig | Raw `C13` Bytes | Raw `C13` Gas | `MCA-128` + Frame ($B=64$) | `MCA-128` + Frame ($B=256$) | `MCA-128` + Frame ($B=512$) | Savings vs Raw ($B=256$) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `2-of-3` | 7,568 B | 545,801 | 118,136 | **40,271** | 27,294 | **92.62%** (13.55x) |
| `3-of-5` | 11,432 B | 389,670 | 118,136 | **40,271** | 27,294 | **89.67%** (9.68x) |
| `5-of-9` | 19,192 B | 650,952 | 118,136 | **40,271** | 27,294 | **93.81%** (16.16x) |

## 4. Post-Quantum `2-in-2-out` Privacy Spend (`PqPrivacyPool8288`)

- **Measured `revm` Entrypoints:** `deposit` = `281,216` execution gas; `spend2In2Out` = `138,197` execution gas (settled against `MCA-128` `tload(0x8288)`).

| Mode | Proof + Public Inputs | Compute + Calldata Gas | Glamsterdam State Reservoir | Savings Ratio |
| --- | ---: | ---: | ---: | ---: |
| Standalone PQ STARK | 204,800 B | 8,000,000 | — | 1.00x |
| `MCA-128` ($B=64$) | 256 B | 117,880 | 34,200 | 67.87x |
| `MCA-128` ($B=256$) | 256 B | **40,015** | 34,200 | **199.93x** |
| `MCA-128` ($B=512$) | 256 B | **27,038** | 34,200 | **295.88x** |
| Wave 3 Target `1.5M` ($B=256$) | 256 B | **19,920** | 34,200 | **401.61x** |

## 5. Executed `evm-artifact.v1.json` Profiles

| Artifact ID | Source | Workstream | Runtime Bytes | Entrypoint | Calldata (B) | Compute Gas | Calldata Gas | Total Gas | Passed |
| --- | --- | --- | ---: | --- | ---: | ---: | ---: | ---: | :---: |
| `leansphincs-aa-multisig-v1` | workstream-live | W3-A | 4814 | `validateFrame` | 3790 | 209109 | 60640 | 269749 | PASS |
| `leansphincs-aa-multisig-v1` | workstream-live | W3-A | 4814 | `rotateSigners` | 3795 | 160 | 60720 | 60880 | AWAITING_VECTORS |
| `leansphincs-aa-multisig-v1` | workstream-live | W3-A | 4814 | `setBlockDepsHash` | 33 | 134 | 528 | 662 | AWAITING_VECTORS |
| `leanpcs-whir-koalabear5-8288-128bit-v1` | workstream-live | W3-B | 9520 | `verify8288Batch` | 53444 | 5779031 | 855104 | 6634135 | PASS |
| `leanpcs-whir-koalabear5-8288-128bit-v1` | workstream-live | W3-B | 9520 | `verify8288BatchProfile` | 87172 | 9351266 | 1394752 | 10746018 | PASS |
| `leanpcs-whir-koalabear5-8288-128bit-v1` | workstream-live | W3-B | 9520 | `indexApprovedClaims` | 1604 | 702 | 25664 | 26366 | AWAITING_VECTORS |
| `pq-privacy-pool-8288-v1` | workstream-live | W3-B | 4138 | `deposit` | 36 | 355 | 576 | 931 | AWAITING_VECTORS |
| `pq-privacy-pool-8288-v1` | workstream-live | W3-B | 4138 | `spend2In2Out` | 388 | 3293 | 6208 | 9501 | AWAITING_VECTORS |
| `reference-leanpcs-8288-verifier-v1` | reference-fixture | W3-B | 36 | `verify8288Batch` | 100 | 223 | 1600 | 1823 | PASS |
| `reference-leansphincs-aa-wallet-v1` | reference-fixture | W3-A | 33 | `validateFrame` | 91 | 4513 | 1456 | 5969 | PASS |

## 6. Season 1 GenVM Storage Budget Distribution (`self.records` Escaped UTF-8 Chars)

Scanned **25** unique formal Season 1 bundles (27 total submission+artifact pairs in `/tmp/pnp-launch`):

- **Estimated full record (`formal_statement` included):** `OK <= 42,000`: **12** · `WARNING > 42,000`: **3** · `CRITICAL_WASM_BUG >= 46,048`: **10**
- **Distribution (estimated chars):** min `21,402`, median `44,700`, p90 `66,597`, max `75,154`
- **Base record without `formal_statement`:** `OK`: **22** · `WARNING`: **2** · `CRITICAL_WASM_BUG`: **1** (max `46,851`)

| Bundle Slug | Problem | Artifact (B) | Est. `formal_statement` (B) | Base Record (chars) | Est. Full Record (chars) | GenVM Status |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `furedi-log-form` | `post-quantum-signatures` | 28,958 | 28,007 | 44,634 | 75,154 | `CRITICAL_WASM_BUG` |
| `chain-product-lym-average-cost` | `post-quantum-signatures` | 30,745 | 25,305 | 46,851 | 74,388 | `CRITICAL_WASM_BUG` |
| `mixed-length-layer-encoder` | `post-quantum-signatures` | 28,894 | 26,365 | 45,527 | 74,115 | `CRITICAL_WASM_BUG` |
| `furedi-weighted-pattern` | `post-quantum-signatures` | 24,983 | 24,072 | 40,380 | 66,597 | `CRITICAL_WASM_BUG` |
| `few-time-chain-encodings` | `post-quantum-signatures` | 20,177 | 19,442 | 39,153 | 60,333 | `CRITICAL_WASM_BUG` |
| `explicit-two-time-cover-free-family` | `post-quantum-signatures` | 18,079 | 17,330 | 35,859 | 54,899 | `CRITICAL_WASM_BUG` |
| `leanxmss-code-goals` | `post-quantum-signatures` | 21,006 | 18,277 | 32,837 | 52,333 | `CRITICAL_WASM_BUG` |
| `q-tolerant-all-families-lean` | `post-quantum-signatures` | 24,995 | 14,035 | 35,925 | 51,512 | `CRITICAL_WASM_BUG` |
| `leanvm-transcript-digest-goals` | `verified-ethereum` | 23,553 | 13,034 | 35,343 | 49,217 | `CRITICAL_WASM_BUG` |
| `furedi-chain-few-time-bound` | `post-quantum-signatures` | 17,721 | 16,946 | 30,191 | 48,445 | `CRITICAL_WASM_BUG` |
| `keccak-arithmetization-goals` | `keccak-proving` | 19,985 | 13,913 | 31,062 | 45,920 | `WARNING` |
| `explicit-three-use-encoder` | `post-quantum-signatures` | 16,615 | 15,553 | 28,436 | 45,483 | `WARNING` |
| `keccak-baseline-and-bounds` | `keccak-proving` | 21,832 | 12,432 | 31,703 | 44,700 | `WARNING` |
| `restricted-frontier` | `post-quantum-signatures` | 18,629 | 10,179 | 28,117 | 39,351 | `OK` |
| `average-cost-layer-rigidity` | `post-quantum-signatures` | 14,157 | 13,079 | 24,337 | 38,543 | `OK` |
| `duplex-absorbed-stream-recovery` | `verified-ethereum` | 14,314 | 13,280 | 23,530 | 37,852 | `OK` |
| `block-split-few-time` | `post-quantum-signatures` | 10,125 | 9,658 | 26,494 | 36,993 | `OK` |
| `verification-budget-antichains` | `post-quantum-signatures` | 15,790 | 11,494 | 24,422 | 36,730 | `OK` |
| `furedi-chain-closed-form` | `post-quantum-signatures` | 11,033 | 10,513 | 22,716 | 33,836 | `OK` |
| `explicit-two-use-code` | `post-quantum-signatures` | 12,106 | 11,033 | 21,733 | 33,580 | `OK` |
| `all-layer-average-cost-chord` | `post-quantum-signatures` | 11,074 | 9,670 | 20,282 | 31,020 | `OK` |
| `pure-duplex-stream-recovery` | `verified-ethereum` | 10,481 | 9,780 | 19,227 | 29,833 | `OK` |
| `artifact` | `verified-ethereum` | 7,459 | 6,579 | 18,034 | 25,148 | `OK` |
| `explicit-r-use-encoders` | `post-quantum-signatures` | 5,812 | 5,265 | 18,893 | 24,536 | `OK` |
| `q-tolerant-encoding` | `post-quantum-signatures` | 8,284 | 5,815 | 15,036 | 21,402 | `OK` |

## 7. Six-Kernel Proof Verification Benchmarks (Docker `open-math-full-lean:latest`)

### `pure-duplex-stream-recovery` (`VE.result`, NDJSON export: 6.05 MiB)

| Stage / Kernel | Passed | Wall Time (ms) | Peak RSS (MiB) |
| --- | :---: | ---: | ---: |
| `lean --trust=0` | PASS | 3934.6 | 1702.8 |
| `leanexport` | PASS | 1532.9 | 1610.9 |
| `leanchecker` | PASS | 920.7 | 178.2 |
| `leanchecker-paranoid` | PASS | 821.8 | 75.3 |
| `lean4lean` | PASS | 1039.6 | 95.5 |
| `nanoda` | PASS | 282 | 29.5 |
| `con-leche` | PASS | 4995.3 | 170.7 |
| `con-ron` | PASS | 4633 | 178.0 |

### `keccak-baseline-and-bounds` (`Keccak.result`, NDJSON export: 33.75 MiB)

| Stage / Kernel | Passed | Wall Time (ms) | Peak RSS (MiB) |
| --- | :---: | ---: | ---: |
| `lean --trust=0` | PASS | 12477 | 4360.7 |
| `leanexport` | PASS | 2978.2 | 2116.3 |
| `leanchecker` | PASS | 12689.2 | 2310.3 |
| `leanchecker-paranoid` | PASS | 18293.3 | 2699.6 |
| `lean4lean` | PASS | 17892.9 | 2228.0 |
| `nanoda` | PASS | 10517.8 | 644.6 |
| `con-leche` | PASS | 26122 | 2045.4 |
| `con-ron` | PASS | 30068.5 | 3308.0 |

