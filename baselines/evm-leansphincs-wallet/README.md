# W3-A Baseline: 3-Mode `leanSPHINCS` Yul AA & `k-of-n` Multisig EVM Wallet

Zero-overhead Yul account-abstraction and `k-of-n` threshold multisig wallet (`runtimeByteLength = 4,814` bytes, `initcode = 4,900` bytes, compiled with `solc 0.8.37 --strict-assembly`) designed for Ethereum's Post-Quantum Account Infrastructure (`PQAI` / `EIP-8141` / `FOCIL` / `EIP-8288`).

## Included Baseline Files

- `src/wallet.yul` — Executable Yul runtime & constructor enforcing irreversible `SETCODEFROM` (`permanentFlag == 0x01`), 2D parallel replay-protected nonce lanes, `FOCIL`-isolated `VERIFY` storage reads, and three forward-compatible authentication modes.
- `lean/WalletSpec.lean` — `Policy v7` Lean 4.36 specification and refinement blueprint (`EthLib.Execution.Evm` + `EthLib.Cryptography.Sphincs`), decomposing opcode-level verification into 7 composable Blueprint DAG nodes (`W3A.Spec` through `W3A.MainRefinement`).
- `artifacts/leansphincs-wallet.evm-artifact.v1.json` — Canonical `evm-artifact.v1` descriptor with compiled `initcodeHex`, `runtimeHex`, storage layout, and gas breakdown.
- `artifacts/vectors.json` — Deterministic cryptographic test vectors across `SPHINCS-` `C13` (`1-of-1` and `2-of-3`), `EthLib` `leanSPHINCS` (`515` permutations), `EIP-8504`, and `EIP-8288` Mode `0x03`.

## Verified Glamsterdam / `revm` Gas Profile (`16` gas/byte Calldata)

| Mode & Configuration | `revm` Execution Gas | Calldata Bytes | Calldata Gas (`16`/B) | Total Gas | `FOCIL` Storage Isolated |
| --- | ---: | ---: | ---: | ---: | :---: |
| **Mode `0x01`: `SPHINCS- C13` (`1-of-1`)** | `223,135` (`209,109` compute + Glamsterdam reservoir) | `3,790` B | `60,640` | **`283,775`** | Yes |
| **Mode `0x01`: `SPHINCS- C13` (`2-of-3`)** | `423,305` | `7,656` B | `122,496` | **`545,801`** | Yes |
| **Mode `0x01`: `EthLib leanSPHINCS` (`1-of-1`, `515` perms)** | `277,107` | `7,824` B | `125,184` | **`402,291`** | Yes |
| **Mode `0x02`: Native `EIP-8504` Proof Frame** | `27,350` | `156` B | `2,496` | **`29,846`** | Yes |
| **Mode `0x03`: `EIP-8288` Merkle Witness ($B=16$)** | `11,372` | `184` B | `2,944` | **`14,316`** | Yes |
| **Mode `0x03`: `EIP-8288` Direct Slice ($B=1$)** | `27,545` | `51` B | `816` | **`28,361`** | Yes |

*Note:* Mode `0x03` reports the **wallet-side `VERIFY` frame gas** (`14,316`–`28,361` gas) reading `tload(0x8288)` after block-level `LeanPcs8288Verifier` settlement (`6,644,467` block gas under `MCA-128`, crossing `< 25,000` verifier gas/claim at $B^* = 266$; `10,759,524` block gas under `Johnson-128`, $B^* = 431$).

## Open Wave 3 Blueprint Nodes (`lean/WalletSpec.lean`)

1. `W3A.PreimageInjectivity` — Exact byte-level injectivity and cross-mode / cross-chain domain separation of the 83-byte `0x8141` `TxSignPreimage` and 96-byte `DepClaim96`.
2. `W3A.KeccakScratchpad` — `EthLib.Execution.Evm` memory-safety and zero-clobber refinement of the `0x00..0x3bf` Keccak-256 scratchpad.
3. `W3A.WotsPlusCLoop` — Bytecode loop equivalence for parameterized `WOTS+C` (`(w=8, v=43, T=151)` `C13` and `(w=4, v=64, T=128)` `EthLib`).
4. `W3A.ForsPlusCLoop` — Bytecode loop equivalence for `FORS+C` forced-zero bit extraction and `EthLib` `24 × 10` `FORS`.
5. `W3A.MultisigAndRotation` — Strictly increasing signer-index threshold soundness and epoch-monotonic `rotateSigners` authorization.
6. `W3A.FocilStorageIsolation` — Proof that `validateFrame` touches exclusively account-local slots (`0x00`, `0x01`, `keccak256(lane, 0x02)`) and `tload(0x8288)` with zero `BALANCE`/`EXTCODESIZE`/`BLOCKHASH`/`COINBASE`/`TIMESTAMP` opcodes.
7. `W3A.MainRefinement` (`Wave3.Wallet.validateFrame_refines_spec`) — End-to-end `EthLib.Execution.Evm.runFrame` refinement of the 4,814-byte `runtimeHex`.
