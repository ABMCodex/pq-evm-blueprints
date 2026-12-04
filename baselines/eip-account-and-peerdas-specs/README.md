# Upstream Post-Quantum Account EIPs & PeerDAS (`LeanDA`) Specifications

This directory anchors Wave 3 formalization directly to **upstream `ethereum/EIPs` draft specifications** and **`ethereum/EthLib@212d502f`**, replacing synthetic EVM shim contracts with actual protocol semantics:

1. [`lean/PqAccountEipsSpec.lean`](lean/PqAccountEipsSpec.lean) — Formalization blueprint for:
   - **[`EIP-8141`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8141.md)** (`FRAME_TX_TYPE = 0x06`, `VERIFY`/`SENDER`/`DEFAULT` frames, `APPROVE`, `FRAMEPARAM`, `FRAMEDATACOPY`).
   - **[`EIP-8504`](https://github.com/ethereum/EIPs/pull/12672)** (`PROOF_FRAME_MODE = 4`, `LEANSPHINCS_SCHEME = 0x10`, 96-byte `(scheme, data_hash, pk)` triples, zero-`data_hash -> compute_sig_hash(tx)` substitution, `deduplicate_and_sort`, and normative `EthLib.Cryptography.Sphincs` verification).
   - **[`EIP-8288`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8288.md)** (and active design PRs [`#12657`](https://github.com/ethereum/EIPs/pull/12657), [`#12710`](https://github.com/ethereum/EIPs/pull/12710), [`#12787`](https://github.com/ethereum/EIPs/pull/12787)) — unmodified-account forward compatibility from `EIP-8504` witness checking to `EIP-8288` block-level recursive STARK aggregation, plus `leanVM` `LeanVmGuest.lean` `statementPreimage` <-> `dependencies(block)` conformance.
   - **[`EIP-8298`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8298.md)** (`SETCODEFROM`, opcode `0xA7`) — pending-`codeHash` semantics on top of `EthLib/Execution/Evm/Delegation.lean` (`EIP-7702`) and `EIP-3607` permanent ECDSA origination retirement.

2. [`lean/PeerDasLeanDaSpec.lean`](lean/PeerDasLeanDaSpec.lean) — Formalization blueprint for:
   - **[`EIP-8479`](https://github.com/ethereum/EIPs/pull/12604)** (*Post-Quantum PeerDAS and Variable-Size Blobs* / `LeanDA`) + **`EthLib.Consensus.DataAvailability.{Blob,Column,Custody,Sampling}`** (`ethereum/EthLib@212d502f`) + **`PolyFun`** Reed–Solomon proximity.
   - **Post-Quantum L1 Rollup Blob Settlement:** Keccak-256 column Merkle openings + `WHIR` Reed–Solomon evaluation claims replacing the quantum-vulnerable `0x0a` KZG point-evaluation precompile for L2 rollups (including Optimistic Democracy / fraud- & appeal-proof rollups).
