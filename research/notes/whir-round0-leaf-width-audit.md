# Round-0 leaf-packing lever fails for the pinned baseline: all 17,984 deployed leaf slots are full-width F_{p^5}; measured calldata ledger

Track `pq-evm-blueprints`, Challenge II (`>=128`-bit `MCA-128`/`Johnson-128` gas ladder, II-B/II-C). Non-formal, byte-exact audit of the pinned baseline at `62577ac81cc2864dd95d7ee2bb7376a2edc1db52` against its first-listed optimization lever (`README.md` "Concrete High-Leverage Hotspots" item 1; `BENCHMARK-128BIT.md` L53): round-0 leaves claimed to be 4 B `F_p` values, shrinking round-0 cosets `320 -> 64 B` with base-field `F_p` butterflies in Round 0.

## Claim

1. **The 4-byte-leaf premise is empirically false.** A byte-exact walk of all 11 deployed vectors (`mca128`/`johnson128` at B=1,32,64,128,256; `m1Toy`) parses each to its exact published length (matching `BENCHMARK-128BIT.md` §2 byte-for-byte: MCA `53,554/53,650/53,138/52,978/53,298`; Johnson `86,578/85,458/86,162/87,186/86,994`; M1 `5,406`) and classifies every 20-byte leaf slot: **0 of 17,984 slots (0.0%) are F_p-valued** (limbs 1..4 zero), **0 of 7,424 round-0 slots**; every leaf is canonical full-width `F_{p^5}` (all limbs `< P`; 0 violations — also the parser alignment control). Likewise 0 of 1,250 non-leaf `F_{p^5}` values (sumcheck messages, OOD values, `finalCoeffs`, final-sumcheck messages) are F_p-valued. No round-0 "base-field witness" exists anywhere in the deployed corpus.

2. **The failure is structural.** The pinned data path is `F_{p^5}` end-to-end: `yPub0/yPub1 := sampleFp5(keccak256("8288-pub"||depsHash||claimCount||mode))` (contract L544-550), `squeezeFp5` challenges (L322-329), the running claim (L588-592), all 36 sumcheck messages (L596-623), 64 `finalCoeffs` (L649-663), and round-0 folding challenges (L618-621). `root0` (L565) commits Merkle leaves that are the raw 320 B coset blocks (L704-706); the codeword is the RS encoding over `F_{p^5}` of the witness polynomial interpolating the guest trace. 4 B leaves therefore presume a **base-field guest trace** — a new statement source, commitments, prover and vectors: a protocol redesign, not a verifier patch.

3. **The literal "base-field F_p butterflies" half is unsound in the calculator's own model.** Sampling round-0 folding challenges from `F_p` instead of `F_{p^5}` changes the round-0 folding term `foldSzBits_0 = log2(p^5) - (kFold + log|D_0|)` (`soundness.mjs` L67-69) from **129.94** bits (`MCA-128`, `|D_0|=2^21`) / **128.94** (`Johnson-128`, `2^22`) to `log2(p) - (4 + log|D_0|)` = **5.99 / 4.99** bits, destroying the `>=128`-bit union bound by ~123 bits. The soundness-preserving reading (keep `F_{p^5}` challenges) still performs one extension-field challenge multiply per stage-0 butterfly (`fp5Scale`-shaped, 5 `mulmod`s), so exec savings reduce to F_p-side precomputation — modest, and contingent on item 2's redesign existing.

4. **Even fully realized, lever (1) reaches no rung.** Hypothetical 4 B leaves save `36x256 B = 147,456` calldata gas on `MCA-128` (**-2.22%** of `6,644,467`) and `56x256 B = 229,376` on `Johnson-128` (**-2.13%** of `10,759,524`); II-B rung 1 needs `-32%`, II-C `-44%`. The true canonical-limb packing floor of a 16-leaf coset is `16x5x31 = 2,480` bits = **310 B bit-packed vs 320 B** (each limb `< 31` bits since `p = 2^31-2^24+1`): at most 10 B/coset (3.1%), and that variant breaks the 32-byte-aligned leaf hashing (L706) and the canonical-limb checks (L710-714) that the credited `pr-7` OFF5 no-overflow refinement relies on.

5. **Measured calldata ledger (supersedes `soundness.mjs`'s 0.72 estimate).** Exact per-section decomposition for every vector: fixed `2,546 B` (32 root + 20 OOD0 + `3x240` sumchecks + `2x52` transitions + 1,280 finalCoeffs + 24 PoW + 360 final sumcheck + 6 headers); `320 B/query` coset blocks; measured siblings below. At B=256: MCA `[387,228,121]` (dedup `63.2/60.3/50.0%` of `queries x depth` vs the fixed `0.72` at `soundness.mjs` L117; per-query sibling bytes `[344.0,270.2,176.0]`), Johnson `[650,387,222]` (`64.5/57.3/50.0%`; `[371.4,275.2,192.0]`). The calculator's `estProofBytes` for MCA is `58,200 B` vs measured `53,298` (`+9.2%`, mostly the 0.72 overestimate). Per-query total calldata: `(320+344.0)x16 = 10,624` gas (round 0), `9,443`, `7,936` (MCA B=256) — exactly what the credited query-reduction lever (`research/notes/whir-exact-query-frontiers.md`) monetizes, the only large remaining calldata lever. This measured model (`2,546 + 320/query + 32/sibling`) numerically equals the byte model independently derived in open PR #17 — separate derivations, mutual corroboration.

6. **Consequence.** Retire lever (1) from the II-B/II-C stack (unrealizable, its literal half in-model unsound, fully-realized value ~2.2% — no rung) and use the measured ledger for rung planning. Remaining levers unchanged: query reduction (pr-15/#26), inversion elimination (#27; measured in #26), `F_{p^5}` multiply reduction (#21, `-23.15%` exec measured), presorted queries (multiproof insertion sort, `6.6%` of exec per the merged `leanpcs-8288-gas-profile.md`).

## Sources

- `contracts/LeanPcs8288Verifier.sol` at `62577ac` (L19 `P`; L304-312 `sampleFp5`; L314-320 `readFp5`; L322-329 `squeezeFp5`; L429-456 `foldCoset4`; L544-550 `yPub0/yPub1`; L596-623 sumcheck + `alpha`; L649-663 `finalCoeffs`; L700-721 leaf read/hash/check; L357-427 `verifyMultiproof`; L761-803 final sumcheck; L806 exact-length check).
- `artifacts/vectors.json` (`leanpcs-vectors.v2`, 11 vectors); `BENCHMARK-128BIT.md` §1-§2 + L53; `README.md` hotspots 1-5; `src/soundness.mjs` (L67-69 fold SZ, L117 0.72, L150-179 profiles).
- Adjacent, all orthogonal: merged notes `whir-exact-query-frontiers.md` (query budgets), `whir-johnson-128-soundness-audit.md` (bound regime), `leanpcs-8288-gas-profile.md` (exec profile; §4 leaves hotspots #1-#2 unattempted), artifact `whir-fold-coset4.json` (fold algebra); open PRs #17 (sampler + byte model), #21 (Kronecker), #26 (rung-1 stack), #27 (batch inversion). None audits the leaf-width premise.

## Method and controls

Stdlib-only Python walk of each `whirProofHex` implementing the exact calldata layout: `root0`, `yOod0`; per round r: 12 sumcheck values, then (r<2) `nextRoot+yOodNext`, (r=2) `finalCoeffs` (`64x20 B`), one 8 B PoW word, `q_r` coset blocks of `16x20 B`, then `uint16 numSib + numSib x 32 B`; finally the 6-step sumcheck (`6x60 B`). Controls: (C1) each walk consumes the vector exactly (L806 semantics) and matches the published `whirProofBytes` / benchmark column. (C2) all 17,984 leaf slots pass the canonical-limb check — a misaligned walk fails with probability `>99.99%` per slot. (C3) sibling counts reconcile every byte total (`proof - 320 x queries - 32 x siblings - 6 = 2,540` fixed, both 128-bit profiles).

## Measured sibling counts (r0/r1/r2)

| Vector | Proof B | Siblings | Dedup vs `q x depth` |
| --- | --- | --- | --- |
| `mca128` B=1 | 53,554 | 398/225/121 | 64.7/59.5/50.0% |
| `mca128` B=32 | 53,650 | 391/229/127 | 63.6/60.6/52.5% |
| `mca128` B=64 | 53,138 | 382/227/122 | 62.1/60.1/50.4% |
| `mca128` B=128 | 52,978 | 377/218/131 | 61.4/57.7/54.1% |
| `mca128` B=256 | 53,298 | 387/228/121 | 63.2/60.3/50.0% |
| `johnson128` B=1 | 86,578 | 636/385/225 | 63.1/57.0/50.7% |
| `johnson128` B=32 | 85,458 | 619/376/216 | 61.4/55.7/48.6% |
| `johnson128` B=64 | 86,162 | 627/383/223 | 62.2/56.7/50.2% |
| `johnson128` B=128 | 87,186 | 643/396/226 | 63.8/58.7/50.9% |
| `johnson128` B=256 | 86,994 | 650/387/222 | 64.5/57.3/50.0% |
| `m1Toy` B=1 | 5,406 | 35/11/4 | depths 11/7/3 |

## Self-check and reproduction

Save the block below as `check_round0.py` and run `python3 -I check_round0.py` from the repository root at `62577ac81cc2864dd95d7ee2bb7376a2edc1db52` (stdlib only; prints `PASS`). Cross-check the fold terms with `node baselines/evm-leanpcs-verifier/src/soundness.mjs` (round-0 `foldSZ` 129.94/128.94).

```python
# check_round0.py — stdlib only. Run from the repository root: python3 -I check_round0.py
import json, math
P = 2130706433
V = json.load(open("baselines/evm-leanpcs-verifier/artifacts/vectors.json"))
QFV = {"m1Toy": ([4, 3, 2], 0, [11, 7, 3]), "mca128": ([36, 27, 22], 6, [17, 14, 11]),
       "johnson128": ([56, 45, 37], 6, [18, 15, 12])}
BENCH = {"mca128": {1: 53554, 32: 53650, 64: 53138, 128: 52978, 256: 53298},
         "johnson128": {1: 86578, 32: 85458, 64: 86162, 128: 87186, 256: 86994},
         "m1Toy": {1: 5406}}
def L20(b):
    w = int.from_bytes(b, "big"); return [(w >> (32 * (4 - i))) & 0xffffffff for i in range(5)]
def walk(prof, hx):
    q, fv, _ = QFV[prof]
    d = bytes.fromhex(hx[2:]); off = 0; leaves = []; vals = []; sibs = []
    def take(n):
        nonlocal off
        assert off + n <= len(d), "underrun"; b = d[off:off + n]; off += n; return b
    take(32); vals.append(L20(take(20)))                       # root0, yOod0
    for r in range(3):
        for _ in range(12): vals.append(L20(take(20)))         # 4 sumcheck steps x 3 Fp5
        if r < 2: take(32); vals.append(L20(take(20)))          # nextRoot, yOodNext
        if r == 2: vals += [L20(take(20)) for _ in range(1 << fv)]  # finalCoeffs
        take(8)                                                # PoW word
        for _ in range(q[r]): leaves.append([L20(take(20)) for _ in range(16)])
        ns = int.from_bytes(take(2), "big"); sibs.append(ns)
        for _ in range(ns): take(32)
    if fv: vals += [L20(take(20)) for _ in range(3 * fv)]      # final sumcheck
    assert off == len(d), "leftover bytes"
    return leaves, vals, sibs
def is_fp(l): return l[1] == l[2] == l[3] == l[4] == 0
tot = r0 = nfp = nr0 = nvals = nvalsfp = 0; sib = {}
for prof in QFV:
    q, fv, depth = QFV[prof]
    for bs in sorted(V[prof], key=int):
        v = V[prof][bs]; B = int(bs)
        assert v["whirProofBytes"] == BENCH[prof][B]           # C1: exact published length
        lv, vals, ss = walk(prof, v["whirProofHex"]); sib[(prof, B)] = ss
        assert all(x < P for c in lv for l in c for x in l)   # C2: canonical limbs
        tot += 16 * sum(q); r0 += 16 * q[0]
        nfp += sum(1 for c in lv for l in c if is_fp(l))
        nr0 += sum(1 for c in lv[:q[0]] for l in c if is_fp(l))
        nvals += len(vals); nvalsfp += sum(1 for l in vals if is_fp(l))
assert (tot, r0, nfp, nr0, nvals, nvalsfp) == (17984, 7424, 0, 0, 1250, 0)
for prof, B, proof, frame in (("mca128", 256, 53298, 6644467), ("johnson128", 256, 86994, 10759524)):
    q, fv, depth = QFV[prof]; s = sib[(prof, B)]
    assert proof - 320 * sum(q) - 32 * sum(s) - 6 == 2540      # C3: sections reconcile
    rate = [s[r] / (q[r] * depth[r]) for r in range(3)]
    assert 0.59 < rate[0] < 0.66 and 0.49 < rate[2] < 0.51     # measured dedup, not 0.72
    save = q[0] * (320 - 64) * 16                              # hypothetical lever-(1) value
    assert save == (147456 if prof == "mca128" else 229376) and save / frame < 0.023
L5, L1 = 5 * math.log2(P), math.log2(P)
assert abs(L5 - (4 + 21) - 129.94) < 0.01 and abs(L5 - (4 + 22) - 128.94) < 0.01  # calculator foldSZ_0
assert abs(L1 - (4 + 21) - 5.99) < 0.01 and abs(L1 - (4 + 22) - 4.99) < 0.01       # base-field collapse
print("PASS")
```

## Limitations

Non-formal note: no Lean statement, six-kernel proof, `revm` measurement, or new cryptographic theorem. The parser re-implements the calldata walk; the Foundry suite in `baselines/` remains the executable reference. Item 3's collapse arithmetic is conditional on the pinned calculator's own SZ accounting (as the merged `whir-johnson-128-soundness-audit.md` scopes its claims) and does not adjudicate that audit's regime questions. The corpus binds the deployed prover for the pinned EIP-8288 statement family; a future base-field guest trace could realize 4 B leaves as a protocol redesign, whose value item 4 bounds and whose constraints (F_{p^5} challenges; pr-7 canonical-limb chain) items 2-3 state. Sibling dedup is transcript-dependent; use per-vector counts. Merit and credit remain for independent Studio review.
