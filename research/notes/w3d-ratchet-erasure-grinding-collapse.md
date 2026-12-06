# W3-D Hash-Onion & Slot Ratchet Audit: Zero-Preimage Write-Once Erasure, Single-Queue Multi-Step Grinding, and Cross-Queue Seed Collapse

**Track:** `pq-evm-blueprints` (`W3D.HashOnionSeedRatchet`, `Policy v7`, non-formal `research-note`)
**Targets:** `PqSeedRatchetAndHybridAccount.sol` (`main@f119668`), `README.md`, `PqRollupConsensusSpec.lean`, and credited `research@e7c2d8c` records PR #69 (`seed-ratchet-operator-binding`), PR #94 (`hash-onion-slot-skip-freedom`), PR #102 (`w3d-slot-checkpoint`), and PR #127 (`w3d-slot-ratchet-owner-window`).

## 1. Executive Summary

Prior credited W3-D ratchet results addressed multi-operator queue hijacking and tip/slot cross-path interference (PR #69), `2^T` skipped-slot withhold freedom (PR #94), finite-domain vacuity of the `k!` tightness conjunct (PR #119), and `<= 15,000` depth-20 execution gas (PR #102: `14,899`; PR #127: `13,824`). Auditing the pinned baseline and both credited `<= 15k` constructions uncovers **three unaddressed defects** that survive permissioned staking and PR #69's queue-owner binding:

1. **Zero-preimage write-once erasure & adaptive re-registration (`PqHashOnionSeedRatchet` L96-117).** `registerOperator` guards write-once registration via `operatorTip[msg.sender] != bytes32(0) || operatorSlotRoot[msg.sender] != bytes32(0)` (L97), while `advanceSeed` sets `operatorTip[msg.sender] = preimage` (L113) without rejecting `bytes32(0)`. A single staked operator registering `tip = keccak256(bytes32(0))` (`slotRoot = 0`) can clear its write-once lock via `advanceSeed(q_dummy, bytes32(0))` without touching `q_target`, then atomically re-register an adaptively ground `tip` or `slotRoot` after observing `queueSeed[q_target]`. PR #69 modeled registration as fixed and missed this path.
2. **Single-queue multi-step grinding in `advanceSeed` (L110-117).** Contra L32-34 and `README.md` L13 claiming single-queue `advanceSeed` allows only publish-or-withhold (`<= 1` bit, `0` bits of grinding), `advanceSeed` enforces no per-slot or per-block cadence guard. A single whitelisted operator with chain depth `L` computes all `L+1` prefix-stepped seeds off-chain (`0` gas) and executes only the smallest winning prefix `r*` in one tx (`~12.8k` gas for step 1 plus `~2.9k-3.2k` warm/dirty gas per extra step). Capture jumps to `1 - (1-p)^(L+1)`: at `p = 1/20`, `L = 47` yields `91.47%` (matching a 48-slot L1 `PREVRANDAO` window); at `p = 17/81` (`W3D.WeightedRejectionSortition`), `L = 10` yields `92.51%` with expected cost `E[r*] = 3.72` steps (`~21k` exec gas).
3. **Cross-queue seed collapse across baseline L114/L140, PR #102 L228, and PR #127 L155-156.** All three initialize every queue seed to `0` and hash `keccak256(SEED_DOMAIN || prevSeed || preimage)` without `queueId`. Under the intended slot-indexed workflow (one unique preimage per slot across all queues), distinct queues advanced on the same slots collapse by induction to identical seeds forever. Simultaneous capture of `k` parallel committees collapses from `p^k` to `p` (`8,000x` at `p = 1/20, k = 4`; `108.2x` at `p = 17/81, k = 4`). Hashing `queueId` adds `~12` exec gas (`0` calldata, `0` storage, `0` change to PR #127's `49,960`-gas Osaka floor receipt).

## 2. Defect 1: Zero-Preimage Write-Once Erasure & Adaptive Re-Registration

`registerOperator` (L96-105, `main@f119668`) documents itself as *"write-once so commitments can never be swapped after observing a seed"* (L94-95), checking `operatorTip[msg.sender] != bytes32(0) || operatorSlotRoot[msg.sender] != bytes32(0)` (L97). However, `advanceSeed` (L111-114) checks only `tip != 0 && keccak256(abi.encodePacked(preimage)) == tip` and unconditionally writes `operatorTip[msg.sender] = preimage` (L113).

**Atomic single-operator exploit (survives staked allowlists and PR #69 queue ownership):**
1. **Setup:** Register `tip = TIP_0 = keccak256(bytes32(0)) = 0x290decd9548b62a8d60345a988386fc84ba6bc95484008f6362f93160ef3e563`, `slotRoot = 0`, `startSlot = 0` (or any chain `H^n(0)` operating normally for `n - 1` steps before reaching `TIP_0`).
2. **Observe & grind off-chain (`0` gas):** At target slot `s*`, read live `queueSeed[q_target]` and grind `p*` until `keccak256(SEED_DOMAIN || queueSeed[q_target] || p*)` captures the committee. Concrete Python Keccak-256 witness (`SEED_DOMAIN = 0x6a685e0a7f3e47d0feccdae503d224fc8237a986670b8365714e7adaa9791dc9`, `queueSeed[q_target] = 0`, predicate: top 12 bits zero):
   - `p* = 0x0000000000000000000000000000000000000000000000000000000000000c56` (`3,158`)
   - `H(p*) = 0x7b84b66a9b52e016a587bbb1239beca82bbe3379fc04573c2f9a79c468a27f6c`
   - Resulting `queueSeed[q_target] = 0x000a03d06f8a8e9d3ff67a2f4b4f4c23c7a3e122297f8bbacc69799a1b1d53cd`.
3. **Atomic tx:** (a) `advanceSeed(q_dummy, bytes32(0))` clears `operatorTip[op]` to `0` without touching `q_target`; (b) `registerOperator(H(p*), 0, 0)` (or `registerOperator(0, R*, s*)` with an adaptively ground depth-`D` Merkle root placing `slotLeaf(op, s*, p*)` at position `0`) passes L97; (c) `advanceSeed(q_target, p*)` (or `advanceSeedSlotIndexed(q_target, s*, p*, proof*)`) installs the winning seed.

**Scope & repair:** Because `p* != 0` (or `R* != 0`), each registered address gets one unbounded adaptive swap (not repeatable unless `p*` lies on a known chain to `0`), sufficient to guarantee capture of a chosen high-value slot and to pivot from a tip registration into a backdated `slotRoot`. PR #69 missed this because its limitations explicitly froze registrations; slot-only PR #102 and PR #127 omit `advanceSeed` and are unaffected. Adding `if (preimage == bytes32(0)) revert BadPreimage();` at L112 (`~6` gas, `0` new storage) makes `operatorTip != 0 || operatorSlotRoot != 0` an inductive invariant (alternatively store a monotonic `operatorRegistered[msg.sender]` bool).

## 3. Defect 2: Single-Queue Multi-Step Grinding in `advanceSeed`

The baseline contract doc (L32-34) and `README.md` (L13) state that for a single queue (`k = 1`), *"the operator's only freedom is publish-or-withhold (<= 1 bit per reveal, 0 bits of grinding),"* and `PqRollupConsensusSpec.lean` (`HashOnionRatchetSound` clause (a), L140-141) checks only single-step uniqueness (`H p = H^[i+1] s -> p = H^[i] s`). Yet `advanceSeed` (L110-117) checks neither `queueNextSlot[queueId]`, `currentSlot()`, nor `block.number`.

Even with `k = 1` queue, one whitelisted operator, no `bytes32(0)` reset, and PR #69 queue ownership, an operator holding a remaining chain of depth `L` computes all `L+1` seeds `s_0 = queueSeed[q]`, `s_r = keccak256(SEED_DOMAIN || s_{r-1} || p_r)` (`r = 1..L`) **off-chain for `0` gas**, finds the smallest winning `r* in {0..L}`, and executes `r*` calls atomically in one transaction. Under PR #82's ROM independence step (`w3d-prevrandao-rom-step`), capture rises from `p` (honest) or `1 - (1-p)^2` (withhold) to `P_capture(p, L) = 1 - (1-p)^(L+1)`, with conditional expected on-chain steps (when `s_0` loses and some `r in {1..L}` wins) `E[r* | win, s_0 loses] = 1/p - L*(1-p)^L / (1 - (1-p)^L)`:

| Depth `L` | Seeds `L+1` | Capture (`p=1/20`) | `E[r*]` (`p=1/20`) | Capture (`p=17/81`) | `E[r*]` (`p=17/81`) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0 (honest) | 1 | 5.00% | 0.00 | 20.99% | 0.00 |
| 1 (withhold) | 2 | 9.75% | 1.00 | 37.57% | 1.00 |
| 5 | 6 | 26.49% | 2.90 | 75.67% | 2.54 |
| 10 | 11 | 43.12% | 5.08 | 92.51% | 3.72 |
| 15 | 16 | 55.99% | 7.05 | 97.69% | 4.31 |
| 20 | 21 | 65.94% | 8.82 | 99.29% | 4.58 |
| 47 | 48 | 91.47% | 15.37 | 100.00% | 4.76 |
| 100 | 101 | 99.44% | 19.40 | 100.00% | 4.76 |

At `L = 47`, unthrottled single-queue `advanceSeed` matches the `91.47%` (`1 - (19/20)^48`) capture of the 48-slot L1 `PREVRANDAO` window it aims to replace. Under EIP-2929 / EIP-2200 / EIP-3529, step 1 pays `~12,802` exec gas (cold `SLOAD`s + non-zero `SSTORE`s), while steps `2..r*` in the same tx hit warm/dirty storage (`2*100` `SLOAD` + `2*100` `SSTORE` = `400` gas vs. `10,000` cold) plus `LOG3` (`1,875`) + `KECCAK256` (`84`) + call overhead = **`~2,900-3,200` exec gas/step**. Capturing a 5-validator 1/3-stake committee (`p = 17/81`, `L = 10`, `92.51%`, `E[r*] = 3.72`) costs only `~21k` exec gas. **Repair:** retire `advanceSeed` or gate it on `slot >= queueNextSlot[queueId]` and update `queueNextSlot[queueId] = slot + 1`.

## 4. Defect 3: Cross-Queue Seed Collapse Across Baseline, PR #102, and PR #127

All three W3-D ratchet contracts initialize every queue seed to `0` and omit `queueId` from the seed hash:
- **Baseline `PqHashOnionSeedRatchet` (`main@f119668` L67, L114, L140):** `keccak256(abi.encodePacked(SEED_DOMAIN, queueSeed[queueId], preimage))` (`96 B`, initial `bytes32(0)`).
- **Credited PR #102 `SlotCheckpointRatchet` (`w3d-slot-checkpoint.json` L34, L197, L228):** `keccak256(abi.encode(SEED_DOMAIN, previousSeed, preimage))` (identical `96 B` preimage, initial `bytes32(0)`).
- **Credited PR #127 `PqSlotRatchetLean` (`w3d-slot-ratchet-owner-window.md` L119, L138, L155-156):** `((slot+1)<<192) | (keccak256(SEED_DOMAIN || old || preimage) & MASK192)` (`96 B`, initial `0`).

**Inductive collapse:** In the slot-indexed path (`README.md` L18: *"Every queue advanced in a slot consumes the same preimage"*), any two distinct queues `q_1 != q_2` advanced by the same operator on the same slot schedule `s_1 < ... < s_t` satisfy `seed_t(q_1) = seed_t(q_2)` for all `t >= 0` in all three contracts. Concrete Keccak-256 witnesses (`q_1 = keccak256("queue-1")`, `q_2 = keccak256("queue-2")`, `p_1 = keccak256("slot-1-preimage")`, `p_2 = keccak256("slot-2-preimage")`, slots 1 & 2):
- **Baseline & PR #102:** `seed_1(q_1) = seed_1(q_2) = 0xc4864342cce87e804bd5c9260c756aa0621e9082dace62e8ad58e94f3e129901`; `seed_2 = 0xec1d17957db0f54e3684f206f8288626b2b6be5ebb2b43b4d28b7c3dc23bbc7e`.
- **PR #127 (`seedOf` 192-bit):** `seed_1(q_1) = seed_1(q_2) = 0xe7826cf1874d43e2e1e00f78c12537c761afd86723875491`; `seed_2 = 0xb394bd5efc0dea2d5e023c5fac2790d6667fda15c4ee9849`.
- **Repaired (`+queueId`):** `seed_1(q_1) = 0x44d5ebb1fffb12fd... != 0x913fffb2d8dd9fc4... = seed_1(q_2)`.

When `k` parallel rollup committees sample from `queueSeed[q_i]` expecting independent draws, all `k` draw identical committees and simultaneous capture degrades from `p^k` to `p` (a `p^(-(k-1))` factor):

| Queues `k` | Indep `p^k` (`p=1/20`) | Actual `p` | Collapse factor | Indep `p^k` (`p=17/81`) | Actual `p` | Collapse factor |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 2 | 0.25000% | 5.00% | 20.0x | 4.40482% | 20.99% | 4.8x (`81/17`) |
| 3 | 0.01250% | 5.00% | 400.0x | 0.92447% | 20.99% | 22.7x (`6561/289`) |
| 4 | 0.00063% | 5.00% | 8,000.0x | 0.19402% | 20.99% | 108.2x (`531441/4913`) |
| 5 | 0.00003% | 5.00% | 160,000.0x | 0.04072% | 20.99% | 515.4x (`43046721/83521`) |

**Minimal repair (`~12` exec gas, `0` floor-receipt change):** Hash `keccak256(SEED_DOMAIN || queueId || prevSeed || preimage)` (`128 B = 4` words, still within 1 Keccak-f[1600] 136-byte rate block). Adding `queueId` (already on stack) costs `+3` (`MSTORE`) `+ 6` (`KECCAK256` 4th word) `+ 3` (offset/size) = `~12` exec gas, `0` calldata, `0` storage. Depth-20 steady exec moves to `~13,836` in PR #127 (Osaka EIP-7623 receipt stays identically `49,960`, below the `17,376` floor threshold) and `~14,911` in PR #102 (both still `< 15,000`). Consumers could alternatively hash `queueId` downstream, but none of the audited contracts or docs specifies this.

## 5. Combined Hardening & Limitations

Sound deployment requires: (1) rejecting `preimage == bytes32(0)` (`~6` gas) or removing `advanceSeed`; (2) gating `advanceSeed` on `queueNextSlot`; (3) hashing `queueId` in the seed update (`~12` gas) across baseline, PR #102, and PR #127; and (4) keeping PR #69 queue ownership and PR #94 catch-up chaining. **Limitations:** Non-formal source audit + Python `eth_hash`/`fractions.Fraction` check; no Foundry/Anvil or Lean run; gas deltas are analytical EVM estimates.
