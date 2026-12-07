# HybridPq4337Account: `_decodeHybrid` malleability, cross-phase PQ activation across `sunsetEcdsa`, and EIP-7623 / storage-layout gas envelope

Track `pq-evm-blueprints`, Wave 3-D (`W3D.Erc4337HybridSunsetAccount`) security and quantitative audit of the pinned reference baseline `HybridPq4337Account`. Defensive public research on the track's own unaudited baseline (`README.md` L3); not production code.

## Pinned sources

All line citations and arithmetic target `MuncleUscles/pq-evm-blueprints@ac780403a2f0ab10934b9eeff24bc1e72cc19bda` (`main`):

- `baselines/pq-rollup-consensus-and-accounts/contracts/PqSeedRatchetAndHybridAccount.sol` (L220–384): `HybridPq4337Account`, `solc 0.8.37`, `4,203 B` runtime.
- `baselines/pq-rollup-consensus-and-accounts/README.md` (L21–80, L102): specification, mock-verifier gas (`46,043` hybrid / `35,929` post-sunset), and pinned `SPHINCS-` parameter set (`3,204 B` / `316` hashes, `post-quantum-signatures#132`).
- `baselines/pq-rollup-consensus-and-accounts/lean/PqRollupConsensusSpec.lean` (L327–385): `sphincsMinus3204` (`3,204 B` vs `7,856 B` at L335) and `HybridSunsetNoBypass` (L375–379).

Separation from prior work: credited `pr-86` covers ERC-1271 cross-account/cross-chain replay (`address(this)`/`chainid` omitted); open PR `#89` covers same-bundle EntryPoint v0.7 admission-snapshot execution. None of the 36 credited notes or 73 open PRs audits `_decodeHybrid` canonicality, cross-transaction 2D-nonce phase activation, uncaught verifier reverts, or the ERC-4337 EIP-7623 / storage-layout gas envelope.

## Result 1 — `_decodeHybrid` breaks EIP-2 non-malleability across five families

`HybridPq4337Account` enforces EIP-2 low-`s` (`SECP256K1_HALF_N`, L226–227, L372) and `v ∈ {27, 28}` (L372) so the 65 B ECDSA signature is unique. Yet `_decodeHybrid` (L344–360) checks only `L >= 0x80`, `offA, offB <= L - 0x20`, and `lenA <= L - offA - 0x20`, `lenB <= L - offB - 0x20` — enforcing neither canonical offsets (`0x40`, `0xc0`), 32-byte alignment, head/tail disjointness, zero padding, nor exact total length.

For any valid `(ecdsaSig[65 B], pqSig[3,204 B])` (canonical `abi.encode` = `3,456 B`), `_decodeHybrid` accepts distinct byte strings `sig' != sig` yielding identical `(ecdsaSig, pqSig)` across five families:

1. **Trailing bytes**: appending `t >= 1` bytes (`3,457 B`) satisfies all four bounds unchanged.
2. **Dirty tail padding**: mutating any of the `31 + 28 = 59` padding bytes gives `2^472 - 1` equal-length (`3,456 B`) malleable encodings.
3. **Swapped tail order**: `offB = 0x40`, `offA = 0xd00` (`3,328`) places `pqSig` first (`3,456 B`).
4. **Unaligned compact packing**: `offA = 0x40`, `offB = 0xa1` (`161`) with zero padding omitted passes at `3,397 B` (`59 B` shorter than canonical `abi.encode`).
5. **Header-aliased pointers**: `offA = 0x40, offB = 0x00` reads `lenB = offA = 64` from word 0, returning `pqSig = sig[0x20:0x60]` overlapping `offB` and `lenA` inside `161 B`.

Any ERC-4337/ERC-1271 consumer or intent registry keying on `keccak256(signature)` is broken pre-sunset despite L372.

**Minimal repair:** Replace `abi.encode(bytes, bytes)` with fixed-offset concatenation `ecdsaSig (65 B) || pqSig` (`signature[:65]`, `signature[65:]` for `length >= 65`), which is injective (zero malleability), removes `_decodeHybrid`, and saves `187 B` raw (`160 B` padded in `PackedUserOperation`).

## Result 2 — Phase-unbounded PQ activation across `sunsetEcdsa()`

`_isAuthorized` (L334–341) calls `pqVerifier.verify(pqPubKey, hash, pqSig)` on the raw `hash` in both phases with no phase bit (`ecdsaRetired`) and no key epoch (`pqEpoch`). Two same-account, same-chain, cross-transaction defects survive both `pr-86`'s `(chainid, address(this))` repair and PR `#89`'s single-batch analysis:

1. **Delayed activation of rejected pre-sunset UserOps via 2D nonces**: EntryPoint v0.7 computes `userOpHash = keccak256(pack(op), entryPoint, chainId)` independent of `ecdsaRetired` and supports 2D nonces `(uint192 key, uint64 seq)`. A pre-sunset PQ signature on an unused nonce key `k != 0` fails `validateUserOp` pre-sunset (`SIG_VALIDATION_FAILED`) without ECDSA co-signing, yet silently becomes executable on-chain in any future block the instant `sunsetEcdsa()` (L310–315) runs without rotating `pqPubKey` — even though `HybridSunsetNoBypass` (`PqRollupConsensusSpec.lean` L375–379) holds on the abstract state model.
2. **Non-atomic sunset + public ERC-1271 stripping**: `HybridPq4337Account` has only single-call `execute` (L289, no `executeBatch`), so `rotatePqKey` and `sunsetEcdsa` cannot execute atomically in one UserOp. Moreover, any published pre-sunset hybrid ERC-1271 `abi.encode(ecdsaSig, pqSig)` strips publicly to a valid post-sunset `pqSig` on the same account and chain even after `pr-86`'s fix.

**Minimal repair:** Sign `keccak256(abi.encode(PQ_DOMAIN, block.chainid, address(this), ecdsaRetired, pqEpoch, hash))`, increment `pqEpoch` in `sunsetEcdsa()` and `rotatePqKey()`, and optionally accept `sunsetEcdsa(bytes calldata newPqPubKey)`.

## Result 3 — Uncaught verifier reverts, pre-check allocation, and `rotatePqKey` bricking

- **ERC-4337 non-reverting validation break (L274, L377–383)**: `_pqValid`/`_pqValidMem` make direct external calls without `try/catch` or `staticcall`. `README.md` L76 ("rejection of hybrid signatures after the sunset") passed only because the mock returned `false`; any strict-length Yul verifier (`W3D.SphincsMinus3204YulVerifier`) that reverts on `pqSig.length != 3204` turns a post-sunset `3,456 B` hybrid envelope into an uncaught revert in both `validateUserOp` (violating L274) and `isValidSignature`.
- **Pre-check copy (L358–363)**: `_decodeHybrid` copies both `ecdsaSig` and `pqSig` into memory before L363 checks `ecdsaSig.length == 65`.
- **Bricking in `rotatePqKey` (L318–322)**: Only `newPqPubKey.length == 0` is rejected; rotating to any non-empty wrong-length key (e.g., 31 or 33 B for a 32 B `SPHINCS-` verifier) permanently bricks the account.

## Result 4 — Exact ERC-4337 v0.7 + EIP-7623 floor, Glamsterdam, and storage-layout envelope

Pairing `HybridPq4337Account` with a minimal single-op `EntryPoint.handleOps([op], beneficiary)` calling `execute(target, 1, "")` (`132 B` `callData`) and worst-case all-nonzero signature bytes gives exact Prague EIP-7623 (`tx_gas = max(21,000 + 4T + E, 21,000 + 10T)`, `T = Z + 4*NZ`, floor binds iff total execution gas `E <= E_crit = 6T`) and Glamsterdam (`16 gas/B`) costs:

| Signature profile (`handleOps` 1-op) | Total B | Tokens `T` | Prague std CD | EIP-7623 floor | Crossover `E_crit` | Glamsterdam CD |
|---|---:|---:|---:|---:|---:|---:|
| `SPHINCS-` 3,204 B hybrid `abi.encode` | 4,164 | 14,280 | 57,120 | **163,800** | **85,680** | 66,624 |
| `SPHINCS-` 3,204 B hybrid raw `65\|\|pq` | 4,004 | 14,105 | 56,420 | **162,050** | **84,630** | 64,064 |
| `SPHINCS-` 3,204 B post-sunset raw | 3,940 | 13,846 | 55,384 | **159,460** | **83,076** | 63,040 |
| `SLH-DSA-128s` 7,856 B hybrid `abi.encode` | 8,804 | 32,876 | 131,504 | **349,760** | **197,256** | 140,864 |
| `SLH-DSA-128s` 7,856 B post-sunset raw | 8,580 | 32,442 | 129,768 | **345,420** | **194,652** | 137,280 |

1. **EIP-7623 phase transition**: At `7,856 B` SLH-DSA-128s, `E_crit = 197,256` (`194,652` post-sunset). With EntryPoint + account overhead plus a `150k`-gas verifier totaling `~195k–210k`, cutting verifier execution below `~145k` yields **0 Prague L1 gas savings**. Moving to credited `3,204 B` `SPHINCS-` cuts the floor by **`185,960` gas (`-53.2%`)** and lowers `E_crit` to `85,680`, restoring `~111.6k` execution headroom.
2. **Fixed-offset framing**: Replacing `abi.encode` (`3,456 B`) with raw `ecdsaSig || pqSig` (`3,269 B`, `-160 B` padded in `handleOps`) saves **`700` Prague std / `1,750` floor / `2,560` Glamsterdam gas** per pre-sunset op and closes Result 1.
3. **Storage slot packing**: Baseline slots `0` (`ecdsaOwner`), `1` (dynamic `bytes pqPubKey`, out-of-line for 32 B keys via `keccak256(1)`), and `2` (`ecdsaRetired`) cost **4 cold `SLOAD`s (`8,400` gas)** pre-sunset and **3 (`6,300` gas)** post-sunset. Packing `ecdsaOwner (20 B) + ecdsaRetired (1 B) + pqEpoch (8 B)` in slot 0 and `bytes32 pqPubKey` in slot 1 cuts cold `SLOAD`s to **2 (`4,200` gas)** in both phases (**`-4,200` pre-sunset, `-2,100` post-sunset**) while adding Result 2's `pqEpoch` at zero extra `SLOAD` cost.

## Limitations

Non-formal research note; no Lean 4 proof or new `revm` run is claimed. Result 1 translates L344–360 in Python; Result 4 assumes worst-case all-nonzero signature bytes (random bytes lower EIP-7623 tokens by `~0.29%`) and single-op `handleOps` without `initCode`/paymaster. Cold `SLOAD` deltas use EIP-2929 (`2,100` gas) and exclude secondary memory-copy savings.

## Appendix A — checker (Python 3, stdlib only)

```python
import hashlib
c32 = lambda n: ((n + 31) // 32) * 32
u256 = lambda n: n.to_bytes(32, "big")
enc_b = lambda b: u256(len(b)) + b + b"\x00" * (c32(len(b)) - len(b))

def decode_hybrid(s: bytes):
    L = len(s)
    if L < 0x80: return (b"", b"")
    oA, oB = int.from_bytes(s[:32], "big"), int.from_bytes(s[32:64], "big")
    if oA > L - 32 or oB > L - 32: return (b"", b"")
    lA, lB = int.from_bytes(s[oA:oA+32], "big"), int.from_bytes(s[oB:oB+32], "big")
    if lA > L - oA - 32 or lB > L - oB - 32: return (b"", b"")
    return (s[oA+32:oA+32+lA], s[oB+32:oB+32+lB])

def abi_pair(a: bytes, b: bytes) -> bytes:
    pA, pB = a + b"\x00"*(c32(len(a))-len(a)), b + b"\x00"*(c32(len(b))-len(b))
    return u256(0x40) + u256(0x60 + len(pA)) + u256(len(a)) + pA + u256(len(b)) + pB

def ho_cd(sig: bytes) -> bytes:
    ex = bytes.fromhex("b61d27f6") + b"\x00"*12 + b"\x33"*20 + u256(1) + u256(0x60) + enc_b(b"")
    ei, ec, ep, es = enc_b(b""), enc_b(ex), enc_b(b""), enc_b(sig)
    oI, oC, oP, oS = 288, 288+len(ei), 288+len(ei)+len(ec), 288+len(ei)+len(ec)+len(ep)
    st = (b"\x00"*12 + b"\x11"*20 + u256(1) + u256(oI) + u256(oC) +
          b"\x00"*12 + bytes.fromhex("00030d40") + b"\x00"*12 + bytes.fromhex("000186a0") +
          u256(60000) + b"\x00"*12 + bytes.fromhex("3b9aca00") + b"\x00"*12 + bytes.fromhex("77359400") +
          u256(oP) + u256(oS) + ei + ec + ep + es)
    return bytes.fromhex("765e827f") + u256(0x40) + b"\x00"*12 + b"\x22"*20 + u256(1) + u256(0x20) + st

def stats(cd: bytes):
    z = cd.count(0); nz = len(cd) - z; T = z + 4 * nz
    return (len(cd), T, 4*T, 21000 + 10*T, 6*T, 16*len(cd))

ea = bytes([(i % 255) + 1 for i in range(65)])
p3 = bytes([((i*7 + 3) % 255) + 1 for i in range(3204)])
p7 = bytes([((i*11 + 5) % 255) + 1 for i in range(7856)])
c = abi_pair(ea, p3)
w1 = c + b"\xfe"
w2 = bytearray(c); w2[0x60+65] = 0xFF; w2[-1] = 0xFF; w2 = bytes(w2)
pA, pB = ea + b"\x00"*31, p3 + b"\x00"*28
w3 = u256(0xD00) + u256(0x40) + u256(3204) + pB + u256(65) + pA
w4 = u256(0x40) + u256(0xA1) + u256(65) + ea + u256(3204) + p3
w5 = u256(0x40) + u256(0x00) + u256(65) + ea
assert len(c) == 3456 and len(w4) == 3397 and len({hashlib.sha256(x).digest() for x in (c,w1,w2,w3,w4)}) == 5
for w in (c, w1, w2, w3, w4): assert decode_hybrid(w) == (ea, p3)
a5, b5 = decode_hybrid(w5); assert a5 == ea and len(b5) == 64 and b5 == u256(0) + u256(65)
assert stats(ho_cd(c)) == (4164, 14280, 57120, 163800, 85680, 66624)
assert stats(ho_cd(ea + p3)) == (4004, 14105, 56420, 162050, 84630, 64064)
assert stats(ho_cd(p3)) == (3940, 13846, 55384, 159460, 83076, 63040)
assert stats(ho_cd(abi_pair(ea, p7))) == (8804, 32876, 131504, 349760, 197256, 140864)
assert stats(ho_cd(p7)) == (8580, 32442, 129768, 345420, 194652, 137280)
assert (349760 - 163800, 4*2100 - 2*2100, 3*2100 - 2*2100) == (185960, 4200, 2100)
print("all HybridPq4337Account audit assertions verified")
```
