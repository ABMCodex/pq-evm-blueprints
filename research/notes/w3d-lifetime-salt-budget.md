# A lifetime hiding budget for W3-D commit-reveal voting

## Result and scope

The W3-D blueprint specifies fixed-width commit openings and tests the arithmetic bound
`4 |votes| (q + 1)^2 / 2^256` at one vote commitment. At the published caps
`|votes| = 2^8` and `q + 1 = 2^59`, this expression consumes the entire
`2^-128` budget. A deployment that promises **one joint** `2^-128` distinguishing
budget for a history of multiple commitments therefore needs different parameters
under a hybrid bound. This note derives the exact parameter frontier and an
optimal allocation of integer entropy bits across heterogeneous commitments.
It makes no claim that the single-hybrid QROM reduction has been established.

## Pinned specification and prior work

- The upstream [W3-D Lean scaffold, lines 278–305](https://github.com/MuncleUscles/pq-evm-blueprints/blob/772ca9778504ccade6df3a44b2749ef3dcea61da/baselines/pq-rollup-consensus-and-accounts/lean/PqRollupConsensusSpec.lean#L278-L305)
  states the encoding condition and the per-commitment arithmetic predicate.
- [The blueprint manifest at the same revision](https://github.com/MuncleUscles/pq-evm-blueprints/blob/772ca9778504ccade6df3a44b2749ef3dcea61da/blueprints/pq-rollup-consensus-and-accounts.blueprint.json)
  lists `W3D.QromCommitRevealVoting`.
- [PR 72](https://github.com/MuncleUscles/pq-evm-blueprints/pull/72) and
  [PR 85](https://github.com/MuncleUscles/pq-evm-blueprints/pull/85) address
  the scaffold predicate and its endpoint. [PR 87](https://github.com/MuncleUscles/pq-evm-blueprints/pull/87)
  addresses a concrete encoder and the 255-bit single-commit case.
  [PR 121](https://github.com/MuncleUscles/pq-evm-blueprints/pull/121)
  audits the gaps in earlier attempts. The merged [PR 135](https://github.com/MuncleUscles/pq-evm-blueprints/pull/135)
  constructs a concrete encoder and proves a hiding bound for its
  compressed-oracle game. The calculations below address a **joint** hiding
  budget and allocation across commitments.

## Conditional hybrid accounting

Fix a history shape with `N` challenged openings and define games `G_0,...,G_N`
by changing one challenged vote at a time. Keep the public context and vote
revelations outside the changing challenge data consistent in both experiments;
challenge votes must stay hidden over the measured horizon. The premise to be
proved elsewhere is an adjacent-game distinguishing bound in that *full*
environment:

`|Pr[A(G_i)=1] - Pr[A(G_(i-1))=1]| <= a_i / 2^h_i`, with
`a_i = 4 V_i (q_i+1)^2`.

Here `V_i` is the number of possible votes admitted by this premise, `q_i`
is the query cap justified by the hybrid analysis, and `h_i` is the salt
entropy delivered by the randomness mechanism under that analysis. Use fresh,
independent uniform salts if assuming `h_i` random bits; a 32-byte field by
itself supplies no entropy guarantee. Public later openings of reused salts
can invalidate that premise. A shared global cap `Q` may conservatively be
substituted for every `q_i` if the reduction justifies it. Disjoint context
tags alone do not justify splitting one quantum query across disjoint budgets.

Telescoping and the triangle inequality give the sufficient bound
`sum_i a_i 2^-h_i <= 2^-128`. Everything below is exact for *this bound*.
Exceeding it means the bound fails to certify that parameter choice. It does
not establish an adversary attaining the bound or any binding guarantee.

## Uniform entropy and query frontier

For uniform `h`, write `C = sum_i a_i`. For `C > 0`, the smallest
integer `h` certifiable by this inequality is
`128 + ceil(log2(C))`, equivalently `bit_length((C << 128)-1)`.
For uniform `q` and fixed `h`, the largest `q+1` is
`isqrt(floor(2^h / (2^130 sum_i V_i)))`. Both results follow by clearing the
positive denominators and rounding only in the direction imposed by the integer
domain. At `V_i=256` and the blueprint's original query cap, the following
numbers apply.

| Challenged commitments | Minimum entropy bits at original cap | Largest `q+1` retaining 256-bit salt |
|---:|---:|---:|
| 1 | 256 | 576460752303423488 |
| 2 | 257 | 407619307041649444 |
| 4 | 258 | 288230376151711744 |
| 256 | 264 | 36028797018963968 |
| 1048576 | 276 | 562949953421312 |

For the fixed 256-bit salt format this yields an actionable protocol parameter:
with `2^20` challenged commitments, cap the `q+1` in each adjacent bound at
`2^49` or lower if that conditional proof uses one shared cap. Changing
salt width would be a versioned encoding change, since the scaffold binds a
fixed-width tuple. Neither option changes the Keccak output size.

## Optimal allocation when entropy bits have equal cost

Suppose the encoding profile permits per-context salt widths and each extra
entropy bit costs one unit. Start at policy minima `h_i^0`. A bit added at
the current length `h_i` reduces the total bound by
`a_i 2^(-h_i-1)`. Repeatedly add a bit to an index with largest remaining
term. For each index the successive available gains form a nonincreasing
sequence. The maximum available head is therefore a maximum among all
unselected gains, including hidden suffixes. Stable tie breaking can take
earlier gains before later gains from the same sequence. Thus the first
`k` picks maximize total reduction among all allocations of `k` bits, and
the first feasible `k` minimizes total bits.

For three full-cap commitments and one with the same vote count but `q+1`
divided by four, all beginning at 256 bits, the optimum is
`(258,258,258,256)`. In units of the target budget the final sum equals
`1/4 + 1/4 + 1/4 + 1/16 = 13/16`; five extra bits can at best attain
`1/4 + 1/4 + 1/2 + 1/16 = 17/16`. With equal byte-rounded or EVM storage
costs this optimization objective changes and this bit-optimal result does not
imply a gas optimum.

## Reproduction

Run the following with Python 3.12 or newer using only its standard library.
The checks bracket every displayed frontier and compare greedy allocation
with exhaustive enumeration on 192 small instances.

```python
from fractions import Fraction
from itertools import product
from math import isqrt


def uniform_minimum(coefficients, target_bits=128):
    scaled = sum(coefficients) << target_bits
    return (scaled - 1).bit_length() if scaled else 0


def query_cap(salt_bits, vote_counts, target_bits=128):
    # Returned value bounds q+1. Zero means even a zero-query term exceeds budget.
    return isqrt(Fraction(1 << salt_bits, sum(vote_counts) << (target_bits + 2)).__floor__())


def allocate(coefficients, limit, minimum_bits):
    bits = [minimum_bits] * len(coefficients)
    terms = [Fraction(c, 1 << minimum_bits) for c in coefficients]
    while sum(terms) > limit:
        i = max(range(len(terms)), key=terms.__getitem__)
        bits[i] += 1
        terms[i] /= 2
    return tuple(bits)


if __name__ == "__main__":
    vote_count = 1 << 8
    query_plus_one = 1 << 59
    coefficient = 4 * vote_count * query_plus_one**2
    for commits in (1, 2, 4, 256, 1 << 20):
        salt = uniform_minimum([commits * coefficient])
        cap = query_cap(256, [commits * vote_count])
        assert Fraction(commits * coefficient, 1 << salt) <= Fraction(1, 1 << 128)
        assert Fraction(commits * coefficient, 1 << (salt - 1)) > Fraction(1, 1 << 128)
        assert 4 * commits * vote_count * cap**2 <= 1 << 128
        assert 4 * commits * vote_count * (cap + 1)**2 > 1 << 128
        print(commits, salt, cap)

    limit = Fraction(1, 1 << 128)
    coeffs = [coefficient, coefficient, coefficient, coefficient // 16]
    chosen = allocate(coeffs, limit, 256)
    print("Mixed deployment allocation:", chosen)
    assert chosen == (258, 258, 258, 256)

    # Independently enumerate all bit allocations that could beat the greedy solution.
    for coeffs in product(range(1, 5), repeat=3):
        for threshold in (Fraction(1, 2), Fraction(1), Fraction(2)):
            greedy = allocate(coeffs, threshold, 1)
            ceiling = sum(greedy) - 2
            feasible = [
                sum(test)
                for test in product(range(1, ceiling + 1), repeat=3)
                if sum(Fraction(c, 1 << h) for c, h in zip(coeffs, test)) <= threshold
            ]
            assert min(feasible) == sum(greedy)
    print("192 small allocation instances agree with exhaustive search.")
```
