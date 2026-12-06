# Exact PeerDAS miss probabilities from node-ID gaps

Sixteen samplers requesting eight distinct columns each give about 136.45 bits of fixed-withholding detection under independent uniform sampling. If those same sixteen searches start at consecutive integers in EthLib's custody algorithm, the corresponding ideal-hash figure is only 23.87 bits. This note gives an exact product rule for arbitrary gaps, including partially overlapping searches whose lengths depend on collisions. It then certifies the minimum uniform spacing that restores the 128-bit target for three sampler populations at a finite search budget.

## Model and relation to earlier work

Use [EthLib Custody.lean](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Consensus/DataAvailability/Custody.lean) and [Sampling.lean](https://github.com/ethereum/EthLib/blob/212d502f4cdecf59985e427a7c31e5a623be5416/EthLib/Consensus/DataAvailability/Sampling.lean). For the 128-group, 128-column case each group indexes one column. The group label is the low little-endian 64-bit word of SHA-256 on a little-endian 32-byte ID, reduced modulo 128. The search increments the ID modulo 2^256 until it has s distinct groups. Sorting preserves the selected set. Here s is the same effective sampling size for all nodes, strictly below the group count.

Model the hash as ideal on distinct inputs. Since 128 divides 2^64, distinct positions have independent uniform labels. Two searches reading the same position see the same label. Fix the starts independently of these labels. Fix the same available set A before sampling, with size a among n labels. In the example a=63 is the worst unrecoverable case for an authenticated 64-of-128 codeword. Enlarging A can only increase success. A miss means every sampler completes and sees only available columns.

[PR 29](https://github.com/MuncleUscles/pq-evm-blueprints/pull/29) and [PR 64](https://github.com/MuncleUscles/pq-evm-blueprints/pull/64) supply the independent benchmark. [PR 33](https://github.com/MuncleUscles/pq-evm-blueprints/pull/33) reduces exchangeably relabelled schedules to a union-size distribution. Here the input is the actual spacing of starts. The product below avoids computing the law of the union or assuming any fixed shared sample core. [PR 110](https://github.com/MuncleUscles/pq-evm-blueprints/pull/110) instead conditions on already authenticated columns and source-domain losses.

## The gap product

First take an infinite iid stream and unbounded search. Sort starts x1 <= ... <= xm. Let g_i = x_(i+1) - x_i. Write p = C(a,s)/C(n,s). If a < s a miss is impossible. Otherwise define H(g) by reading at most g fresh labels, stopping earlier upon reaching s distinct labels. H(g) is the probability all labels actually read belong to A. This includes safe, unfinished prefixes and H(0)=1.

**Claim.** The exact joint miss probability is

    P = p * product_{i=1}^{m-1} H(g_i).

**Proof.** The last search sees each ordered list of s distinct labels with equal probability, hence succeeds undetected with probability p. Suppose the search at y=x_(i+1) misses. The search starting at x_i either completes before y, or it enters the suffix at y with some labels already collected. In the second case it must finish no later than the search at y, since the latter's scanned suffix already contains s distinct labels. Every label in that suffix up to the latter finish belongs to A. Thus, conditional on all later searches missing, the earlier search misses exactly when its truncated gap is safe. This gap event uses positions strictly before y, independent of every later search. Apply this argument backwards. It also covers equal starts.

For 0<=g<=s we obtain H(g)=(a/n)^g. In general H decreases weakly to p because the safe-prefix events are nested and completion is almost sure. Thus consecutive starts give p*(a/n)^(m-1), repeated starts add zero confidence, and lower bounds on every gap immediately give conservative upper bounds on P.

**Computing H.** Count safe length-t words by j distinct labels, absorbing at j=s and allowing all remaining letters after absorption. Initially only count[0]=1. Each unfinished word extends in j ways that keep j and a-j ways that reach j+1. An absorbed word extends in n ways. Divide the total after g iterations by n^g. This takes O(gs) integer operations and O(s) counters. For very large gaps a smaller certified lower bound on spacing suffices.

## Finite fuel and the ID ring

Give each search F steps. Choose consecutive starts with clockwise gap at least F. Cut immediately before the second start and place it at coordinate zero. All finite scans now fit on a line because the last start plus F is at most 2^256. Extend that finite stream with independent labels for the ideal calculation. Only internal gaps enter P. This coupling handles wraparound without assuming independence of two reads of the same hash.

One search exhausts its fuel only if its F labels are contained in some (s-1)-element set. Hence the probability any search fails to finish is at most

    e = m * min(1, C(n,s-1) * ((s-1)/n)^F).

When all finish, the finite and ideal selections coincide. With exhaustion treated as failure, the finite miss probability lies in [max(0,P-e), P]. Conditional on every scan completing and e<1 it lies in [max(0,P-e), min(1,P/(1-e))]. No independence of completion events is needed.

## Sharp minimum spacing at the three population thresholds

Set n=128, a=63 and F=256 (an explicit budget for this calculation). In each row d is the least integer such that **every** configuration with circular gaps at least d and a cut as above achieves miss probability <= 2^-128. Both finite conventions give the same d. Figures are -log2 of ideal probabilities, rounded for display. The last column gives the independent benchmark.

| s | m | d | gap 1 | gap d-1 | gap d | independent |
|---|---|---|---|---|---|---|
| 8 | 16 | 8 | 23.868888 | 115.913695 | 131.254496 | 136.449394 |
| 16 | 8 | 16 | 25.117823 | 125.344390 | 132.503431 | 143.670256 |
| 32 | 4 | 29 | 43.620844 | 126.461170 | 129.529331 | 162.210736 |

Indeed, monotonicity bounds any admissible configuration by the equal internal gap d product. Equal internal gaps d-1 are realizable with a large final circular gap. The checker proves P(d)/(1-e) <= 2^-128 < P(d-1)-e using integers and fractions. At these small m a cut exists by pigeonhole. The minimum-gap rule is sufficient, while the full product can also certify uneven configurations.

For uniformly independent 256-bit starts the chance any pair violates the spacing rule is at most C(m,2)*(2d-1)/2^256. Even adding this term to the fail-closed upper bound stays below 2^-128 in all three rows. Consecutive IDs are a dependence stress case. Real node identifiers may be constrained by key derivation. This calculation neither asserts practical control of their spacing nor estimates observed network risk. Repeated observations of the same fixed searches supply no fresh independent trials. Adaptive withholding, ID selection after observing hashes, unequal sampling sizes, nonuniform group reduction, partial reporting and codeword validity require separate analysis.

## Reproduction

Run the following block with ordinary Python 3.12+ and assertions enabled. For small alphabets the infinite test enumerates every prefix before the last start and all equally likely orders of first appearances thereafter. That order determines every unfinished search because repeats cannot change a set. The finite test enumerates every length-limited stream independently. There are 110 configurations. This is a mathematical argument with executable checks.

```python
from fractions import Fraction as Q
from itertools import product, permutations, combinations
from math import comb, factorial, prod, log2

def p(n,a,s):
    return Q(comb(a,s),comb(n,s))

def gap(n,a,s,g):
    # Safe words of length t, by number of distinct labels before absorption.
    b=[1]+[0]*s
    for _ in range(g):
        b=[0]+[j*b[j]+(a-j+1)*b[j-1] for j in range(1,s)]+[
            n*b[s]+(a-s+1)*b[s-1]]
    return Q(sum(b),n**g)

def joint(n,a,s,starts):
    return p(n,a,s)*prod(gap(n,a,s,y-x) for x,y in zip(starts,starts[1:]))

def tail(n,s,f):
    return min(Q(1),comb(n,s-1)*Q(s-1,n)**f)

def safe(word,s,a):
    seen=set()
    for label in word:
        if label>=a: return False
        seen.add(label)
        if len(seen)==s: return True
    return False

cases=0
for n in (2,3,4):
    labels=range(n)
    for a in range(1,n):
        for s in range(1,a+1):
            for size in (1,2,3):
                for more in combinations(range(1,5),size-1):
                    ids=(0,)+more
                    d=ids[-1]
                    hits=sum(all(safe(prefix[i:]+suffix,s,a) for i in ids)
                             for prefix in product(labels,repeat=d)
                             for suffix in permutations(labels))
                    exact=joint(n,a,s,ids)
                    assert Q(hits,n**d*factorial(n))==exact
                    f=3
                    hits=sum(all(safe(w[i:i+f],s,a) for i in ids)
                             for w in product(labels,repeat=d+f))
                    assert exact-size*tail(n,s,f)<=Q(hits,n**(d+f))<=exact
                    cases+=1
print("small configurations",cases)
n,a=128,63
for s,m in [(8,16),(16,8),(32,4)]:
    def prob(g):
        return p(n,a,s)*gap(n,a,s,g)**(m-1)
    g=next(i for i in range(1,200) if prob(i)<=Q(1,2**128))
    err=m*tail(n,s,256)
    assert prob(g-1)-err>Q(1,2**128)>=prob(g)/(1-err)
    assert gap(n,a,s,1)==Q(a,n)
    assert prob(g)+Q(comb(m,2)*(2*g-1),2**256)<=Q(1,2**128)
    print(s,m,g,*[round(-log2(v),6) for v in
          (prob(1),prob(g-1),prob(g),p(n,a,s)**m,err)])
```
