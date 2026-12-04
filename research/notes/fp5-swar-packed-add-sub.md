# Packed KoalaBear5 addition and subtraction: exact word expressions and lane separation

This is a written representation argument with a reproducible integer model.
It is not a machine-checked Lean certificate. The underlying reduction algorithm
and scalar facts are prior work; the contribution is the explicit connection
between five canonical limbs and the complete packed AND/SHR correction under
the actual pinned EVM word expressions.

## Exact sources and scope

The target is [LeanPcs8288Verifier.sol at main commit
8f6376a0903a9d4f0aceab00003e4175e8260da1](https://github.com/MuncleUscles/pq-evm-blueprints/blob/8f6376a0903a9d4f0aceab00003e4175e8260da1/baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol#L221),
functions fp5Add/fp5Sub at lines 221–231 and constants at lines 19–23.
No compiled-bytecode, interpreter-stack or gas claim is made.

The matching actual word definitions are pinned
[EthLib Arithmetic](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Execution/Evm/Instructions/Arithmetic.lean)
and [Bitwise](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Execution/Evm/Instructions/Bitwise.lean).
ADD/SUB/MUL operate modulo 2^256; AND is bitwise; SHR takes shift then value and,
for shift 31, returns integer division by 2^31. U256 is BitVec 256 in
[the pinned definition](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Base/U256.lean).
These definitions and the contract expressions are transcribed, not invented here.

Credited [PR #7](https://github.com/MuncleUscles/pq-evm-blueprints/pull/7),
ID `pr-7-7c409471d769-af2139ca6349`, artifact SHA-256
`4b0de359f036c73564765d6b99b9fea4e882fc196a181079010b6fa0e80a1f9d`,
already establishes scalar lane reduction/canonicity and residue meaning as well
as separate multiplication identities. The scalar case split below is adapted
from that credited work and receives no originality claim. Its native review
explicitly excluded packed-lane bitwise equivalence and cross-lane interference.
This note addresses that particular representation gap, not a new field algorithm.

## Statement and exact expressions

Put B=2^32, S=2^31, D=2^24−1 and P=S−D=2130706433. For a length-five
list x, define pack(x)=sum(x_i B^i, i=0..4). Let M=2^256, P5=pack(P,...,P),
BIAS5=pack(D,...,D), SIGN5=pack(S,...,S). These are exactly the three repeated
32-bit-lane contract constants, with the high 96 bits zero.

For word operands a,b, the contract computes:

```text
fp5Add: s = ADD(a,b)
fp5Sub: s = SUB(ADD(a,P5),b)
both:   flags = SHR(31, AND(ADD(s,BIAS5),SIGN5))
        r = SUB(s,MUL(flags,P))
```

For canonical input lists x,y of length five (0<=x_i,y_i<P), both expressions
return pack(z), with canonical output limbs:

```text
addition:    z_i = (x_i+y_i) mod P
subtraction:z_i = (x_i+P-y_i) mod P
```

Consequently the unused high 96 bits remain zero, and every output coordinate
has the corresponding addition/subtraction meaning in the residue ring Z/PZ.
The argument needs canonical inputs and fixed length five. It establishes the
stated expression-level correspondence; it does not certify arbitrary words.

## Arithmetic and projection argument

1. Form the stage digits t_i=x_i+y_i for addition, or t_i=x_i+P−y_i for
subtraction. In both cases 0<=t_i<2P<B. For subtraction, x_i+P<B and
y_i<=x_i+P coordinatewise. Thus neither the initial add of P5 nor subtraction
needs inter-lane carry or borrow: the stage word is exactly pack(t). Addition
has the same no-carry property. Each stage lies below B^5=2^160<M.

2. Let q_i=t_i+D. Since t_i<2P and D>=1, q_i<2P+D=2S−D<B.
The biased word is therefore exactly pack(q), without a lane carry or U256
wrap. Define e_i=floor(q_i/S). It is 0 or 1, with e_i=0 exactly when t_i<P.
Hence the known scalar correction z_i=t_i−e_i P is nonnegative, below P and
congruent to t_i modulo P. This is precisely the scalar reduction credited above.

3. SIGN5 has only bit 31 of each radix-B digit set. Because each q_i<B, its
AND with the biased word is exactly sum((q_i AND S) B^i). For a single digit
q_i<2S, the selected bit is S*floor(q_i/S)=S*e_i. Thus the entire masked word
equals S*F, where F=sum(e_i B^i). This proves simultaneous extraction of all
five correction bits, rather than assuming an abstract per-lane mask operation.

A direct radix justification is useful: for x,y<B,
(x+B*a) AND (y+B*b)=(x AND y)+B*(a AND b). Low 32-bit remainders determine
the first block; quotient by B determines the remaining blocks. Induction over
the five digits gives the asserted word-level identity.

4. SHR 31 on this word is exactly floor((S*F)/S)=F. No rounding term is
discarded because S divides the whole masked word. The flag word has bits only
at positions 0,32,64,96,128. Its product P*F packs digits e_i P, each below B.
Moreover e_i P<=t_i for every lane, so

```text
pack(t) = pack(z) + P*F.
```

This coordinatewise identity excludes inter-lane borrow in the final correction.
It also bounds P*F<=pack(t)<2^160, so MUL does not wrap, and bounds the final
subtraction below M with a nonnegative natural difference. The final word is
exactly pack(z).

5. Every intermediate just used—input words, initial subtraction add, stage,
biased word, masked word, flag product and output—is below M. The natural
equalities therefore transport to the pinned modulo-2^256 ADD/SUB/MUL definitions.
The AND and SHR reasoning uses their actual bitwise/integer definitions. This
completes the expression-level argument for both operations. No extension-field
irreducibility or cryptographic assumption is needed for these coordinatewise
residue-ring identities.

## Reproduction

The following standard-library Python model implements every word operation
with the specified wraparound. It checks canonical five-lane boundary fixtures
and 512 deterministic generated pairs, then exhausts several small-radix
instances of the same construction. These checks corroborate the written
argument and transcription; finite testing is not a formal proof of the
256-bit universal statement.

```python
from itertools import product
from random import Random

def check(w, d, n, word_bits, pairs):
    b, s, m = 1 << w, 1 << (w-1), 1 << word_bits
    p = s-d
    def pack(v):
        return sum(x << (w*i) for i,x in enumerate(v))
    bias, sign, pp = pack([d]*n), pack([s]*n), pack([p]*n)
    count = 0
    for x,y in pairs:
        assert len(x)==len(y)==n and all(0<=a<p for a in x+y)
        a,bb = pack(x),pack(y)
        for subtract in (False,True):
            t = [u+p-v if subtract else u+v for u,v in zip(x,y)]
            stage = (((a+pp)%m-bb)%m) if subtract else (a+bb)%m
            q = (stage+bias)%m
            masked = q & sign
            flags = masked >> (w-1)
            result = (stage-(flags*p)%m)%m
            e = [(z+d)//s for z in t]
            z = [v-f*p for v,f in zip(t,e)]
            assert stage==pack(t)<b**n<m
            assert q==pack([v+d for v in t])<b**n
            assert all(f in (0,1) for f in e)
            assert masked==s*pack(e) and flags==pack(e)
            assert p*flags<=stage and stage==pack(z)+p*flags
            assert result==pack([v%p for v in t])==pack(z)
            assert all(0<=v<p for v in z)
        count += 1
    return count

p = 2130706433
edge = [0,1,p//2,p-2,p-1]
pairs = [([a]*5,[b]*5) for a in edge for b in edge]
for i in range(5):
    for j in range(5):
        for a in edge:
            for b in edge:
                x,y = [0]*5,[0]*5
                x[i],y[j] = a,b
                pairs.append((x,y))
rng = Random(20261204)
pairs += [([rng.randrange(p) for _ in range(5)],
           [rng.randrange(p) for _ in range(5)]) for _ in range(512)]
actual = check(32,(1<<24)-1,5,256,pairs)
small = 0
for w,d,n in [(3,1,2),(3,1,3),(4,1,2),(4,3,2)]:
    words = list(product(range((1<<(w-1))-d),repeat=n))
    small += check(w,d,n,n*w+3,[(list(x),list(y))
                              for x in words for y in words])
print({'actual_pairs':actual,'small_exhaustive_pairs':small,
       'operations_per_pair':2})
```

## Formalization status and limits

An attempted Lean implementation used the actual pinned EthLib operations and
the same full claim. No successful isolated Lean/six-kernel verification has
been established. At head `e7a357ed258f65d763180ed49044b2643e71a82f`, a source-copy-free
diagnostic using the exact Policy v7 compiler command and 8-GiB/2-CPU limits
terminated with Docker OOM/exit 137 in the compiler, before export completed
(95.299 seconds). The official preflight also failed with a compiler/exporter
error. Instrumented localizations used different elaboration/reporting and
cannot substitute for verification of the unchanged source. The precise
compiler resource cause remains unresolved; it is not evidence against the
arithmetic statement. This note makes no formal-proof badge claim.

The final formal companion at head `8e93f2a284261a0006ccff1d061f57a3fd1527e5`
also failed its official preflight after 67 seconds: check `145485478493`,
[run 47460429459](https://github.com/MuncleUscles/pq-evm-blueprints/actions/runs/47460429459).
That check reported an empty compiler/exporter error; no exact-head diagnostic
establishes its cause. The earlier e7a OOM observation must not be attributed
to this later head. The unsuccessful companion is preserved at the immutable
[8e93 artifact link](https://github.com/zakazaka95/pq-evm-blueprints/blob/8e93f2a284261a0006ccff1d061f57a3fd1527e5/research/artifacts/fp5-swar-packed-add-sub.json),
SHA-256 `7e427b2125cb687a6f8210983b67868b79e7911929a14237c946bea3712b0d50`
(19,572 bytes). It documents the attempted formalization, not an accepted
certificate. The present submission's evidence is this written argument.

The result excludes fp5Mul/fp5Scale, compiled Solidity/Yul correctness, interpreter
execution, full PCS/WHIR verification, gas, benchmark improvements and security
bits. It neither establishes a new cryptographic algorithm nor implies a
vulnerability in the baseline. Scalar arithmetic and contract authorship retain
their prior attribution. The contribution is the explicit packed-bit projection,
carry/borrow and word-wrap argument under the stated canonical-input contract.
