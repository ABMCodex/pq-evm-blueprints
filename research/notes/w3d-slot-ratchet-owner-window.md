# W3D slot-indexed ratchet: 13,824 execution gas at depth 20 with fewer calldata bytes, and why the EIP-7623 floor caps what execution savings can buy

Node: `W3D.HashOnionSeedRatchet`, slot-indexed path, ≤ 15,000 execution-gas target
(`baselines/pq-rollup-consensus-and-accounts`, main@f119668). Research note with a measured
construction. It is not a Lean proof.

## 1. Result

`PqSlotRatchetLean` (source in §5) reaches the 15k execution target at depth 20 **without
adding calldata**. It uses three changes, and none of them needs a caller-supplied storage witness:

1. **No `operatorStartSlot`.** The Merkle position is `slot mod 2^D`. The leaf still binds the full
   slot, `keccak256(LEAF_DOMAIN‖chainid‖this‖operator‖slot‖preimage)`.
2. **One storage word per queue.** The low 192 bits hold the seed and the high 64 bits hold `lastSlot+1`.
   This removes the separate `queueNextSlot` SLOAD and SSTORE.
3. **Queues are namespaced by owner.** State lives in `queueWord[msg.sender][queueId]`, and the contract
   has no single-tip path. Only the owning operator can ever change a queue. This is pr-69's repair,
   built into the layout at zero gas cost.

Measured with Anvil 1.10.1 `--hardfork osaka`, solc 0.8.37, optimizer 200 (not viaIR). The baseline
is the unmodified reference contract, run in the same harness on the same kind of vectors.
Steady state means the queue word and root are already non-zero, with a cold access list.
Execution gas comes from the opcode trace (`structLogs[0].gas − final gas`), so it is not
distorted by the calldata floor. The receipt is the real Osaka `gasUsed`, including the EIP-7623 floor.
`Glamsterdam` = 21,000 + execution + 16·calldata bytes, the README's convention.

| depth | contract | calldata B | steady exec | Osaka receipt | Glamsterdam | first write exec |
|---|---|---:|---:|---:|---:|---:|
| 2 | reference | 228 | 19,115 | 42,659 | 43,763 | 53,304 |
| 2 | **lean** | 196 | **10,926** | 34,318 | 35,062 | 28,026 |
| 20 | reference | 804 | 22,967 | 55,715 | 56,831 | 57,156 |
| 20 | **lean** | 772 | **13,824** | **49,960** (floor) | 47,176 | 30,924 |
| 32 | reference | 1,188 | 25,535 | 65,700 (floor) | 65,543 | 59,724 |
| 32 | **lean** | 1,156 | **15,756** | **65,290** (floor) | 55,252 | 32,856 |

Our reference figures reproduce the README's depth-2 and depth-20 values (19,079 and 23,018) to
within 0.3%. Compared with the credited pr-102 (14,899 execution, 900 B at depth 20; 16,645
execution with a 65,940 receipt at depth 32), this design uses 1,075 less execution gas at depth 20 and
128 fewer calldata bytes, and its depth-32 receipt is lower where pr-102's rose above the baseline.

## 2. The EIP-7623 floor makes calldata bytes the binding metric

Since Prague, `gasUsed = 21000 + max(4z + 16(n−z) + exec, 10·(z + 4(n−z)))` for `n` calldata bytes,
`z` of them zero. A slot-indexed proof is almost all non-zero 32-byte hashes. So once
`exec < 6z + 24(n−z)`, the receipt equals the floor, and **further execution savings are not paid
back at all**. At depth 20 that threshold is 17,376 gas for our 772 B (64 zero bytes). Our 13,824
execution is therefore invisible in the Osaka receipt, which is exactly the floor (49,960). The
reference contract (22,967 execution) sits above its floor (50,370), so it still pays the full
execution cost.

Consequences for this node:
- On Prague/Osaka, the "≤ 15,000 execution gas" target buys nothing below roughly 17.4k at
  depth 20. What lowers the receipt is fewer calldata bytes: each removed non-zero byte saves 40 gas
  at the floor. Designs that move state into calldata witnesses, as pr-102 does (+96 B, about +3,840
  floor gas), work against the actual cost even when their execution number falls. pr-102 reports
  exactly this at depth 32, where its receipt went above the baseline's.
- Under Glamsterdam's flat 16 gas/B, execution savings count again. Here the design is 9,655 gas
  (−17.0%) under the reference at depth 20.
- Further receipt reductions should target the proof encoding. A packed `bytes` proof instead of
  `bytes32[]` saves the 32-byte length word and 32-byte offset head, which is 64 B, or up to
  2,560 floor gas (estimated, not built here). Shallower per-epoch trees, which trade root
  rotation for depth, are the other lever.

## 3. Soundness of the changes (argument; not machine-checked)

**(a) Position without a start slot.** Fix an operator's write-once root `R` at fixed depth `D`
(the proof length must equal `D`). An accepted reveal at slot `s` needs a leaf `L` whose positional
path at index `s mod 2^D` folds to `R`. Two different accepted leaves at the same index and the same
`R` give a Keccak collision somewhere on the path (the standard fixed-depth positional binding).
`L` is a 192-byte Keccak preimage that encodes `s` and the preimage `p`. Inner nodes are 64-byte
preimages, so leaves and nodes cannot be confused, and two different `(s, p)` with equal `L` are a
collision. Hence, up to a collision, each `R` admits **at most one `p` per slot**, the same guarantee
the reference gets from `startSlot` plus the range check. The range check is redundant: a slot
outside the window the operator committed to has no leaf binding that slot at its position. The
wrap-around test (a leaf for slot `s` replayed at `s + 2^D`, same position) reverts. One leaf can
never serve two slots, because the slot is inside the leaf.

**(b) One advance per slot.** The word stores `lastSlot+1` in bits 192..255, and the call requires
`slot ≥ lastSlot+1`. A second advance of the same queue in the same slot is refused. That matters:
without the check, an operator could apply its unique `p` once or twice and gain extra choices in
that slot. Skipping slots keeps pr-94's `2^T` withhold freedom; this design does not change that.

**(c) Ownership.** Storage is keyed by `msg.sender`, so no other operator can reach another's queue
words, and there is no tip path that writes them. Consumers read `seedOf(operator, queueId)`. This
is pr-69's "one owner operator per queue" invariant, met by the storage layout rather than a guard.

**(d) The 192-bit seed.** The seed is public randomness, not a secret or a collision target. Its
entropy comes from `p` through `keccak256(SEED_DOMAIN‖word‖p)`. The full stored word, slot field
included, feeds the next update. An adversary who cannot predict `p` sees 192 uniform output bits.
This is our one semantic change: consumers that need 256 output bits can expand the seed with
`keccak256(seed‖ctx)`.

## 4. What the harness checks (both contracts, every depth)

The harness deploys both contracts and builds sparse position-bound trees whose empty leaves are
`keccak("W3D.empty-leaf")`, so every sibling is non-zero and the calldata is realistic.
For the lean contract it:
- checks `slotLeaf` on-chain against an off-chain `eth_abi` encoding;
- runs one first write and three steady advances in consecutive slots;
- confirms these revert: a same-slot replay, a wrong preimage, a past slot's leaf, and (at depth 2)
  a wrap-around to `s + 2^D`;
- confirms the stored `lastSlot` field.

For the reference contract it runs a first write and three steady advances.
- Setup: `anvil --hardfork osaka --steps-tracing`, `forge build` with solc 0.8.37, optimizer 200
  and `evm_version` osaka.
- Measurement: `debug_traceTransaction` for execution gas, plus the receipt.

## 5. Contract source (Apache-2.0; derived from the MIT reference)

```solidity
// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.30;
contract PqSlotRatchetLean {
  bytes32 public constant SEED_DOMAIN = keccak256("W3D.PqSlotRatchetLean.seed.v1");
  bytes32 public constant LEAF_DOMAIN = keccak256("W3D.PqSlotRatchetLean.leaf.v1");
  uint256 public immutable SLOT_SECONDS; uint256 public immutable GENESIS; uint256 public immutable DEPTH;
  mapping(address => bytes32) public operatorSlotRoot;
  mapping(address => mapping(bytes32 => uint256)) public queueWord; // hi64: lastSlot+1, lo192: seed
  event SeedAdvanced(address indexed operator, bytes32 indexed queueId, uint256 word);
  error BadConfig(); error AlreadyRegistered(); error ZeroCommitment(); error SlotAlreadyUsed(); error BadMerkleProof();
  constructor(uint256 s, uint256 g, uint256 d) {
    if (s == 0 || g > block.timestamp || d == 0 || d > 32) revert BadConfig();
    SLOT_SECONDS = s; GENESIS = g; DEPTH = d;
  }
  function registerOperator(bytes32 r) external {
    if (r == 0) revert ZeroCommitment();
    if (operatorSlotRoot[msg.sender] != 0) revert AlreadyRegistered();
    operatorSlotRoot[msg.sender] = r;
  }
  function slotLeaf(address o, uint64 slot, bytes32 p) public view returns (bytes32) {
    return keccak256(abi.encode(LEAF_DOMAIN, block.chainid, address(this), o, slot, p));
  }
  function seedOf(address o, bytes32 q) external view returns (bytes32) { return bytes32(queueWord[o][q] & type(uint192).max); }
  function advance(bytes32 queueId, bytes32 preimage, bytes32[] calldata proof) external returns (uint256 word) {
    uint256 slot = (block.timestamp - GENESIS) / SLOT_SECONDS; uint256 depth = DEPTH;
    if (proof.length != depth) revert BadMerkleProof();
    uint256 old = queueWord[msg.sender][queueId];
    if (slot < (old >> 192)) revert SlotAlreadyUsed();
    bytes32 ld = LEAF_DOMAIN; bytes32 root = operatorSlotRoot[msg.sender]; bool ok;
    assembly ("memory-safe") {
      let m := mload(0x40)
      mstore(m, ld) mstore(add(m,0x20), chainid()) mstore(add(m,0x40), address())
      mstore(add(m,0x60), caller()) mstore(add(m,0x80), slot) mstore(add(m,0xa0), preimage)
      let h := keccak256(m, 0xc0) let idx := slot
      for { let p := proof.offset let e := add(p, shl(5, depth)) } lt(p, e) { p := add(p, 0x20) } {
        let b := shl(5, and(idx, 1)) mstore(b, h) mstore(xor(b, 0x20), calldataload(p))
        h := keccak256(0x00, 0x40) idx := shr(1, idx)
      }
      ok := and(eq(h, root), iszero(iszero(root)))
    }
    if (!ok) revert BadMerkleProof();
    bytes32 sd = SEED_DOMAIN;
    assembly ("memory-safe") {
      let m := mload(0x40) mstore(m, sd) mstore(add(m,0x20), old) mstore(add(m,0x40), preimage)
      word := or(shl(192, add(slot, 1)), and(keccak256(m, 0x60), 0xffffffffffffffffffffffffffffffffffffffffffffffff))
    }
    queueWord[msg.sender][queueId] = word;
    emit SeedAdvanced(msg.sender, queueId, word);
  }
}
```

The event and the 32 B of `chainid`/`this` binding are kept for parity with the reference.
Dropping the event would save about 1.4k more, but consumers lose a log.
