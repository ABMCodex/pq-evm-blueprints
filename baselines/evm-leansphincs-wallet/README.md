# Archived Prototype: Osaka-EVM `wallet.yul` Shim (Superseded by Upstream EIP Specs)

> **Status — Superseded / Do Not Target for New Submissions:**
> `src/wallet.yul` (`4,814 B` runtime) was authored as an experimental `pnp.fun` prototype to benchmark hash-based signature gas on stock `solc 0.8.37` / Osaka `revm` (where `EIP-8141`, `EIP-8504`, `EIP-8288`, and `EIP-8298` opcodes are not yet present). It is **not** an upstream Ethereum Foundation reference wallet, and its `slot 0` flag / `tload(0x8288)` conventions differ from the actual draft EIPs:
> - Real **[`EIP-8141`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8141.md)** + **[`EIP-8504`](https://github.com/ethereum/EIPs/pull/12672)** + **[`EIP-8288`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8288.md)** accounts inspect non-executing mode-`4` dependency frames (`96 * k` bytes of `(scheme = 0x10, data_hash, pk)` triples) via **`FRAMEPARAM` / `FRAMEDATACOPY`** and execute **`APPROVE`**, with witness/STARK verification outside the EVM.
> - Real **[`EIP-8298`](https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8298.md)** (`SETCODEFROM`, opcode `0xA7`) retires `secp256k1` EOA origination via pending-`codeHash` adoption + **`EIP-7702`** + **`EIP-3607`**, not a storage flag.
>
> **Where to contribute instead:** Target the real upstream EIP & PeerDAS specifications in [`../eip-account-and-peerdas-specs/`](../eip-account-and-peerdas-specs/README.md) or the `>= 128`-bit `WHIR` batch-verifier gas ladder in [`../evm-leanpcs-verifier/`](../evm-leanpcs-verifier/BENCHMARK-128BIT.md). Historical files here remain preserved solely so credited bundle [`pr-4`](https://github.com/MuncleUscles/pq-evm-blueprints/pull/4) retains reproducible provenance.

## Historical Files Preserved for Provenance (`pr-4`)

- `src/wallet.yul` — Experimental Osaka-EVM Yul prototype (`4,814 B` runtime).
- `lean/WalletSpec.lean` — Initial `W3-A` specification file referenced by `pr-4`.
- `artifacts/leansphincs-wallet.evm-artifact.v1.json` & `artifacts/vectors.json` — Historical `revm` gas measurements (`283,775` gas `1-of-1` `SPHINCS- C13`, `545,801` gas `2-of-3`, `402,291` gas `EthLib` `515`-perm `leanSPHINCS`).
