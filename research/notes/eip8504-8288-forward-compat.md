# Unmodified-Account Forward Compatibility Fails Under EIP-8288 PR #12787, and `ForwardCompatibilityGoal` Omits Frame-Mode and Padding Guards

## Summary

Blueprint node `EIPAA.ForwardCompat8504To8288` in [`blueprints/pq-account-eips.blueprint.json` (L94–L111)](https://github.com/MuncleUscles/pq-evm-blueprints/blob/d9e7966819a9ef404af7a81fa19f24784e332d25/blueprints/pq-account-eips.blueprint.json#L94-L111) and [`PqAccountEipsSpec.lean` (L62–L70)](https://github.com/MuncleUscles/pq-evm-blueprints/blob/d9e7966819a9ef404af7a81fa19f24784e332d25/baselines/eip-account-and-peerdas-specs/lean/PqAccountEipsSpec.lean#L62-L70) claims that an unmodified EIP-8141 smart account validating `(0x10, bytes(32), pk)` via `FRAMEPARAM`/`FRAMEDATACOPY` + `APPROVE` has identical authorization soundness under **EIP-8504 (`#12672`)** and **EIP-8288 (`#12787`)**.

Auditing the pinned upstream revisions establishes three concrete findings:

1. **Blueprint/spec contradiction (`#12672` vs. `#12787`):** Unmodified-account forward compatibility holds between **EIP-8504 (`#12672@96da3c17`)** and **EIP-8288 (`master@2531ce09`)**, which share mode-4 `96*k`-byte triples and `FRAMEPARAM`/`FRAMEDATACOPY`. It **fails** against **EIP-8288 PR `#12787@87000095`**—explicitly cited in the blueprint title—across five mutually exclusive rules. No single frame can be valid under both `#12672` and `#12787`.
2. **Soundness gaps in `ForwardCompatibilityGoal` (L67–L70):** Even on the compatible pair (`#12672` <-> `master@2531ce09`), `PqAccountEipsSpec.ForwardCompatibilityGoal` abstracts away transaction frames, `frame.mode == 4`, and `zeroPad == 0^31`. A `FRAMEDATACOPY`-only account that omits `FRAMEPARAM(0x02, i) == 4` approves a `DEFAULT`-frame spoofing witness whose `dependencies(tx) = []`.
3. **Cross-revision `leanSPHINCS` pin drift:** `#12672` (L168), `pq-account-eips.blueprint.json` (L13–L14), and `#12787` (L133) pin different `EthLib` / `leanVM` commits, so formal equivalence requires an explicit verifier-predicate equality hypothesis.

---

## 1. Five Mutually Exclusive Divergences (`#12672` vs. `#12787`)

| Dimension | EIP-8504 (`#12672@96da3c17`) & EIP-8288 (`master@2531ce09`) | EIP-8288 PR `#12787@87000095` | Impact |
| --- | --- | --- | --- |
| **Wire layout & field order** | `frame.data` is `96*k` bytes (`1 <= k <= 256`): `0^31 \|\| 0x10 \|\| data_hash[32] \|\| pk[32]` (`msg` then `pk`; `#12672` L65–L86, `master` L60–L76). | `frame.data` is `64 + 7740 = 7804` bytes inline or 2-item RLP list `[claim, proof_length]` stripped; `claim = key \|\| msg` (`pk` then `msg`, 1 claim/frame, no scheme prefix; `#12787` L51–L75, L97). | `7804 % 96 = 28 != 0`; `#12672` accounts cannot parse `#12787` frames, and `key`/`msg` offsets are swapped. |
| **Introspection opcode** | `FRAMEPARAM(0x02, i)`, `FRAMEPARAM(0x04, i)`, `FRAMEDATACOPY` (`#12672` L156–L160, `master` L128–L133). | `PROOFPARAM` (`#12787` L28, L229). `FRAMEPARAM(DATA_LENGTH)` returns `7804` (`#12787` L99); setting `PROOF_READ_FLAG` makes the frame **non-aggregatable** (`#12787` L63). | Unmodified `FRAMEDATACOPY` accounts cannot read stripped `#12787` claims; `PROOF_READ_FLAG` breaks aggregation. |
| **`frame.target`** | `assert frame.target is None` (`resolved_target = tx.sender`; `#12672` L88/L100, `master` L77). | `frame.target == LEANSPHINCS_VERIFIER` (non-`None` precompile; `#12787` L62). | **Mutually exclusive:** no frame satisfies both. |
| **`limits.execution`** | `assert frame.limits.execution == k * 3000` (`#12672` L48/L96, `master` L41/L81). | `frame.limits.execution >= 13300` (`LEANSPHINCS_VERIFIER_CALL_GAS`; `#12787` L37/L66). | **Mutually exclusive for `k <= 4`** (`3000 < 13300` at `k = 1`). |
| **Key & stripped-list rules** | Byte-string `frame.data`; no nonzero-key constraint (`#12672` L80–L97). | Requires nonzero 32-byte `key` (`#12787` L99); stripped `frame.data` is an RLP list (`#12787` L102–L103); `block_dependencies(block)` covers `stripped_frames(block)` only (L112–L115). | Multi-triple (`k >= 2`) or `target=None` `#12672` frames fail `#12787` `is_aggregatable`; stripped `#12787` frames fail `#12672`. |

**Root cause:** `pq-account-eips.blueprint.json` L18 & L96 cite `EIPS/eip-8288.md` (`master@2531ce09`, compatible with `#12672`) together with PR `#12787` (which rewrote EIP-8288 around EIP-8141 `PROOF` frames and `PROOFPARAM`). `EIPAA.ForwardCompat8504To8288` cannot hold as stated for `#12787`.

---

## 2. Gaps in `PqAccountEipsSpec.ForwardCompatibilityGoal` (Compatible Track)

In `PqAccountEipsSpec.lean` L67–L70:

```lean
def ForwardCompatibilityGoal (AccountApproves : List RawDependencyTriple → Vector UInt8 32 → Bool) : Prop :=
  ∀ (triples : List RawDependencyTriple) (pk sigHash : Vector UInt8 32),
    AccountApproves triples pk = true →
    (LEANSPHINCS_SCHEME, sigHash, pk) ∈ triples.map (resolveDependency sigHash)
```

Three gaps remain even for `#12672` <-> `master@2531ce09`:

1. **Missing `frame.mode == 4` guard (`DEFAULT`-frame spoofing):** Both `#12672` (L123) and `master` (L98) restrict `dependencies(tx)` to mode-4 frames. Because `ForwardCompatibilityGoal` receives an already-extracted `List RawDependencyTriple`, it does not enforce `FRAMEPARAM(0x02, i) == 4`. An account scanning frames via `FRAMEDATACOPY` without checking mode approves a `DEFAULT` frame carrying `(0^31||0x10, 0^32, pk)` even though `dependencies(tx) = []`.
2. **Missing `zeroPad == 0^31` check:** `resolveDependency` (L57–L60) ignores `t.zeroPad`, whereas `#12672` (L85) and `master` (L74) reject non-zero padding.
3. **Unpinned `leanSPHINCS` predicate:** `#12672` (L168) pins `EthLib@c4474ed4` / `leanVM@92a97c91`, the blueprint (L13–L14) pins `EthLib@212d502f` / `leanVM@d3228718`, and `#12787` (L133) pins `leanVM@bindings-v0.19.2 (17cb5cc6)`. Equivalence requires an explicit hypothesis that the STARK relation matches `EthLib.Cryptography.Sphincs.verify` on `(pk, msg)`.

---

## 3. Minimal Reproducible Checker (Python 3, Standard Library)

```python
from dataclasses import dataclass
from typing import List, Optional, Tuple, Union

PROOF_MODE, DEFAULT_MODE, SCHEME = 4, 0, 0x10
GAS_8504, PROOF_BYTES, GAS_12787 = 3000, 7740, 13300
VERIFIER = b"\x00" * 19 + b"\x10"
READ_FLAG, COMMIT_FLAG, ZERO32 = 0x01, 0x02, b"\x00" * 32

@dataclass
class Frame:
    mode: int
    target: Optional[bytes]
    value: int
    flags: int
    exec_limit: int
    state_limit: int
    data: Union[bytes, Tuple[bytes, int]]

def valid_8504_and_8288_master(f: Frame) -> bool:
    if f.mode != PROOF_MODE or not isinstance(f.data, bytes) or len(f.data) % 96 != 0:
        return False
    k = len(f.data) // 96
    if not (1 <= k <= 256):
        return False
    for i in range(0, len(f.data), 96):
        t = f.data[i : i + 96]
        if t[:31] != b"\x00" * 31 or t[31] != SCHEME:
            return False
    return f.target is None and f.value == 0 and f.flags == 0 and f.exec_limit == k * GAS_8504 and f.state_limit == 0

def is_aggregatable_12787(f: Frame) -> bool:
    if f.mode != PROOF_MODE:
        return False
    claim, plen = f.data if isinstance(f.data, tuple) else (f.data[:64], len(f.data) - 64)
    return (
        f.target == VERIFIER
        and (f.flags & (READ_FLAG | COMMIT_FLAG)) == 0
        and len(claim) == 64 and claim[:32] != ZERO32
        and plen == PROOF_BYTES and f.exec_limit >= GAS_12787
    )

def deps_8504(frames: List[Frame], sig_hash: bytes) -> List[Tuple[int, bytes, bytes]]:
    out = []
    for f in frames:
        if f.mode == PROOF_MODE and isinstance(f.data, bytes):
            for i in range(0, len(f.data), 96):
                t = f.data[i : i + 96]
                out.append((t[31], sig_hash if t[32:64] == ZERO32 else t[32:64], t[64:96]))
    return sorted(set(out))

pk, sig_hash = b"\xaa" * 32, b"\xbb" * 32
f_8504 = Frame(PROOF_MODE, None, 0, 0, GAS_8504, 0, b"\x00" * 31 + bytes([SCHEME]) + ZERO32 + pk)
assert valid_8504_and_8288_master(f_8504)
assert not is_aggregatable_12787(f_8504)

f_12787_inline = Frame(PROOF_MODE, VERIFIER, 0, 0, GAS_12787, 0, pk + ZERO32 + b"\x01" * PROOF_BYTES)
f_12787_stripped = Frame(PROOF_MODE, VERIFIER, 0, 0, GAS_12787, 0, (pk + ZERO32, PROOF_BYTES))
assert is_aggregatable_12787(f_12787_inline) and is_aggregatable_12787(f_12787_stripped)
assert not valid_8504_and_8288_master(f_12787_inline) and not valid_8504_and_8288_master(f_12787_stripped)

spoof = Frame(DEFAULT_MODE, None, 0, 0, 50000, 0, f_8504.data)
assert deps_8504([spoof], sig_hash) == []
print("ALL_CHECKS_PASSED")
```

---

## 4. Proposed Split Proof Interface for `EIPAA.ForwardCompat8504To8288`

1. **Compatible-Track Theorem (`#12672` <-> `master@2531ce09`):** Model `frames : List EvmFrame` (`mode`, `target`, `execLimit`, `data`) with `ValidMode4Frame f` (`f.mode = .proofMode`, `f.target = none`, `zeroPad = 0^31`, `scheme = 0x10`, `execLimit = 3000 * k`). Prove that any account checking `f.mode = .proofMode` and `(0^31||0x10, 0^32, pk) ∈ parseTriples f.data` implies `(0x10, sigHash, pk) ∈ dependencies tx`, and equate EIP-8504 witness validity with EIP-8288 aggregate satisfaction under an explicit `VerifyEq` hypothesis.
2. **Incompatibility Theorem (`#12672` vs. `#12787`):** Prove `∀ f, ¬ (ValidEip8504Frame f ∧ AggregatablePr12787Frame f)` from `f.target = none` vs. `f.target = some LEANSPHINCS_VERIFIER` (and `data.size % 96 = 0` vs. `7804`), and model `#12787` accounts separately over `PROOFPARAM` and 64-byte `(key, msg)` claims.

---

## 5. Novelty and Limitations

- **Novelty:** Checked against all 17 `pnp list` items and open PRs on `pq-evm-blueprints` (2026-12-05); none targets `EIPAA.ForwardCompat8504To8288` or audits `#12672` vs. `master` vs. `#12787` (PR `#28` covers mode-tag encoding and `ATOMIC_BATCH_FLAG`; PR `#23`/`#34` cover `EIP-8298`).
- **Limitations:** Source-audit `research-note` with a Python witness, not a Lean 4 / six-kernel formal proof, `EthLib.Execution.Evm` opcode refinement, or cryptographic proof of `leanSPHINCS` / `leanVM`. `#12672` and `#12787` are active draft PRs whose contents may change after the pinned SHAs (`96da3c17`, `2531ce09`, `87000095`).
