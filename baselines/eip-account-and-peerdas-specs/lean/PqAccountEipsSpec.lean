/-
  Upstream Post-Quantum Account & Aggregation EIP Specification Blueprint
  Target Track: MuncleUscles/pq-evm-blueprints (Policy v7) & MuncleUscles/verified-ethereum

  Normative Upstream Sources:
  1. EIP-8141 (Frame Transaction, Draft):
     https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8141.md
     (`FRAME_TX_TYPE = 0x06`, `DEFAULT/VERIFY/SENDER` modes, `ATOMIC_BATCH_FLAG = 0x04`,
      `APPROVE`, `FRAMEPARAM`, `FRAMEDATACOPY`)
  2. EIP-8504 (Proof frames for leanSPHINCS signatures, ethereum/EIPs#12672):
     https://github.com/ethereum/EIPs/pull/12672
     (`PROOF_FRAME_MODE = 4`, `LEANSPHINCS_SCHEME = 0x10`, 96-byte `(scheme, data_hash, pk)`
      triples, `bytes(32) -> compute_sig_hash(tx)` substitution, `deduplicate_and_sort`,
      normative `EthLib.Cryptography.Sphincs` verification)
  3. EIP-8288 (In-mempool signature and proof aggregation, Draft + PRs #12657, #12710, #12787):
     https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8288.md
     (`DEP_VERIFY_FRAME_MODE = 4`, `LEANSPHINCS_SCHEME = 0x10`, `LEANSTARK_SCHEME = 0x11`,
      block-level `dependencies(block)` recursive STARK aggregation)
  4. EIP-8298 (`SETCODEFROM` Code Reuse Instruction, opcode `0xA7`, Draft):
     https://github.com/ethereum/EIPs/blob/master/EIPS/eip-8298.md
     (pending `codeHash` write at tx/CREATE completion, `DELEGATECALL`/`CALLCODE` prohibition,
      interaction with `EthLib.Execution.Evm.Delegation` EIP-7702 and EIP-3607 EOA rules)
-/

import EthLib.Cryptography.Sphincs
import EthLib.Execution.Evm

namespace EipAccountSpecs

/-- EIP-8141 + EIP-8504/8288 frame execution modes (`PROOF_FRAME_MODE = 4`). -/
inductive FrameMode where
  | defaultMode : FrameMode -- 0
  | verifyMode  : FrameMode -- 1
  | senderMode  : FrameMode -- 2
  | proofMode   : FrameMode -- 4 (`PROOF_FRAME_MODE` / `DEP_VERIFY_FRAME_MODE`)
  deriving DecidableEq, Repr

def LEANSPHINCS_SCHEME : UInt8 := 0x10
def LEANSTARK_SCHEME   : UInt8 := 0x11

/-- 96-byte dependency triple `(scheme, data_hash, verification_key_hash)` in a mode-4 frame.
    Under EIP-8504 and EIP-8288, bytes `0..30` must be zero, byte `31` is `scheme`,
    bytes `32..63` are `data_hash` (`0^32` stands for `compute_sig_hash(tx)`),
    and bytes `64..95` are the 32-byte `leanSPHINCS` public key `PK.seed || PK.root`
    (or `vk_hash` for `LEANSTARK_SCHEME`). -/
structure RawDependencyTriple where
  zeroPad             : Vector UInt8 31
  scheme              : UInt8
  dataHash            : Vector UInt8 32
  verificationKeyHash : Vector UInt8 32
  deriving DecidableEq

def zeroHash32 : Vector UInt8 32 := Vector.replicate 32 0

/-- Substitute `compute_sig_hash(tx)` when `data_hash == bytes(32)` per EIP-8504 / EIP-8288:
    `dependencies(tx)` substitutes zero `data_hash` while `FRAMEDATACOPY` still reads raw zero bytes. -/
def resolveDependency (sigHash : Vector UInt8 32) (t : RawDependencyTriple) :
    UInt8 × Vector UInt8 32 × Vector UInt8 32 :=
  let msg := if t.dataHash = zeroHash32 then sigHash else t.dataHash
  (t.scheme, msg, t.verificationKeyHash)

/-- Blueprint Node `EIPAA.ForwardCompat8504To8288`:
    An unmodified EIP-8141 account whose `VERIFY` frame inspects `FRAMEPARAM`/`FRAMEDATACOPY`
    for `(0x10, bytes(32), pk)` and executes `APPROVE` has identical transaction-authorization
    soundness under EIP-8504 direct witness verification (`EthLib.Cryptography.Sphincs.verify`)
    and EIP-8288 block-level recursive STARK dependency satisfaction. -/
def ForwardCompatibilityGoal (AccountApproves : List RawDependencyTriple → Vector UInt8 32 → Bool) : Prop :=
  ∀ (triples : List RawDependencyTriple) (pk sigHash : Vector UInt8 32),
    AccountApproves triples pk = true →
    (LEANSPHINCS_SCHEME, sigHash, pk) ∈ triples.map (resolveDependency sigHash)

/-- EIP-8298 (`SETCODEFROM`, opcode `0xA7`) account code state interacting with EIP-7702 & EIP-3607. -/
inductive AccountCodeState where
  | empty                                    : AccountCodeState
  | eip7702Delegation (target : ByteArray)   : AccountCodeState
  | deployedCode      (codeHash : ByteArray) : AccountCodeState
  deriving DecidableEq

/-- Blueprint Node `EIPAA.IrreversibleEcdsaRetirement`:
    Once an EIP-7702-delegated EOA executes `SETCODEFROM(source)` in a non-delegated frame
    with a valid non-empty deployed `source` and the transaction commits, the account holds
    `deployedCode source.codeHash`, permanently disabling both EIP-3607 ECDSA tx origination
    and subsequent EIP-7702 authorization-list re-delegation (unless the adopted template itself
    executes another `SETCODEFROM`). -/
def EcdsaOriginatable : AccountCodeState → Bool
  | .empty               => true
  | .eip7702Delegation _ => true
  | .deployedCode _      => false

def Eip7702Redelegatable : AccountCodeState → Bool
  | .empty               => true
  | .eip7702Delegation _ => true
  | .deployedCode _      => false

end EipAccountSpecs
