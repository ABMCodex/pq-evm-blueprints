# The actual sampleFp5 distribution: exact fibers and a multiplicative SZ correction

This is a nonformal source-and-arithmetic audit, not a protocol-security proof or an exploit. It concerns `LeanPcs8288Verifier.sol` and `src/soundness.mjs` at main commit `228432a314d98b8da7e27be35ec46505bfd7c094`. The conclusion is small but useful: the sampler is not uniform, yet its exact maximum-atom correction preserves the pinned calculator's main 128-bit labels. A generic additive statistical-distance penalty would obscure this.

## 1. Exact distribution and assumptions

`sampleFp5` takes five disjoint 50-bit slices of one 256-bit hash, reduces each modulo p=2130706433, and places the results in five 32-bit lanes. The high six hash bits are unused. Under a **fresh uniform 256-bit hash output**, the slices are independent uniform integers in [0,2^50). This assumption is conditional: deterministic public-input hashes, adversarially selected previously queried outputs, and Fiat-Shamir grinding are not automatically fresh independent challenges.

Write M=2^50=Qp+R. Exact division gives Q=528416 and R=536342496. A residue a has Q+1 preimages if a<R and Q otherwise. Consequently every extension element with k coordinates below R has exactly (Q+1)^k Q^(5-k) slice preimages and 64 times that many 256-bit preimages. There are C(5,k) R^k(p-R)^(5-k) such elements. The quintic coefficient representation is a bijection, using the already established field construction, not a new irreducibility claim.

The maximum atom is **A=(528417/2^50)^5**; it is attained, for example, at the all-zero coefficient tuple. Relative to uniform F_(p^5), the sharp density ratio is

    D = p^5 A = 1.000007080418262801571156657750341780823569906329...

Thus D<1+71/10^7, and the min-entropy loss is approximately 0.00001021484815 bits. The exact total variation distance follows from only six classes:

    TV = 1/2 sum_{k=0}^5 C(5,k) R^k(p-R)^(5-k)
           * |(Q+1)^k Q^(5-k)/M^5 - 1/p^5|
       = 0.0000007518762930673032028486829794047373...

These calculations distinguish marginal modulo bias from dependence between **query indices**, which is the separate subject of PR #17. The five field slices here are disjoint.

## 2. Root-count correction, without an additive TV loss

For any set Z of at most d extension-field elements, summing its atom masses gives Pr[X in Z] <= min(1,d A). For a fixed nonzero univariate polynomial over F_(p^5), its at-most-d roots therefore have mass at most d A. The usual multivariate degree argument also works one fresh independent variable at a time, replacing each degree/p^5 term by degree*A. No new cryptographic reduction is claimed.

For field-root events in the calculator's union bound, this means replacing S/p^5 by S*A, a **multiplicative** D correction. It is unnecessary to add the much larger absolute TV distance to an otherwise tiny root event. This observation does not correct the calculator's query-independence, proximity, grinding, or transcript-adaptivity assumptions; all original query terms are left as written.

## 3. Exact model-conditional profile results

The pinned calculator's sum of field numerators is S=sum_r(2^(4+logDomain_r)+2^(mu0-4r)+8)+2*finalVars. Keep its query term unchanged and replace only the field term. These are bits of the **corrected calculator bound**, not an end-to-end security certificate:

| Profile | S | Uniform field model | Actual-sampler field correction | >=128 label |
|---|---:|---:|---:|---|
| MCA_128 | 38,552,612 | 128.215533750715 | 128.215530207560 | retained |
| JOHNSON_128 | 76,825,636 | 128.614376610566 | 128.614367301516 | retained |
| JOHNSON_128_RATE18 | 38,552,612 | 128.215533750715 | 128.215530207560 | retained |
| MCA_128_MU20 | 154,210,344 | 127.186549937556 | 127.186542992202 | still below |

The executable certificate uses exact fractions for field errors and the MCA query terms. For the Johnson half-integer exponent it brackets sqrt(2) with rational 60-decimal bounds obtained by integer square root; the pass/fail assertions use those rational bounds, not rounded displayed bits. Seven exhaustively enumerated small analogues independently test the fiber formulas, TV aggregation and maximum-mass bound for every possible event cardinality.

## 4. Increment and limitations

PR #15 already derives query-budget frontiers; PR #16 separates conjectured MCA from proven proximity regimes; PR #32 audits leaf widths; PR #36 audits gas; open PR #17 treats overlapping index slices and memory limits; open PR #37 formalizes calculator grinding arithmetic. None is being re-proved or counted as a dependency. The increment here is the exact deployed **field sampler** distribution, its root-count density correction, and a reproducible comparison preserving the principal model labels.

Modulo-bias counting and the polynomial root bound are standard; they are not claimed as new mathematics. This is a source-specific numerical/refinement audit. It does not establish full protocol soundness, a QROM result, adversarial hash freshness, or a Lean/six-kernel proof. Nor does it refute or repair the issues in PR #17. No on-chain execution, gas improvement, or successful attack is asserted. Its utility is to specify the missing field-sampling assumption and a sharp bound usable by subsequent transcript/refinement work.

## Reproduce

Save the code below outside the repository as `check_sampling.py`. Run `python3 -I check_sampling.py /path/to/pq-evm-blueprints-config` in a checkout containing the exact main commit above. It reads pinned source via `git show`, uses only Python's standard library, and executes no repository code. It prints the constants and four profile bounds, ending in PASS.

```python
"""Stdlib-only exact certificate; reads pinned source, never executes repository code."""
from collections import Counter
from decimal import Decimal, localcontext
from fractions import Fraction as F
from itertools import product
from math import comb, isqrt
from pathlib import Path
import json
import subprocess
import sys

PIN = '228432a314d98b8da7e27be35ec46505bfd7c094'
BASE = 'baselines/evm-leanpcs-verifier/'


def source(repo, name):
    return subprocess.check_output(['git', '-C', str(repo), 'show', PIN + ':' + BASE + name]).decode()


def tv_product(p, bits, dim):
    M = 2**bits
    q, r = divmod(M, p)
    return sum(F(comb(dim, k)*r**k*(p-r)**(dim-k)) *
        abs(F((q+1)**k*q**(dim-k), M**dim) - F(1, p**dim))
        for k in range(dim+1)) / 2


def test_small_models():
    for bits, p in [(3, 3), (3, 5), (3, 7), (4, 5), (4, 7), (4, 11), (4, 13)]:
        M = 2**bits
        q, r = divmod(M, p)
        counts = Counter((a % p, b % p) for a, b in product(range(M), repeat=2))
        assert len(counts) == p*p and sum(counts.values()) == M*M
        assert max(counts.values()) == (q+1)**2
        assert min(counts.values()) == q*q
        tv = sum(abs(F(v, M*M)-F(1, p*p)) for v in counts.values())/2
        assert tv == tv_product(p, bits, 2)
        # Test every possible cardinality against the tight maximum-atom bound.
        ordered = sorted(counts.values(), reverse=True)
        for d in range(p*p+1):
            assert sum(ordered[:d]) <= d*(q+1)**2
    return 7


def dec(x):
    return Decimal(x.numerator) / Decimal(x.denominator)


def query_interval(exponents_twice):
    scale = 10**60
    lo = F(isqrt(2*scale*scale), scale)
    hi = lo + F(1, scale)
    assert lo*lo < 2 < hi*hi
    lower = upper = F(0)
    for e in exponents_twice:
        if e % 2 == 0:
            lower += F(1, 2**(e//2))
            upper += F(1, 2**(e//2))
        else:
            lower += F(1, 2**(e//2))/hi
            upper += F(1, 2**(e//2))/lo
    return lower, upper


def main(repo):
    sol = source(repo, 'contracts/LeanPcs8288Verifier.sol')
    calc = source(repo, 'src/soundness.mjs')
    start = sol.index('function sampleFp5(')
    sampler = sol[start:sol.index('function readFp5(', start)]
    assert '0x3ffffffffffff' in sampler and '2130706433' in sol
    for shift in (50, 100, 150, 200):
        assert f'shr({shift}, h)' in sampler
    assert sampler.count('mod(') == 5 and 'mod(and(h, m50), P)' in sampler
    assert 'const foldSzErr = Math.pow(2, -foldSzBits)' in calc
    assert 'const sumcheckSzErr = Math.pow(2, -sumcheckSzBits)' in calc
    assert test_small_models() == 7
    p, bits, dim = 2130706433, 50, 5
    M = 2**bits
    q, r = divmod(M, p)
    assert (q, r) == (528416, 536342496)
    atom = F((q+1)**dim, M**dim)
    density = atom*p**dim
    assert F(1) < density < 1+F(71, 10**7)
    tv = tv_product(p, bits, dim)
    assert F(7518, 10**10) < tv < F(7519, 10**10)
    with localcontext() as ctx:
        ctx.prec = 65
        ln2 = Decimal(2).ln()
        result = {'pin': PIN, 'q': q, 'r': r,
            'max_atom': str(atom), 'density_ratio': str(dec(density)),
            'min_entropy_loss_bits': str(dec(density).ln()/ln2),
            'total_variation': str(dec(tv)), 'profiles': []}
        # These are the literal query schedules in the pinned calculator.
        profiles = [
            ('MCA_128',18,[21,18,15],[36,27,22],False,True),
            ('JOHNSON_128',18,[22,19,16],[56,45,37],True,True),
            ('JOHNSON_128_RATE18',18,[21,18,15],[72,54,44],True,True),
            ('MCA_128_MU20',20,[23,20,17],[36,27,22],False,False)]
        for name, mu, domains, queries, johnson, expected in profiles:
            section = calc.split(name + ': {', 1)[1].split('},', 1)[0]
            compact = ''.join(section.split())
            assert 'mu0:'+str(mu)+',' in compact
            assert 'logDomains:['+','.join(map(str,domains))+']' in compact
            assert 'queries:['+','.join(map(str,queries))+']' in compact
            assert 'powBits:22' in compact
            S = sum(2**(4+d)+2**(mu-4*i)+8 for i,d in enumerate(domains))+2*(mu-12)
            exps = [(queries[i]*(domains[i]-mu+4*i)*(1 if johnson else 2)+44) for i in range(3)]
            lower, upper = query_interval(exps)
            old = upper + F(S, p**5)
            new = upper + S*atom
            if expected:
                assert new <= F(1, 2**128)
            else:
                assert lower + S*atom > F(1, 2**128)
            result['profiles'].append({'name':name,'SZ_numerator':S,
                'uniform_bits_lower_bound':str(-dec(old).ln()/ln2),
                'sampled_bits_lower_bound':str(-dec(new).ln()/ln2),
                'field_corrected_calculator_meets_128':expected})
        print(json.dumps(result, indent=2))
    print('PASS: exact fiber counts, 7 exhaustive small models, density/TV bounds, source pins and 4 profile certificates')


if __name__ == '__main__':
    main(Path(sys.argv[1] if len(sys.argv)>1 else '.'))

```

## Sources

- https://github.com/MuncleUscles/pq-evm-blueprints/blob/228432a314d98b8da7e27be35ec46505bfd7c094/baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol
- https://github.com/MuncleUscles/pq-evm-blueprints/blob/228432a314d98b8da7e27be35ec46505bfd7c094/baselines/evm-leanpcs-verifier/src/soundness.mjs
