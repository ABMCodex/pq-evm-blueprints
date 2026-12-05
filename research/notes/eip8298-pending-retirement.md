# Pending-codeHash is not ECDSA retirement until its enclosing frame commits

## Concrete blueprint/spec inconsistency

The active blueprint [`pq-account-eips.blueprint.json` lines 58–65](https://github.com/MuncleUscles/pq-evm-blueprints/blob/62577ac81cc2864dd95d7ee2bb7376a2edc1db52/blueprints/pq-account-eips.blueprint.json#L58-L65) specifies **“DELEGATECALL/CALLCODE rejection”**, and `PqAccountEipsSpec.lean` line 21 calls this a prohibition. The inspected EIP revision explicitly permits those entry types when the loaded code hash matches the account's own-code hash (lines 51–61). A blanket call-kind rejection is consequently not a refinement of this EIP revision.

Concrete witness: existing regular-code accounts A and B hold identical bytecode C containing `SETCODEFROM`; A enters B by `DELEGATECALL`, so its current account is A and its loaded code hash is `hash(C) = A.codeHash`. Let source S be an existing, nonempty regular-code account not created this transaction, and assume a nonstatic nonsystem frame with sufficient gas. The EIP own-code check succeeds regardless of the DELEGATECALL entry type. An implementation of the blueprint's literal blanket rejection halts exceptionally. If the child returns successfully, its pending adoption survives until top-level completion; if the child reverts, the pending value at child entry must be restored, not unconditionally cleared. Thus this discrepancy changes whether a committed migration can retire ECDSA, not merely an opcode label.

Fix the blueprint to say **“reject foreign-code frames by own-code hash/creation-frame check, including foreign-code DELEGATECALL/CALLCODE; permit own-code-hash matches regardless of entry type.”** Before formalizing, maintainers must pin the EIP revision: this report establishes divergence from the inspected revision, not that an earlier draft had the same rule. No deployed implementation is alleged vulnerable.

## Pending-state invariant

This note isolates a necessary refinement invariant for `EIPAA.SetCodeFromSemantics` and its retirement successor.  `SETCODEFROM` success (`1` on the stack) is **not** evidence that an EIP-7702 account has retired its ECDSA originator.  It proves only that the executing frame recorded a pending code hash.  The retirement conclusion is sound only after the pending value is written at successful completion of the enclosing top-level frame (or successful creation completion), and must be withdrawn if that frame reverts or halts exceptionally.

This distinction matters for an EIP-8141 frame transaction: EIP-8298 makes the deferred write per successful frame, so a later frame can observe the new regular code; an atomic batch can still roll that state change back with the rest of its state.  A proof that maps the return value of opcode `0xA7` directly to `EcdsaOriginatable = false` is therefore unsound.

## Sources and exact rule

* [EIP-8298, specification: pending recording and rollback](https://github.com/ethereum/EIPs/blob/2531ce094ea203db1999382143aa12b081b524e1/EIPS/eip-8298.md#the-setcodefrom-instruction), paragraphs beginning “If `source` is a valid source account” and “Pending code hashes follow normal EVM revert semantics”.  The former says recording does not change `codeHash`; the latter restores the entry pending value on a reverting or exceptional frame.
* [EIP-8298, deferred effect](https://github.com/ethereum/EIPs/blob/2531ce094ea203db1999382143aa12b081b524e1/EIPS/eip-8298.md#deferred-effect), paragraphs 1–3: top-level successful completion writes and clears pending hashes; for EIP-8141 the write occurs at each successful frame and is itself a state change.
* [EIP-8298, ECDSA transaction origination](https://github.com/ethereum/EIPs/blob/2531ce094ea203db1999382143aa12b081b524e1/EIPS/eip-8298.md#ecdsa-transaction-origination): only **once a pending hash has been written** does regular deployed code cause EIP-3607 rejection and prevent EIP-7702 re-delegation.
* The active baseline [`PqAccountEipsSpec.lean` lines 72–93](https://github.com/MuncleUscles/pq-evm-blueprints/blob/62577ac81cc2864dd95d7ee2bb7376a2edc1db52/baselines/eip-account-and-peerdas-specs/lean/PqAccountEipsSpec.lean#L72-L93) has `AccountCodeState`, `EcdsaOriginatable`, and `Eip7702Redelegatable`, but no pending state, frame entry snapshot, commit operation, or rollback relation.
* Pinned [`EthLib.Execution.Evm.Delegation`](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Execution/Evm/Delegation.lean#L25-L51) defines the concrete EIP-7702 delegation indicator and decoder.  It does not model EIP-8298 pending writes; that omission is appropriate because 8298 is a draft extension, but it means the retirement bridge cannot be obtained merely by pattern matching its indicator.

## Executable trace

A valid own-code `SETCODEFROM(PQ_WALLET_CODE)` yields `(code = current-code, pending = PQ_WALLET_CODE)`. Thus `EXTCODEHASH` and calls still see the current code during that frame. If the frame reverts, its entry state `(current-code, prior-pending)` is restored. Origination and redelegation eligibility therefore remain whatever the entry code permits; opcode success alone proves no change to either predicate. For already-regular entry code, ECDSA origination is already disallowed, so this trace does not demonstrate newly retiring an EOA.

If instead the enclosing top-level frame succeeds, commit changes the code to `PQ_WALLET_CODE` and clears pending.  Only at this point does the EIP-8298 ECDSA-origination section justify the retirement predicates.  The following abstract transition check reproduces the commit/revert distinction; it is not execution of EIP-8298 bytecode and does not establish reachability of SETCODEFROM from an EIP-7702 delegation indicator. That reachability requires separately proving the own-code precondition.

```python
from dataclasses import dataclass

@dataclass(frozen=True)
class State:
    code: str
    pending: str | None = None

entry = State("regular-current-code", "prior-pending")
after_record = State(entry.code, "new-regular-code")
assert after_record.code == entry.code
# Revert restores the entry snapshot, including an existing pending value.
after_revert = entry
assert after_revert.pending == "prior-pending"
# Successful enclosing-frame completion applies the surviving pending write.
after_commit = State(after_record.pending)
assert after_commit.code == "new-regular-code"
assert after_commit.pending is None
print("PASS: abstract pending snapshot, rollback, and commit")
```

The regular-code example intentionally makes no claim of migrating a delegation indicator: the EIP's own-code condition must be established for that case before asserting an executable ECDSA-retirement witness.

## Proposed proof interface

A useful next formal artifact should extend—not replace—the baseline state with `pending : Option CodeHash` and give `enterFrame`, `revertFrame`, and `commitTopLevelFrame` relations.  The central lemma should quantify a frame result:

```
revertFrame entered after = entered
commitTopLevelFrame after = committed_regular_code
```

and derive `¬ EcdsaOriginatable` and `¬ Eip7702Redelegatable` only from the second relation plus a regular, nonempty adopted code hash.  For EIP-8141, the theorem additionally needs the transaction-level atomic-batch rollback relation; this note does not supply it.

## Novelty and limits

The result is a source-audit invariant and a minimal reproducible trace, not a new EIP rule or a proof of EthLib execution.  It is deliberately narrower than open PRs 6/8/11/13/17/18/21 (checked 2026-12-05): none targets `SETCODEFROM` frame rollback and ECDSA-retirement timing, but this may still be judged an expected reading of EIP-8298 rather than sufficiently novel research.  It makes no claim about deployed wallet code, gas, SPHINCS/QROM security, consensus-client behavior, or a specification defect.  The EIP wording is internally consistent; the actionable finding is the missing state/transition bridge in the active blueprint.
