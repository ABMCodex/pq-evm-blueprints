# How often can several WHIR cosets collide under the same four challenges?

The Solidity verifier draws four field elements once per folding round. Every queried 16-point coset in that round uses those same elements. This makes the rank of the differences between the candidate folds relevant. For example, eight independent fold discrepancies can all vanish with probability exactly one maximum sampler atom. A ninth independent discrepancy forces the worst-case probability down to approximately three atoms squared. This note gives the sharp probability at all sixteen ranks. [Verifier challenge generation and reuse](https://github.com/MuncleUscles/pq-evm-blueprints/blob/228432a314d98b8da7e27be35ec46505bfd7c094/baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol#L595-L716)

## Event and result

Fix the coset sites and the pairs of candidate leaf tables before drawing the four challenges. Over the field K, write each difference of folds as a polynomial in the four challenges, of degree at most one in each variable. Let r be the row rank over K of their coefficient vectors in a common monomial basis. The model draws the four challenges independently from the same finite distribution with largest point mass ρ ≤ 1/2. For a uniform field, ρ = 1/|K|. For the deployed sampleFp5 map applied to fresh independent uniform hash words, ρ = 528417⁵/2²⁵⁰. The all-zero field element attains it because each of the five independent 50-bit residues has 528417 preimages at zero. [Sampler analysis](https://github.com/MuncleUscles/pq-evm-blueprints/pull/39) · [Sampler certificate submission](https://github.com/MuncleUscles/pq-evm-blueprints/pull/40)

Set k = 16 − r. The maximum probability that every difference evaluates to zero is

    F₄(k) = Σ_{0 ≤ j < k} ρ^(4 − popcount(j)) (1 − ρ)^popcount(j).

| Rank r | Exact maximum | −log₂(maximum), deployed sampler |
|---:|---|---:|
| 1 | 1 − (1−ρ)⁴ | 152.94 |
| 8 | ρ | 154.94 |
| 9 | 3ρ² − 3ρ³ + ρ⁴ | 308.30 |
| 15 | ρ⁴ | 619.77 |
| 16 | 0 | impossible |

The exponents above describe a single algebraic event in the stated sampling model. In particular 619.77 is not a cryptographic security level for Keccak or WHIR. Query indices in the verifier are squeezed after the alphas. Applying this table to a set selected as a function of those alphas would require a separate conditioning or union argument. An arbitrary number of distinct cosets can have rank one, for example if their discrepancy tables evaluate the same nonzero polynomial of degree at most 15 at their respective points.

## Relating the rank to the implementation

For a nonzero coset representative x, interpolate a discrepancy table by its unique degree-<16 polynomial with coefficients c₀,…,c₁₅ at the bit-reversed points x·w₁₆^brev(j). The four-stage butterfly with final INV_16 evaluates the multilinear polynomial whose value at each Boolean vertex d is c_d. This is precisely the folding identity of the credited PR 14 with constant residue polynomials. Both changes of basis are invertible, by Vandermonde interpolation at distinct points and by Boolean multilinear interpolation. Each coset uses its own x in this transformation. Rank must be computed *after* transforming the rows into a common challenge basis. [PR 14 folding theorem](https://github.com/MuncleUscles/pq-evm-blueprints/pull/14) · [Pinned butterfly and loop](https://github.com/MuncleUscles/pq-evm-blueprints/blob/228432a314d98b8da7e27be35ec46505bfd7c094/baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol#L429-L456)

## Proof of the maximum

For m variables let v(a) be the tensor product of (1,aᵢ), whose coordinates are the squarefree monomials. The simultaneous zero event is v(a) ∈ E, where E is the common kernel of the coefficient rows. Its dimension is 2ᵐ − r. Write Fₘ(k) for the displayed sum with 4 replaced by m. The base case m=0 has values 0 and 1 for dimensions 0 and 1.

Fix E of dimension k. For a last challenge t, form the slice E_t of vectors u for which u ⊗ (1,t) belongs to E. At two distinct t the embedded slice spaces intersect only at zero, because (1,t) and (1,t′) are independent. Their dimensions therefore sum to at most k. Choose a slice of largest dimension d on the support. Every other slice has dimension at most b = min(d,k−d). Independence, the induction hypothesis, monotonicity of F, and the mass bound on this distinguished t give

    Pr[v(a) ∈ E] ≤ ρ Fₘ₋₁(d) + (1−ρ) Fₘ₋₁(b).

Here 0 ≤ d ≤ min(k, 2^(m−1)). To check that the right side is at most Fₘ(k) for *every* 0 < ρ ≤ 1/2, let X=(1−2ρ)/ρ and S(k)=Σ_{j<k}(1+X)^popcount(j). Dividing the inequality by ρᵐ reduces it to S(k) ≥ S(d)+(1+X)S(b) for X≥0. The integer check below certifies every coefficient of the difference is nonnegative for all 169 admissible triples (m,k,d) with 1 ≤ m ≤ 4. This finite step proves the whole interval of sampler biases.

For equality, let t* be a most likely challenge and use the basis (1,t*),(0,1) in each tensor factor. In the expansion of v(a) the largest nonzero binary index is J = Σᵢ 2ⁱ [aᵢ ≠ t*]. Indeed, (1,aᵢ)=(1,t*)+(aᵢ−t*)(0,1). Take E spanned by the first k basis tensors in binary order. Membership is exactly J<k, which has probability Fₘ(k). The corresponding discrepancy polynomials are the monomials in (aᵢ−t*) indexed from k through 2ᵐ−1. They are independent; the codimension is exactly r.

Each of these rows corresponds to actual data on any prescribed nonzero coset by the preceding invertible transformation. On r distinct disjoint cosets, interpolate the prescribed 16r leaf values by one polynomial of degree <16r. Thus a common polynomial suffices for the fixed-site sharp examples whenever the allowed degree is ≥16r−1. Binding commitments, adaptive queries, Fiat–Shamir grinding, proximity to a code and the other verifier checks remain separate obligations.

For uniform challenges this is the complement of a generalized Hamming weight of a fourfold product of dimension-two evaluation codes. Repeating evaluation coordinates according to sampler fiber sizes also represents the rationally weighted case as a product code. The contribution here is the specialization to the pinned fold, the all-rank table for its sampler, and a checkable extremal construction. [Martínez-Pérez and Willems, *On the Weight Hierarchy of Product Codes*](https://doi.org/10.1023/B%3ADESI.0000035465.76668.89)

## Reproduction

Run the Python 3 block below. It certifies the slice inequalities, independently enumerates every subspace of a four-dimensional space over F₃ with the biased sampler weights (3,2,1), and checks the extremizers against the pinned butterfly using non-base challenges in the KoalaBear quintic extension.

```python
from fractions import Fraction
from itertools import combinations, product
from math import comb, log2

def spectrum(m, k, rho):
    return sum(rho**(m-j.bit_count()) * (1-rho)**j.bit_count() for j in range(k))

def coeff(k, h):
    return sum(comb(j.bit_count(), h) for j in range(k)) if h >= 0 else 0

comparisons = 0
for m in range(1, 5):
    for k in range(2**m + 1):
        for d in range(min(k, 2**(m-1)) + 1):
            b = min(d, k-d)
            for h in range(m+1):
                assert coeff(k,h) >= coeff(d,h) + coeff(b,h) + coeff(b,h-1)
            comparisons += 1
assert comparisons == 169

# Enumerate subspaces by their unique reduced row-echelon bases.
weights = (3, 2, 1)
grid = [((1,x,y,x*y), weights[x]*weights[y]) for x,y in product(range(3), repeat=2)]
spaces = 0
for r in range(5):
    largest = 0
    for pivots in combinations(range(4), r):
        free = [(i,j) for i,pivot in enumerate(pivots)
                for j in range(pivot+1,4) if j not in pivots]
        for entries in product(range(3), repeat=len(free)):
            basis = [[int(j == pivot) for j in range(4)] for pivot in pivots]
            for (i,j), value in zip(free,entries):
                basis[i][j] = value
            mass = sum(w for point,w in grid if all(
                sum(u*v for u,v in zip(point,row)) % 3 == 0 for row in basis))
            largest = max(largest,mass)
            spaces += 1
    assert Fraction(largest,36) == spectrum(2,4-r,Fraction(1,2))
assert spaces == 212

p = 2130706433
inv16 = 1997537281
omega22 = 542991299
w16 = pow(omega22, 2**18, p)
lut = 53436808328922219719367679519101601308996357243136894067022296658154715348993
assert divmod(2**50,p) == (528416,536342496)
rho = Fraction(528417**5,2**250)
for r in range(1,17):
    mass = spectrum(4,16-r,rho)
    print(r, round(-log2(mass),4) if mass else 'impossible')

# Polynomial-basis arithmetic modulo X^5+X^2-1.
zero, one = (0,)*5, (1,0,0,0,0)
def mul(a,b):
    c = [0]*9
    for i,u in enumerate(a):
        for j,v in enumerate(b):
            c[i+j] += u*v
    for n in range(8,4,-1):
        c[n-5] += c[n]
        c[n-3] -= c[n]
    return tuple(t % p for t in c[:5])

def rev4(i):
    return int(f'{i:04b}'[::-1],2)

def fold(values, inv_x, alphas):
    for alpha in alphas:
        next_values = []
        for j,(u,v) in enumerate(zip(values[::2],values[1::2])):
            inv_y = inv_x * ((lut >> (32*j)) & 0xffffffff) % p
            sums = tuple(x+y for x,y in zip(u,v))
            delta = tuple((x-y)*inv_y-s for x,y,s in zip(u,v,sums))
            next_values.append(tuple((s+t) % p for s,t in zip(sums,mul(alpha,delta))))
        values = next_values
        inv_x = inv_x**2 % p
    return tuple(v*inv16 % p for v in values[0])

# x = omega22^j is a round-0 representative at index bitreverse18(j).
rows = []
for j in range(16):
    x = pow(omega22,j,p)
    nodes = [x*pow(w16,rev4(i),p) % p for i in range(16)]
    values = [(sum(pow(t,d,p) for d in range(16) if (j & d) == j) % p,0,0,0,0)
              for t in nodes]
    rows.append((values,pow(x,-1,p)))

for mask in range(16):
    alphas = [(i+2,1,3,4,5) if mask & (1<<i) else zero for i in range(4)]
    outputs = [fold(values,inv_x,alphas) for values,inv_x in rows]
    for j,value in enumerate(outputs):
        expected = one
        for i,alpha in enumerate(alphas):
            if j & (1<<i):
                expected = mul(expected,alpha)
        assert value == expected
    for k in range(17):
        assert all(v == zero for v in outputs[k:]) == (mask < k)
print('PASS: 169 slice inequalities, 212 subspaces, 256 fold outputs, 272 rank events')
```
