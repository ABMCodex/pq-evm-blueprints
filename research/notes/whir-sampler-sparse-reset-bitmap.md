# Sparse-reset duplicate detection for the EVM WHIR query sampler

The [pinned EVM WHIR sampler](https://github.com/MuncleUscles/pq-evm-blueprints/blob/ac780403a2f0ab10934b9eeff24bc1e72cc19bda/baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol#L408-L432) scans the output list for each 16-bit candidate to enforce distinctness. We replace only membership. Keep the same accepted-index array, candidate extraction and hash calls.

Reserve a disjoint initially zero region of 256 consecutive 32-byte words inside the call's scratch memory. For candidate x the word index is x >> 8 and the bit is 1 << (x & 255). If that bit was clear, set it and append x to the existing output array. When the original stop condition is reached, walk the accepted array and zero the corresponding scratch word for each accepted value. Multiple clears of one word are harmless. The scratch region is zero again, so the next phase can reuse it without a blanket clear. This requires a disjoint reservation that no other routine writes during a phase.

Induction on examined candidates establishes that the output arrays match and the bitmap represents precisely their common set. Both samplers stop at the same candidate with the same block-state advancement, including when the stopping candidate is in the middle of a 16-candidate block. Reset happens only after collection and reads the retained array, leaving its order and values intact. Consequently the replacement does not resample or change transcript order.

With A examined candidates and q accepted candidates the bitmap uses A membership loads, q bit-setting stores, q reset loads from the output array, and q zero stores. This excludes the common q output stores. The baseline performs exactly q(q-1)/2 membership loads for distinct insertions alone, plus potentially up to q comparisons for each duplicate. At q=36, those distinct insertions alone cost 630 baseline membership loads versus 72 bitmap membership and reset loads if there are no repeats. Candidate arithmetic, opcode branching and extra memory expansion still contribute to gas. A 256-word reserved bitmap is 8,192 bytes. Its actual expansion cost depends on the high-water mark, and the load count is not a gas measurement.

Replay exhaustively checks all streams up to length seven in a four-value domain and then checks cross-word cases. Each new invocation uses the same bitmap.
~~~python
from itertools import product

def scan(xs,q):
    out = []
    for i,x in enumerate(xs,1):
        if x not in out:
            out.append(x)
        if len(out) == q:
            return out,i
    return out,len(xs)

def bitmap(xs,q,words):
    out = []
    stop = 0
    for stop,x in enumerate(xs,1):
        word,bit = x>>8,1<<(x&255)
        if not words[word]&bit:
            words[word] |= bit
            out.append(x)
        if len(out) == q:
            break
    for x in out:
        words[x>>8] = 0
    return out,stop

words = [0]*256
for n in range(8):
    for xs in product(range(4),repeat=n):
        for q in range(1,5):
            assert scan(xs,q) == bitmap(xs,q,words)
            assert not any(words)
for q in range(1,6):
    xs = [65535,255,65535,256,0,255,32768]
    assert scan(xs,q) == bitmap(xs,q,words)
    assert not any(words)
~~~
