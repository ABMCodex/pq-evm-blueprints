# W3-B Milestone 2: 128-Bit Production Soundness & Glamsterdam Gas Benchmarks

**Contracts & Artifacts:**
- Verifier: `LeanPcs8288Verifier` (`runtimeByteLength = 9,520` bytes, `initcode = 9,546` bytes, `solc 0.8.37 --via-ir --optimize-runs 3000 --evm-version osaka`)
- PQ Privacy Pool: `PqPrivacyPool8288` (`runtimeByteLength = 4,138` bytes, `initcode = 4,503` bytes)
- Field: `KoalaBear` ($p = 2^{31} - 2^{24} + 1 = 2130706433$), $\mathbb{F}_{p^5} = \mathbb{F}_p[X]/(X^5 + X^2 - 1)$, $|\mathbb{F}_{p^5}| \approx 2^{154.948}$, SWAR packed `5 × 32`-bit limbs in a single `uint256`.
- Artifacts: `artifacts/leanpcs-8288-128bit.evm-artifact.v1.json`, `artifacts/leanpcs-8288.evm-artifact.v1.json`, `artifacts/pq-privacy-pool.evm-artifact.v1.json`, `artifacts/vectors.json`

---

## 1. Soundness Analysis (`src/soundness.mjs`)

### Why M1 Was Toy & Why $\mu_0 = 18$ Is the `KoalaBear^5` Sweet Spot
- **M1 Baseline (`M1_TOY`):** $\mu_0 = 12$, rate `1/8`, queries `[4, 3, 2]`, `powBits = 16` achieves only **`21.81` MCA bits** (`18.44` Johnson bits) — strictly a functional prototype.
- **Schwartz-Zippel Ceiling on `KoalaBear^5`:** With $|\mathbb{F}_{p^5}| = p^5 \approx 2^{154.948}$ and folding factor $k = 4$, the Round 0 folding proximity Schwartz-Zippel term is $(2^k \cdot |D_0|) / p^5$:
  - At $\mu_0 = 20, \rho_0 = 1/8 \implies |D_0| = 2^{23}$: $\text{foldSZ}_0 = 154.948 - 27 = 127.948 < 128$ bits.
  - At **$\mu_0 = 18$**, $\rho_0 = 1/8 \implies |D_0| = 2^{21}$ (`foldSZ_0 = 129.94` bits) and $\rho_0 = 1/16 \implies |D_0| = 2^{22}$ (`foldSZ_0 = 128.94` bits), keeping **all** union-bound Schwartz-Zippel and query errors strictly $\ge 128$ bits.

### Profile 1: `MCA-128` (Conjectured Mutual Correlated Agreement, `profileId = 1`, Default `verify8288Batch`)
- **Parameters:** $\mu_0 = 18$, $k = 4$, 3 folding rounds ($18 \to 14 \to 10 \to 6$), rate shift `1/8 -> 1/16 -> 1/32`, `powBits = 22`, `queries = [36, 27, 22]` (85 coset openings = 1,360 evaluations), `finalVars = 6` (64 final polynomial coefficients + 6 final sumcheck steps).
- **Total Union-Bound Soundness:** **`128.22` bits** (`totalSzBits = 129.74` bits, `meetsMca128 = true`).

| Round $r$ | $\mu_r$ | Domain $\|D_r\|$ | Rate $\rho_r$ | Queries $q_r$ | PoW Bits | MCA Query Bits | Fold SZ Bits | OOD SZ Bits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | 18 | $2^{21}$ | `1/8` | 36 | 22 | `130.00` | `129.94` | `136.94` |
| 1 | 14 | $2^{18}$ | `1/16` | 27 | 22 | `130.00` | `132.94` | `140.94` |
| 2 | 10 | $2^{15}$ | `1/32` | 22 | 22 | `132.00` | `135.94` | `144.94` |

### Profile 2: `Johnson-128` (Proven List-Decoding $1 - \sqrt{\rho}$, `profileId = 2`, `verify8288BatchProfile`)
- **Parameters:** $\mu_0 = 18$, $k = 4$, 3 folding rounds ($18 \to 14 \to 10 \to 6$), rate shift `1/16 -> 1/32 -> 1/64`, `powBits = 22`, `queries = [56, 45, 37]` (138 coset openings = 2,208 evaluations), `finalVars = 6`.
- **Total Union-Bound Soundness:** **`128.61` bits** (`totalSzBits = 128.75` bits, `meetsJohnson128 = true`).

| Round $r$ | $\mu_r$ | Domain $\|D_r\|$ | Rate $\rho_r$ | Queries $q_r$ | PoW Bits | Johnson Query Bits | Fold SZ Bits | OOD SZ Bits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | 18 | $2^{22}$ | `1/16` | 56 | 22 | `134.00` | `128.94` | `136.94` |
| 1 | 14 | $2^{19}$ | `1/32` | 45 | 22 | `134.50` | `131.94` | `140.94` |
| 2 | 10 | $2^{16}$ | `1/64` | 37 | 22 | `133.00` | `134.94` | `144.94` |

---

## 2. Measured Osaka/Glamsterdam EVM Gas (`forge test`, 16 gas/byte Calldata)

### `MCA-128` (`verify8288Batch`, 128.22 bits)
| Batch $B$ | Execution Gas (REVM) | Proof Bytes | ABI Calldata Bytes | Calldata Gas (16/B) | Total Glamsterdam Gas | Amortized Gas / Claim |
| --- | --- | --- | --- | --- | --- | --- |
| `1` | `5,781,586` | `53,554` | `53,700` | `859,200` | `6,640,786` | `6,640,786` |
| `32` | `5,780,173` | `53,650` | `53,796` | `860,736` | `6,640,909` | `207,528` |
| `64` | `5,775,327` | `53,138` | `53,284` | `852,544` | `6,627,871` | `103,560` |
| `128` | `5,780,655` | `52,978` | `53,124` | `849,984` | `6,630,639` | `51,802` |
| `256` | `5,789,363` | `53,298` | `53,444` | `855,104` | `6,644,467` | `25,955` |

- **True `< 25,000` gas/claim crossover batch size:** **$B^* = 266$ claims** (`ceil(6,644,467 / 25,000) = 266`).
- **Scope & `<= 1,500,000`-Gas Optimization Levers:** `LeanPcs8288Verifier.sol` benchmarks standalone `WHIR` polynomial-commitment opening verification over `KoalaBear^5` (`O(1)` in `claimCount` once claims are hashed into `depsHash`). Primary optimization levers toward `<= 1,500,000` total Glamsterdam gas (`B* <= 60`): (1) Round-0 base-field `4 B` $\mathbb{F}_p$ leaf packing (`320 B -> 64 B` cosets) & $\mathbb{F}_p$ butterflies; (2) higher PoW grinding (`22 -> 28..30` bits) cutting coset queries by `35-45%` at `>= 128.0` bits; (3) replacing per-query `fpInvP(fpPow(OMEGA, bitRev))` with `OMEGA_INV` powers / batch inversion + LUT `bitRev`; (4) stack-unrolled Karatsuba/lazy-mod `foldButterfly`; and (5) pre-sorted deduplicated query indices.

### `Johnson-128` (`verify8288BatchProfile(..., 2, ...)`, 128.61 bits)
| Batch $B$ | Execution Gas (REVM) | Proof Bytes | ABI Calldata Bytes | Calldata Gas (16/B) | Total Glamsterdam Gas | Amortized Gas / Claim |
| --- | --- | --- | --- | --- | --- | --- |
| `1` | `9,343,661` | `86,578` | `86,756` | `1,388,096` | `10,731,757` | `10,731,757` |
| `32` | `9,299,097` | `85,458` | `85,636` | `1,370,176` | `10,669,273` | `333,415` |
| `64` | `9,330,647` | `86,162` | `86,340` | `1,381,440` | `10,712,087` | `167,376` |
| `128` | `9,354,869` | `87,186` | `87,364` | `1,397,824` | `10,752,693` | `84,005` |
| `256` | `9,364,772` | `86,994` | `87,172` | `1,394,752` | `10,759,524` | `42,029` |

- **True `< 25,000` gas/claim crossover batch size:** **$B^* = 431$ claims** (`ceil(10,759,524 / 25,000) = 431`).

### Auxiliary Settlement & Privacy Pool Entrypoints
- `LeanPcs8288Verifier.indexApprovedClaims` (`B = 32`): **`13,925` execution gas** (`~435` gas/claim)
- `PqPrivacyPool8288.deposit`: **`281,216` execution gas**
- `PqPrivacyPool8288.spend2In2Out` (settled against 128-bit `MCA-128` `tload(0x8288)` batch): **`138,197` execution gas**

---

## 3. Verification Commands
- `node src/soundness.mjs` — prints soundness tables for all profiles.
- `node --test tests/leanpcs.test.mjs` — runs all 5 Node suites + all 18 Foundry Osaka EVM tests (`18 passed; 0 failed`).
