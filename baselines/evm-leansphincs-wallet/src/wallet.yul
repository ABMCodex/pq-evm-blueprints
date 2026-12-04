/**
 * Workstream W3-A: Verified leanSPHINCS AA & k-of-n Multisig EVM Wallet
 * Target: Glamsterdam / Prague EVM (strict FOCIL-safe storage isolation)
 *
 * Storage Layout:
 *   slot 0x00: packedConfig
 *     bits [0..7]:    permanentFlag (must be 0x01 via SETCODEFROM / constructor)
 *     bits [8..15]:   allowedModesMask (bit 0: 0x01, bit 1: 0x02, bit 2: 0x03)
 *     bits [16..31]:  threshold (k >= 1)
 *     bits [32..47]:  signerCount (n >= k)
 *     bits [48..111]: epoch (uint64)
 *   slot 0x01: signerMerkleRoot (bytes32)
 *   slot keccak256(abi.encode(uint64(nonceLane), uint256(0x02))): uint64 nonceSeq
 *   transient 0x8288: EIP-8288 verified block depsHash
 */
object "LeanSphincsWallet" {
    code {
        let rtOff := dataoffset("LeanSphincsWallet_deployed")
        let rtSize := datasize("LeanSphincsWallet_deployed")
        let baseSize := add(rtOff, rtSize)

        // Expect 64-byte constructor args (packedConfig, signerMerkleRoot)
        if iszero(eq(codesize(), add(baseSize, 64))) {
            revert(0, 0)
        }
        codecopy(0x00, baseSize, 64)
        let packedConfig := mload(0x00)
        let signerRoot := mload(0x20)

        let permFlag := and(packedConfig, 0xff)
        let threshold := and(shr(16, packedConfig), 0xffff)
        let signerCount := and(shr(32, packedConfig), 0xffff)

        if iszero(eq(permFlag, 0x01)) { revert(0, 0) }
        if iszero(threshold) { revert(0, 0) }
        if gt(threshold, signerCount) { revert(0, 0) }
        if iszero(signerRoot) { revert(0, 0) }

        sstore(0x00, packedConfig)
        sstore(0x01, signerRoot)

        datacopy(0x00, rtOff, rtSize)
        return(0x00, rtSize)
    }

    object "LeanSphincsWallet_deployed" {
        code {
            if iszero(calldatasize()) { revert(0, 0) }
            let selector := byte(0, calldataload(0))

            switch selector
            case 0x01 {
                // validateFrame(0x01 | authMode:1 | nonceLane:8 | nonceSeq:8 | framesPayloadHash:32 | witness...)
                if lt(calldatasize(), 50) { revert(0, 0) }
                let authMode := byte(0, calldataload(1))
                let nonceLane := shr(192, calldataload(2))
                let nonceSeq := shr(192, calldataload(10))
                let framesPayloadHash := calldataload(18)

                pop(verifyAuthFrame(authMode, nonceLane, nonceSeq, framesPayloadHash, 50))

                mstore(0x00, 1)
                return(0x00, 32)
            }
            case 0x02 {
                // rotateSigners(0x02 | newMask:1 | newThreshold:2 | newSignerCount:2 | newRoot:32 | authMode:1 | nonceLane:8 | nonceSeq:8 | witness...)
                if lt(calldatasize(), 55) { revert(0, 0) }
                let newMask := byte(0, calldataload(1))
                let newThreshold := shr(240, calldataload(2))
                let newSignerCount := shr(240, calldataload(4))
                let newRoot := calldataload(6)
                let authMode := byte(0, calldataload(38))
                let nonceLane := shr(192, calldataload(39))
                let nonceSeq := shr(192, calldataload(47))

                if iszero(newThreshold) { revert(0, 0) }
                if gt(newThreshold, newSignerCount) { revert(0, 0) }
                if iszero(newRoot) { revert(0, 0) }

                // framesPayloadHash = keccak256("ROTATE_SIGNERS" || newRoot || uint16BE(newThreshold) || uint16BE(newSignerCount) || uint8(newMask))
                mstore(0x00, 0x524f544154455f5349474e455253000000000000000000000000000000000000)
                mstore(14, newRoot)
                mstore(46, or(shl(240, newThreshold), or(shl(224, newSignerCount), shl(216, newMask))))
                let framesPayloadHash := keccak256(0x00, 51)

                let oldSlot0 := verifyAuthFrame(authMode, nonceLane, nonceSeq, framesPayloadHash, 55)
                let oldEpoch := and(shr(48, oldSlot0), 0xffffffffffffffff)
                let nextEpoch := add(oldEpoch, 1)
                if lt(nextEpoch, oldEpoch) { revert(0, 0) }

                // Update slot 0 (preserve permanentFlag = 0x01) and slot 1
                let newSlot0 := or(
                    0x01,
                    or(
                        shl(8, newMask),
                        or(
                            shl(16, newThreshold),
                            or(shl(32, newSignerCount), shl(48, nextEpoch))
                        )
                    )
                )
                sstore(0x00, newSlot0)
                sstore(0x01, newRoot)

                mstore(0x00, 1)
                return(0x00, 32)
            }
            case 0x03 {
                // System-gated EIP-8288 depsHash feeder (0xfffffffffffffffffffffffffffffffffffffffe)
                if iszero(eq(caller(), 0xfffffffffffffffffffffffffffffffffffffffe)) { revert(0, 0) }
                if iszero(eq(calldatasize(), 33)) { revert(0, 0) }
                tstore(0x8288, calldataload(1))
                return(0, 0)
            }
            default {
                revert(0, 0)
            }

            // =================================================================
            // Core Authorization & Mode Dispatch
            // =================================================================
            function verifyAuthFrame(authMode, nonceLane, nonceSeq, framesPayloadHash, witnessOff) -> s0 {
                s0 := sload(0x00)
                let permFlag := and(s0, 0xff)
                if iszero(eq(permFlag, 0x01)) { revert(0, 0) }

                let allowedMask := and(shr(8, s0), 0xff)
                if or(iszero(authMode), gt(authMode, 3)) { revert(0, 0) }
                if iszero(and(allowedMask, shl(sub(authMode, 1), 1))) { revert(0, 0) }

                let threshold := and(shr(16, s0), 0xffff)
                let signerCount := and(shr(32, s0), 0xffff)
                let epoch := and(shr(48, s0), 0xffffffffffffffff)
                if iszero(threshold) { revert(0, 0) }
                if gt(threshold, signerCount) { revert(0, 0) }

                // Check and increment 2D nonce: keccak256(abi.encode(uint64(nonceLane), uint256(0x02)))
                mstore(0x00, nonceLane)
                mstore(0x20, 0x02)
                let nonceSlot := keccak256(0x00, 0x40)
                if iszero(eq(sload(nonceSlot), nonceSeq)) { revert(0, 0) }
                sstore(nonceSlot, add(nonceSeq, 1))

                // Build canonical txSignPreimage in scratchpad 0x00..0x57 (87 typed bytes):
                // 0x8141 || uint64BE(chainId) || address20(account) || uint8(authMode) ||
                // uint64BE(epoch) || uint64BE(nonceLane) || uint64BE(nonceSeq) || framesPayloadHash
                let chainId64 := and(chainid(), 0xffffffffffffffff)
                mstore(0x00, or(shl(240, 0x8141), or(shl(176, chainId64), shl(16, address()))))
                mstore8(0x1e, authMode)
                mstore(0x1f, or(shl(192, epoch), or(shl(128, nonceLane), shl(64, nonceSeq))))
                mstore(0x37, framesPayloadHash)
                let preimageHash := keccak256(0x00, 87)

                let signerRoot := sload(0x01)

                switch authMode
                case 0x01 {
                    verifyMode1Multisig(preimageHash, signerRoot, threshold, signerCount, witnessOff)
                }
                case 0x02 {
                    verifyMode2Native(preimageHash, signerRoot, threshold, epoch, witnessOff)
                }
                case 0x03 {
                    verifyMode3Eip8288(preimageHash, signerRoot, threshold, epoch, witnessOff)
                }
                default {
                    revert(0, 0)
                }
            }

            // =================================================================
            // Mode 0x01: In-EVM SPHINCS- C13 / EthLib leanSPHINCS k-of-n Multisig
            // =================================================================
            function verifyMode1Multisig(preimageHash, signerRoot, threshold, signerCount, off) {
                if lt(calldatasize(), add(off, 2)) { revert(0, 0) }
                let profileId := byte(0, calldataload(off))
                let witnessCount := byte(0, calldataload(add(off, 1)))
                if iszero(eq(witnessCount, threshold)) { revert(0, 0) }
                off := add(off, 2)

                let treeDepth := calcTreeDepth(signerCount)
                let sigLen := 3704
                if eq(profileId, 0x01) { sigLen := 7738 }
                if and(iszero(eq(profileId, 0x00)), iszero(eq(profileId, 0x01))) { revert(0, 0) }

                let mask128 := 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000
                let prevIdx := 0
                let hasPrev := 0

                for { let w := 0 } lt(w, witnessCount) { w := add(w, 1) } {
                    let merkleBytes := mul(treeDepth, 32)
                    let entryMin := add(34, add(merkleBytes, sigLen))
                    if lt(calldatasize(), add(off, entryMin)) { revert(0, 0) }

                    let signerIdx := shr(240, calldataload(off))
                    if iszero(lt(signerIdx, signerCount)) { revert(0, 0) }
                    if hasPrev {
                        if iszero(gt(signerIdx, prevIdx)) { revert(0, 0) }
                    }
                    prevIdx := signerIdx
                    hasPrev := 1

                    let pkSeed128 := and(calldataload(add(off, 2)), mask128)
                    let pkRoot128 := and(calldataload(add(off, 18)), mask128)
                    let pk32 := or(pkSeed128, shr(128, pkRoot128))
                    off := add(off, 34)

                    // Verify signer Merkle path: leaf_i = keccak256(uint256BE(signerIdx) || pk32)
                    mstore(0x00, signerIdx)
                    mstore(0x20, pk32)
                    let curLeaf := keccak256(0x00, 0x40)
                    let climbIdx := signerIdx
                    for { let lvl := 0 } lt(lvl, treeDepth) { lvl := add(lvl, 1) } {
                        let sib := calldataload(off)
                        off := add(off, 32)
                        switch and(climbIdx, 1)
                        case 0 {
                            mstore(0x00, curLeaf)
                            mstore(0x20, sib)
                        }
                        default {
                            mstore(0x00, sib)
                            mstore(0x20, curLeaf)
                        }
                        curLeaf := keccak256(0x00, 0x40)
                        climbIdx := shr(1, climbIdx)
                    }
                    if iszero(eq(curLeaf, signerRoot)) { revert(0, 0) }

                    switch profileId
                    case 0x00 {
                        verifySphincsC13(preimageHash, pkSeed128, pkRoot128, off)
                    }
                    default {
                        verifyEthLibLeanSphincs(preimageHash, pkSeed128, pkRoot128, off)
                    }
                    off := add(off, sigLen)
                }

                if iszero(eq(off, calldatasize())) { revert(0, 0) }
            }

            // =================================================================
            // SPHINCS- C13 Verifier (3,704B, n=16, h=24, d=2, FORS+C k=8,a=16,z=16, WOTS+C w=8,v=43,T=151)
            // =================================================================
            function verifySphincsC13(preimageHash, pkSeed128, pkRoot128, sigOff) {
                let mask128 := 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000
                let R128 := and(calldataload(sigOff), mask128)
                let forsCtr := shr(224, calldataload(add(sigOff, 16)))
                let wotsCtr0 := shr(240, calldataload(add(sigOff, 20)))
                let wotsCtr1 := shr(240, calldataload(add(sigOff, 22)))
                let ptr := add(sigOff, 24)

                // H_msg(R || pkSeed || pkRoot || forsCtr || preimageHash) [84 bytes]
                mstore(0x00, or(R128, shr(128, pkSeed128)))
                mstore(0x20, or(pkRoot128, shl(96, forsCtr)))
                mstore(0x34, preimageHash)
                let digest := keccak256(0x00, 84)

                // Forced-zero check: i_7 (bits [128..143]) MUST be 0 (z = 16)
                if and(shr(128, digest), 0xffff) { revert(0, 0) }

                let treeIdx0 := and(shr(116, digest), 0xfff)
                let leafIdx0 := and(shr(104, digest), 0xfff)

                // FORS+C: 7 trees of height 16 + 1 single leaf for tree 7
                for { let t := 0 } lt(t, 7) { t := add(t, 1) } {
                    let idx := and(shr(sub(240, mul(t, 16)), digest), 0xffff)
                    let sk := and(calldataload(ptr), mask128)
                    ptr := add(ptr, 16)

                    let adrs := makeAdrs(0xff, treeIdx0, 3, leafIdx0, shl(8, t), idx)
                    let node := th1(pkSeed128, adrs, sk)

                    let curIdx := idx
                    for { let h := 0 } lt(h, 16) { h := add(h, 1) } {
                        let sib := and(calldataload(ptr), mask128)
                        ptr := add(ptr, 16)
                        let parentIdx := shr(1, curIdx)
                        let hAdrs := makeAdrs(0xff, treeIdx0, 3, leafIdx0, or(shl(8, t), add(h, 1)), parentIdx)
                        switch and(curIdx, 1)
                        case 0 { node := th2(pkSeed128, hAdrs, node, sib) }
                        default { node := th2(pkSeed128, hAdrs, sib, node) }
                        curIdx := parentIdx
                    }
                    // Store tree root at 0x100 + t*16 (upper 16 bytes of slot; lower 16 overwritten by next)
                    mstore(add(0x100, mul(t, 16)), node)
                }

                // Tree 7 (height 0, i_7 == 0)
                let sk7 := and(calldataload(ptr), mask128)
                ptr := add(ptr, 16)
                let adrs7 := makeAdrs(0xff, treeIdx0, 3, leafIdx0, shl(8, 7), 0)
                mstore(add(0x100, 112), th1(pkSeed128, adrs7, sk7))

                // Compress FORS_PK at 0xe0..0x180 (160 bytes)
                let forsPkAdrs := makeAdrs(0xff, treeIdx0, 4, leafIdx0, 0, 0)
                mstore(0xe0, or(pkSeed128, shr(128, forsPkAdrs)))
                let curRoot := and(keccak256(0xe0, 160), mask128)

                // Hypertree Layer 0 (height 12, WOTS+C v=43, w=8, T=151)
                curRoot, ptr := verifyWotsAndTree(pkSeed128, 0, treeIdx0, leafIdx0, wotsCtr0, curRoot, ptr, 43, 8, 3, 151, 12)
                // Hypertree Layer 1 (height 12, WOTS+C v=43, w=8, T=151)
                curRoot, ptr := verifyWotsAndTree(pkSeed128, 1, 0, treeIdx0, wotsCtr1, curRoot, ptr, 43, 8, 3, 151, 12)

                if iszero(eq(curRoot, pkRoot128)) { revert(0, 0) }
            }

            // =================================================================
            // EthLib leanSPHINCS Verifier (7,738B, N=16, 24x10 FORS, 64x w=4 WOTS+C T=128, layers 8/8/10)
            // =================================================================
            function verifyEthLibLeanSphincs(preimageHash, pkSeed128, pkRoot128, sigOff) {
                let mask128 := 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000
                let R128 := and(calldataload(sigOff), mask128)
                let forsCtr := shr(224, calldataload(add(sigOff, 16)))
                let wotsCtr0 := shr(240, calldataload(add(sigOff, 20)))
                let wotsCtr1 := shr(240, calldataload(add(sigOff, 22)))
                let wotsCtr2 := shr(240, calldataload(add(sigOff, 24)))
                let ptr := add(sigOff, 26)

                mstore(0x00, or(R128, shr(128, pkSeed128)))
                mstore(0x20, or(pkRoot128, shl(96, forsCtr)))
                mstore(0x34, preimageHash)
                let d0 := keccak256(0x00, 84)
                mstore(0x00, d0)
                let d1 := keccak256(0x00, 32)

                let w32 := shr(224, d1)
                let l2Leaf := and(shr(22, w32), 0x3ff)
                let l1Leaf := and(shr(14, w32), 0xff)
                let l0Leaf := and(shr(6, w32), 0xff)
                let treeIdx0 := or(shl(8, l2Leaf), l1Leaf)

                for { let t := 0 } lt(t, 24) { t := add(t, 1) } {
                    let idx := and(shr(sub(246, mul(t, 10)), d0), 0x3ff)
                    let sk := and(calldataload(ptr), mask128)
                    ptr := add(ptr, 16)

                    let adrs := makeAdrs(0xff, treeIdx0, 3, l0Leaf, shl(8, t), idx)
                    let node := th1(pkSeed128, adrs, sk)

                    let curIdx := idx
                    for { let h := 0 } lt(h, 10) { h := add(h, 1) } {
                        let sib := and(calldataload(ptr), mask128)
                        ptr := add(ptr, 16)
                        let parentIdx := shr(1, curIdx)
                        let hAdrs := makeAdrs(0xff, treeIdx0, 3, l0Leaf, or(shl(8, t), add(h, 1)), parentIdx)
                        switch and(curIdx, 1)
                        case 0 { node := th2(pkSeed128, hAdrs, node, sib) }
                        default { node := th2(pkSeed128, hAdrs, sib, node) }
                        curIdx := parentIdx
                    }
                    mstore(add(0x100, mul(t, 16)), node)
                }

                let forsPkAdrs := makeAdrs(0xff, treeIdx0, 4, l0Leaf, 0, 0)
                mstore(0xe0, or(pkSeed128, shr(128, forsPkAdrs)))
                let curRoot := and(keccak256(0xe0, 416), mask128)

                curRoot, ptr := verifyWotsAndTree(pkSeed128, 0, treeIdx0, l0Leaf, wotsCtr0, curRoot, ptr, 64, 4, 2, 128, 8)
                curRoot, ptr := verifyWotsAndTree(pkSeed128, 1, l2Leaf, l1Leaf, wotsCtr1, curRoot, ptr, 64, 4, 2, 128, 8)
                curRoot, ptr := verifyWotsAndTree(pkSeed128, 2, 0, l2Leaf, wotsCtr2, curRoot, ptr, 64, 4, 2, 128, 10)

                if iszero(eq(curRoot, pkRoot128)) { revert(0, 0) }
            }

            // Shared WOTS+C constant-sum loop + HT Merkle climb in fixed scratchpad 0xe0..0x500
            function verifyWotsAndTree(pkSeed128, layer, treeIdx, keyPair, wotsCtr, curRoot128, ptr, v, w, wBits, targetSum, hLayer) -> nextRoot, nextPtr {
                let mask128 := 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000
                let adrsMsg := makeAdrs(layer, treeIdx, 6, keyPair, 0, 0)
                mstore(0x00, or(pkSeed128, shr(128, adrsMsg)))
                mstore(0x20, or(shl(240, wotsCtr), shr(16, curRoot128)))
                let dHash := keccak256(0x00, 50)

                let wMask := sub(w, 1)
                let shift := sub(256, wBits)
                let sum := 0

                for { let j := 0 } lt(j, v) { j := add(j, 1) } {
                    let digit := and(shr(shift, dHash), wMask)
                    shift := sub(shift, wBits)
                    sum := add(sum, digit)

                    let node := and(calldataload(ptr), mask128)
                    ptr := add(ptr, 16)
                    for { let step := digit } lt(step, wMask) { step := add(step, 1) } {
                        let sAdrs := makeAdrs(layer, treeIdx, 0, keyPair, j, step)
                        node := th1(pkSeed128, sAdrs, node)
                    }
                    mstore(add(0x100, mul(j, 16)), node)
                }
                if iszero(eq(sum, targetSum)) { revert(0, 0) }

                let pkAdrs := makeAdrs(layer, treeIdx, 1, keyPair, 0, 0)
                mstore(0xe0, or(pkSeed128, shr(128, pkAdrs)))
                let node := and(keccak256(0xe0, add(32, mul(v, 16))), mask128)

                let curIdx := keyPair
                for { let h := 0 } lt(h, hLayer) { h := add(h, 1) } {
                    let sib := and(calldataload(ptr), mask128)
                    ptr := add(ptr, 16)
                    let parentIdx := shr(1, curIdx)
                    let hAdrs := makeAdrs(layer, treeIdx, 2, 0, add(h, 1), parentIdx)
                    switch and(curIdx, 1)
                    case 0 { node := th2(pkSeed128, hAdrs, node, sib) }
                    default { node := th2(pkSeed128, hAdrs, sib, node) }
                    curIdx := parentIdx
                }
                nextRoot := node
                nextPtr := ptr
            }

            // =================================================================
            // Mode 0x02: EIP-8504 Native Proof Frame Header Binding
            // =================================================================
            function verifyMode2Native(preimageHash, signerRoot, threshold, epoch, off) {
                if iszero(eq(calldatasize(), add(off, 106))) { revert(0, 0) }
                let wRoot := calldataload(off)
                let wThreshold := shr(240, calldataload(add(off, 32)))
                let wEpoch := shr(192, calldataload(add(off, 34)))
                let wPreimage := calldataload(add(off, 42))
                let frameTag := calldataload(add(off, 74))

                if iszero(eq(wRoot, signerRoot)) { revert(0, 0) }
                if iszero(eq(wThreshold, threshold)) { revert(0, 0) }
                if iszero(eq(wEpoch, epoch)) { revert(0, 0) }
                if iszero(eq(wPreimage, preimageHash)) { revert(0, 0) }

                // keccak256("EIP-8504-LEANSPHINCS-V1" || address() || signerRoot || threshold:2 || epoch:8 || preimageHash)
                mstore(0x00, 0x4549502d383530342d4c45414e535048494e43532d5631000000000000000000)
                mstore(23, shl(96, address()))
                mstore(43, signerRoot)
                mstore(75, or(shl(240, threshold), shl(176, epoch)))
                mstore(85, preimageHash)
                let expectedTag := keccak256(0x00, 117)
                if iszero(eq(frameTag, expectedTag)) { revert(0, 0) }
            }

            // =================================================================
            // Mode 0x03: EIP-8288 Aggregated Block Dependency (DepClaim96 vs tload(0x8288))
            // =================================================================
            function verifyMode3Eip8288(preimageHash, signerRoot, threshold, epoch, off) {
                let depsHash := tload(0x8288)
                if iszero(depsHash) { revert(0, 0) }
                if lt(calldatasize(), add(off, 1)) { revert(0, 0) }

                // vkHash = keccak256("leanSPHINCS-v1" || signerMerkleRoot || uint16BE(threshold))
                mstore(0x00, 0x6c65616e535048494e43532d7631000000000000000000000000000000000000)
                mstore(14, signerRoot)
                mstore(46, shl(240, threshold))
                let vkHash := keccak256(0x00, 48)

                let subMode := byte(0, calldataload(off))
                off := add(off, 1)

                switch subMode
                case 0x00 {
                    // O(1) B=1 direct DepClaim96 hash check
                    if iszero(eq(calldatasize(), off)) { revert(0, 0) }
                    writeDepClaim96(0x100, vkHash, preimageHash, epoch)
                    let claimHash := keccak256(0x100, 96)
                    if iszero(eq(claimHash, depsHash)) { revert(0, 0) }
                }
                case 0x01 {
                    // O(log B) Merkle inclusion proof over DepClaim96 leaves
                    if lt(calldatasize(), add(off, 5)) { revert(0, 0) }
                    let claimIdx := shr(224, calldataload(off))
                    let depth := byte(0, calldataload(add(off, 4)))
                    off := add(off, 5)
                    if gt(depth, 24) { revert(0, 0) }
                    if iszero(eq(calldatasize(), add(off, mul(depth, 32)))) { revert(0, 0) }

                    writeDepClaim96(0x100, vkHash, preimageHash, epoch)
                    let cur := keccak256(0x100, 96)
                    let idx := claimIdx
                    for { let lvl := 0 } lt(lvl, depth) { lvl := add(lvl, 1) } {
                        let sib := calldataload(off)
                        off := add(off, 32)
                        switch and(idx, 1)
                        case 0 {
                            mstore(0x00, cur)
                            mstore(0x20, sib)
                        }
                        default {
                            mstore(0x00, sib)
                            mstore(0x20, cur)
                        }
                        cur := keccak256(0x00, 0x40)
                        idx := shr(1, idx)
                    }
                    if iszero(eq(cur, depsHash)) { revert(0, 0) }
                }
                case 0x02 {
                    // Canonical flat 96*B batch check: keccak256(prefix || DepClaim96 || suffix) == tload(0x8288)
                    if lt(calldatasize(), add(off, 8)) { revert(0, 0) }
                    let claimIdx := shr(224, calldataload(off))
                    let batchCount := shr(224, calldataload(add(off, 4)))
                    off := add(off, 8)
                    if iszero(batchCount) { revert(0, 0) }
                    if iszero(lt(claimIdx, batchCount)) { revert(0, 0) }
                    let witnessBytes := mul(sub(batchCount, 1), 96)
                    if iszero(eq(calldatasize(), add(off, witnessBytes))) { revert(0, 0) }

                    let prefixLen := mul(claimIdx, 96)
                    let suffixLen := sub(witnessBytes, prefixLen)
                    if prefixLen {
                        calldatacopy(0x100, off, prefixLen)
                    }
                    writeDepClaim96(add(0x100, prefixLen), vkHash, preimageHash, epoch)
                    if suffixLen {
                        calldatacopy(add(0x100, add(prefixLen, 96)), add(off, prefixLen), suffixLen)
                    }
                    let batchHash := keccak256(0x100, mul(batchCount, 96))
                    if iszero(eq(batchHash, depsHash)) { revert(0, 0) }
                }
                default {
                    revert(0, 0)
                }
            }

            // =================================================================
            // Scratchpad Helpers
            // =================================================================
            function writeDepClaim96(dst, vkHash, preimageHash, epoch) {
                mstore(dst, vkHash)
                mstore(add(dst, 32), or(shl(96, address()), shl(64, 0x00000003)))
                mstore(add(dst, 56), preimageHash)
                mstore(add(dst, 88), shl(192, epoch))
            }

            function makeAdrs(layer, treeIdx, adrsType, keyPair, fieldA, fieldB) -> out {
                out := or(
                    shl(248, and(layer, 0xff)),
                    or(
                        shl(216, and(treeIdx, 0xffffffff)),
                        or(
                            shl(208, and(adrsType, 0xff)),
                            or(
                                shl(192, and(keyPair, 0xffff)),
                                or(shl(160, and(fieldA, 0xffffffff)), shl(128, and(fieldB, 0xffffffff)))
                            )
                        )
                    )
                )
            }

            function th1(pkSeed128, adrs128, node128) -> out {
                mstore(0x00, or(pkSeed128, shr(128, adrs128)))
                mstore(0x20, node128)
                out := and(keccak256(0x00, 0x30), 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000)
            }

            function th2(pkSeed128, adrs128, left128, right128) -> out {
                mstore(0x00, or(pkSeed128, shr(128, adrs128)))
                mstore(0x20, or(left128, shr(128, right128)))
                out := and(keccak256(0x00, 0x40), 0xffffffffffffffffffffffffffffffff00000000000000000000000000000000)
            }

            function calcTreeDepth(n) -> d {
                if gt(n, 1) {
                    let rem := sub(n, 1)
                    for {} gt(rem, 0) {} {
                        d := add(d, 1)
                        rem := shr(1, rem)
                    }
                }
            }
        }
    }
}
