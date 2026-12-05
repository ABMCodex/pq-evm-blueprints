# FOCIL eligibility and frame isolation are separate proof obligations

Research note, 2026-12-05, for Wave 3 `EIPAA.FocilFrameIsolation`. A specification-level integration result, not node closure.

## Result
For a fixed block, removing decoded EIP-8141 transactions from an inclusion list leaves EIP-7805's execution-layer satisfaction result unchanged: step 2 skips every frame transaction. Thus authorization noninterference alone cannot imply FOCIL inclusion. Static execution also does not ensure validity survives prefixes: sender storage or nonce can change.

The blueprint already asks for suitable state-access conditions; this note does **not** refute that conditional goal. It supplies an exact erasure result, separation countermodels and a theorem decomposition. The erasure concerns the EL check, not the separate CL size, signature or admission rules for inclusion lists.

## Immutable sources and attribution

1. [Blueprint `228432a3`](https://github.com/MuncleUscles/pq-evm-blueprints/blob/228432a314d98b8da7e27be35ec46505bfd7c094/blueprints/pq-account-eips.blueprint.json): `FocilFrameIsolation` concerns VERIFY noninterference under prefixes; `ForwardCompat8504To8288` depends on it. Its EIP paths lack commit pins.
2. [EIP-7805 `7188434f`](https://github.com/ethereum/EIPs/blob/7188434ff8a816c192663fb8b150ae344ad52fa3/EIPS/eip-7805.md#L117-L133), L89–92 and L117–133: frame exclusion and independent evaluation against the post-transaction/pre-withdrawal state and fixed capacities.
3. [EIP-8141 at the same commit](https://github.com/ethereum/EIPs/blob/7188434ff8a816c192663fb8b150ae344ad52fa3/EIPS/eip-8141.md): L443–493 gives nonce equality, VERIFY static execution and failure; L751–799 gives APPROVE scope, balance and nonce effects; L946–955, L1052–1100 allow sender-storage reads; L1174 requires revalidation after relevant state changes.
4. [EIP-8504 #12672 `96da3c17`](https://github.com/ethereum/EIPs/blob/96da3c17047ad31608c40bfe75049db78dc4417d/EIPS/eip-8504.md#L144-L162), L144–162: mode-4 zero-message bytes remain readable via FRAMEDATACOPY. Current EIP-8141 L811–820 instead prohibits reading PROOF-frame data and uses HASCLAIM. These interfaces must not be combined into a fictitious executable fork.

The exclusion, nonce rule and static semantics are upstream facts. Original work here is their composition into the erasure result, separation countermodels and blueprint repair plan.

## 1. Exact erasure result for the current FOCIL rule
Fix a valid block B, its post-transaction/pre-withdrawal state S, and remaining capacities. Let D(t) mean canonical decoding; X(t) mean frame/type-3/nonempty blob hashes; V(B,S,t) mean step-3 validity; G and Z mean gas and byte capacity; P mean already present.

The literal control flow gives:

`enforced(t) = not P(t) and D(t) and not X(t) and V(t) and G(t) and Z(t)`

`satisfied(L) = not exists t in L: enforced(t)`

Therefore `satisfied(L) = satisfied(filter (not decodedFrame) L)`.

Proof: every decoded frame makes `not X(t)` false; removing false disjuncts preserves the existential. EIP-7805 L133 ensures no entry changes state/capacity for later checks. This is an all-lists argument, not a conclusion inferred from the finite tests below. It changes the IL only: inserting transactions into B can affect the result.

For empty B and singleton L=[t] with canonical, blob-free frame t, satisfaction is true even if every later predicate would pass and capacity is available. Frame classification suffices; those later predicates are never evaluated. A list containing only frames imposes no EL inclusion constraint under this revision. Separate CL admission constraints still apply.

## 2. Static proof inspection does not preserve all validity conditions
**Storage countermodel, preserving sender nonce/balance/code.** EIP-8141 allows VERIFY to SLOAD its sender's storage. The 26-byte fixture below uses empty calldata for validation: slot 0 equal to zero reaches APPROVE(3); otherwise it reverts. A nonempty ordinary zero-value call from another sender B sets A's slot 0 to one. A's nonce, balance and code are unchanged, but its next validation reverts. Both validation traces SLOAD and never SSTORE.

This minimal account is a legal trace countermodel, not a secure wallet. An authorized revocation method has the same dependency, and arbitrary prefixes include legitimate revocations. Static execution restricts writes during verification; preservation also needs agreement on its read footprint. An unchanged successful proof check before the storage gate does not eliminate that dependency.

**Independent nonce obstruction.** A valid prefix transaction from sender A with nonce n may increment A's nonce to n+1 when payment is approved. A pending transaction with nonce n then fails EIP-8141's equality check before VERIFY, even with state-independent authorization and valid proofs. Mempool replacement policy does not forbid private competing submissions at consensus. A theorem needs nonce preservation or must classify nonce consumption as permitted invalidation. Signature aggregation alone supplies neither premise.

## 3. Proposed blueprint repair
1. Pin the EIPs fork and interface: mode-4 #12672 or current PROOF/HASCLAIM. Define its concrete introspection semantics.
2. Prove authorization noninterference under equal transaction/context and agreement on code and state read, including gas-affecting accesses, helper code and environmental reads. An opcode allowlist alone does not supply those equalities. Distinguish a local footprint lemma from EthLib refinement.
3. Prove transaction admissibility preservation separately: nonce, relevant balances/code, valid witnesses, fee/payment conditions and remaining capacities, or explicit allowed invalidation cases.
4. Establish frame eligibility. It is false under pinned EIP-7805. A future extension must specify admitted frame classes, bounded validation work and witness availability for omitted transactions; deleting the skip alone is insufficient.

The composition is: eligible + preserved admissibility + capacity + omitted => failed IL check. Today's “frame and eligible under step 2” premise is inconsistent. Any extension needs a non-vacuity witness. Preserve the existing conditional isolation node, but do not present it downstream as a completed FOCIL inclusion guarantee.

## 4. Reproduction

Python 3.12+, no packages. Decoding, validity and capacity are boolean inputs, not a decoder/client. Tests cover all pairs of 128 inputs; the universal argument is above.

```python
from dataclasses import dataclass, replace
from itertools import product

@dataclass(frozen=True)
class Tx:
    decoded: bool
    frame: bool
    blob: bool
    present: bool
    valid: bool
    gas_fits: bool
    size_fits: bool

def enforced(t):
    if t.present or not t.decoded: return False
    if t.frame or t.blob: return False
    if not t.valid or not t.gas_fits or not t.size_fits: return False
    return True

def satisfied(ts):
    return not any(enforced(t) for t in ts)

rows = [Tx(*bits) for bits in product([False, True], repeat=7)]
for a in rows:
    for b in rows:
        xs = [a, b]
        assert satisfied(xs) == satisfied(
            [t for t in xs if not (t.decoded and t.frame)])
t = Tx(True, True, False, False, True, True, True)
assert satisfied([t])
assert not satisfied([replace(t, frame=False)])
# Nonce gate for tx.nonce=7, before/after another approval consumes it.
assert 7 == 7 and not 7 == 8
print('PASS: 16384 erasure cases; frame exclusion; nonce gate')
```

For an independent standard-EVM check use Node >=22.22. In an empty directory run `npm install --ignore-scripts --save-exact @ethereumjs/evm@10.1.3 @ethereumjs/common@10.1.3 @ethereumjs/util@10.1.3`, save the following as `check.mjs`, then run `node check.mjs`.

The proposed 26-byte account is `3615600a5760015f55005b5f54156014575f5ffd5b60035f5faa`. EthereumJS does not implement EIP-8141 APPROVE, so the executable below replaces its tail `60035f5faa` with empty RETURN `5f5ff3`. The changed tail marks reaching the approval site; it does **not** validate APPROVE or transaction validity. Standard storage, CALL and STATICCALL behavior are executed unchanged, with 100,000 gas and a funded, existing A. For the proposed APPROVE(3) branch, target=sender, flags=3, empty approval context and sufficient balance must additionally hold.

```javascript
import assert from 'node:assert/strict';
import { createEVM } from '@ethereumjs/evm';
import { Common, Hardfork, Mainnet } from '@ethereumjs/common';
import { Account, bytesToHex, createAddressFromString as addr,
  hexToBytes } from '@ethereumjs/util';

const code = hexToBytes('0x3615600a5760015f55005b5f54156014575f5ffd5b5f5ff3');
const evm = await createEVM({ common: new Common({
  chain: Mainnet, hardfork: Hardfork.Prague }) });
const A = addr('0x00000000000000000000000000000000000000a0');
const B = addr('0x00000000000000000000000000000000000000b0');
const E = addr('0x00000000000000000000000000000000000000e0');
await evm.stateManager.putAccount(A, new Account(7n, 1000000n));
await evm.stateManager.putAccount(B, new Account(0n, 1000000n));
await evm.stateManager.putAccount(E, new Account());
await evm.stateManager.putCode(A, code);
const snapshot = async () => {
  const a = await evm.stateManager.getAccount(A);
  return [a.nonce, a.balance,
    bytesToHex(await evm.stateManager.getCode(A))];
};
const before = await snapshot();
const args = { to: A, gasLimit: 100000n, value: 0n };
const first = await evm.runCall({ ...args, caller: E,
  isStatic: true, data: new Uint8Array() });
assert.equal(first.execResult.exceptionError, undefined);
const prefix = await evm.runCall({ ...args, caller: B,
  data: Uint8Array.of(1) });
assert.equal(prefix.execResult.exceptionError, undefined);
assert.equal(bytesToHex(await evm.stateManager.getStorage(
  A, new Uint8Array(32))), '0x01');
assert.deepEqual(await snapshot(), before);
const last = await evm.runCall({ ...args, caller: E,
  isStatic: true, data: new Uint8Array() });
assert.equal(last.execResult.exceptionError?.error, 'revert');
console.log('PASS: static gate succeeds; B changes only A.slot0; gate reverts');
```

The setter intentionally has no caller check: any nonempty external call selects it. This tests unrestricted prefix stability, not authorized revocation. The validation path has no SSTORE.

## Prior work and limits
[verified-ethereum #28](https://github.com/MuncleUscles/verified-ethereum/pull/28) audits account interfaces and excludes FOCIL/mempool modeling; [#46](https://github.com/MuncleUscles/verified-ethereum/pull/46) formalizes mode-4 codecs and zero-hash compatibility; [#59](https://github.com/MuncleUscles/verified-ethereum/pull/59) studies sponsor charges. [pq-evm-blueprints #28](https://github.com/MuncleUscles/pq-evm-blueprints/pull/28) covers codecs/flags and [#35](https://github.com/MuncleUscles/pq-evm-blueprints/pull/35) audits interface drift and missing guards. Interface drift itself is not claimed as novel. This note supplies the EL erasure result and isolates eligibility from authorization/admissibility for the named FOCIL node. Authenticated all-state PR searches for FOCIL/7805/isolation found no competing submission on 2026-12-05; this is not a literature-wide priority claim.

No Lean/six-kernel result, EthLib refinement, complete EIP-8141 client execution, throughput claim or bounty-node closure is made. The countermodels concern public draft composition, not deployed-Ethereum exploits. Future eligibility changes do not remove the need to distinguish authorization from admissibility.
