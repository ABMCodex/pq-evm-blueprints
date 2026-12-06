# Sharp PeerDAS withholding bounds for coordinated and overlapping samples

Consider the 128-column rate-1/2 sampling model in the
[EIP-8479 draft snapshot](https://github.com/ethereum/EIPs/blob/6884a13b7afebc2fab68d6354964f06df53b80f4/EIPS/eip-8479.md)
and the pending `DAS.ReedSolomonSamplingSound` blueprint node. An
unrecoverable fixed withholding leaves at most 63 available columns.
[PR #29](https://github.com/MuncleUscles/pq-evm-blueprints/pull/29)
already gives the single-sampler hypergeometric formula and the
independent-sampler frontier. The result here replaces the independence
assumption with a joint schedule and gives a sharp worst-case bound under a
distinct-query budget. The underlying counting identity is standard.
[Verified Ethereum PR #40](https://github.com/MuncleUscles/verified-ethereum/pull/40)
studies authentication, receiver coverage and common sample indices across
blobs. The model here concerns one fixed hidden column set and overlap
across samplers.

## Exact law and minimax bound

Let `N` be the number of columns and `A` a fixed set of `a` available
columns. Fix any template of sampler query sets, then apply one uniformly
random column permutation to every set. The template may itself be random,
provided it is chosen independently of the permutation. Let `D` count the
distinct columns in the template's union. Conditional on a template with
`D=d`, its relabeled union is uniform among the `C(N,d)` sets of size
`d`. Exactly `C(a,d)` of those sets lie inside `A`. Therefore the
probability that **every** sampler misses withholding is
`E[C(a,D)/C(N,D)]`, using zero for `C(a,d)` when `d>a`.

More generally, suppose a scheduler may make arbitrarily correlated choices
but covers at most `b` distinct columns in every outcome. Its schedule is
chosen without access to the fixed hidden set. Average its miss probability
over all uniformly chosen `a`-element available sets. For each scheduler
outcome with `d` distinct queries, the fraction of available sets containing
the query union is `C(N-d,a-d)/C(N,a)=C(a,d)/C(N,d)` for `d<=a`
and zero otherwise. The ratio is nonincreasing in `d`, since each
successive ratio multiplies by `(a-d)/(N-d)` until it becomes zero.
The average is thus at least `C(a,b)/C(N,b)`. Some fixed available set
attains at least the average. A uniformly relabeled template with union
exactly `b` has the same miss probability for every available set, so it
attains the lower bound whenever that template is feasible. This establishes
the minimax value under the distinct-query cap.

Uniform individual sampler marginals do not determine the joint miss
probability. With five columns, three available, and two samples of size two,
identical, one-overlap, and disjoint two-sampler templates have uniform
marginals under shared relabeling and miss probabilities 3/10, 1/10, and 0,
respectively.

## PeerDAS design consequence

At `N=128, a=63`, the best possible miss probability under a 63-column
union cap is `1/C(128,63) > 2^-128` (124.149066 bits). The strict inequality
also follows directly from `C(128,63) < sum_i C(128,i) = 2^128`.
A template covering 64 distinct columns detects every fixed set of at least
65 withheld columns, regardless of relabeling. Consequently 64 distinct
columns are necessary in the minimax hard-budget model and sufficient for
this detection objective. This is a hard-cap bound. Randomized union sizes
can meet the target with a smaller *expected* union only if the resulting
mixture satisfies the exact law above. Even an expected union of 64 is
insufficient by itself. For example, choosing union sizes 62 and 66 with
equal probability gives expected union 64 but miss probability
`C(63,62)/(2 C(128,62)) > 2^-128`.

For `m` samplers each drawing `s` distinct columns, let them share exactly
`c` core columns and give each a private block disjoint from the core and
the other blocks. Then `D=c+m(s-c)`, feasible when `D<=128`. For
`c<s<=64`, the minimum sampler count in this schedule family is
`ceil((64-c)/(s-c))`. At `s=16`:

| Shared core | Minimum samplers | Distinct columns |
| ---: | ---: | ---: |
| 0 | 4 | 64 |
| 1 | 5 | 76 |
| 4 | 5 | 64 |
| 5 | 6 | 71 |
| 8 | 7 | 64 |
| 12 | 13 | 64 |
| 15 | 49 | 64 |

The independent baseline requires eight samplers of 16 columns for the
128-bit threshold in this model. Four with a coordinated disjoint schedule
use 64 total queries and always hit the fixed withheld set. Five samplers
with a common core of four also always hit it, with 80 total queries. These
examples motivate making distinct coverage or an explicit model of the
joint schedule part of the blueprint statement.

## Scope and reproduction

The model assumes fixed withholding and a scheduler with no prior knowledge
of the hidden set. An adversary able to observe or selectively answer
individual queries, or suppress reports from some samplers, requires a
different network model with an explicit guarantee on the **observed** union.
A coverage guarantee alone says nothing about authenticating openings or
reconstructing data. This note makes no claim about a deployed sampler,
custody group assignments, Reed–Solomon implementation correctness or
cryptographic security.

The checker below enumerates permutations and hidden sets separately for
small instances, compares both counts with the formula, and evaluates all
reported thresholds with exact rational arithmetic. Save the Python block and
run it with Python 3.12. The decimal bit count is for display only.

```python
"""Exact finite checks for the PeerDAS coordinated sampling note."""
from fractions import Fraction
from itertools import combinations, permutations
from math import comb, log2


def miss(n, available, distinct):
    return Fraction(comb(available, distinct), comb(n, distinct))


def common_core_union(samplers, per_sampler, core):
    return core + samplers * (per_sampler - core)


def verify_small_models():
    """Enumerate literal relabelings and independently enumerate hidden sets."""
    cases = 0
    for n in range(1, 7):
        labels = tuple(range(n))
        relabelings = tuple(permutations(labels))
        for available_count in range(n + 1):
            fixed_available = set(labels[:available_count])
            for distinct in range(n + 1):
                relabel_count = sum(
                    all(p[i] in fixed_available for i in range(distinct))
                    for p in relabelings
                )
                hidden_sets = list(combinations(labels, available_count))
                union = set(labels[:distinct])
                hidden_count = sum(union.issubset(a) for a in hidden_sets)
                expected = miss(n, available_count, distinct)
                assert Fraction(relabel_count, len(relabelings)) == expected
                assert Fraction(hidden_count, len(hidden_sets)) == expected
                cases += 1

    # Same marginal sample size and uniform marginals, different joint risks.
    fixed_available = {0, 1, 2}
    for first, second, expected in [
        ({0, 1}, {0, 1}, Fraction(3, 10)),
        ({0, 1}, {1, 2}, Fraction(1, 10)),
        ({0, 1}, {2, 3}, Fraction(0)),
    ]:
        hits = sum(
            all(p[i] in fixed_available for i in first | second)
            for p in permutations(range(5))
        )
        assert Fraction(hits, 120) == expected
    return cases


def main():
    cases = verify_small_models()
    threshold = Fraction(1, 2**128)
    assert miss(128, 63, 63) > threshold >= miss(128, 63, 64)
    assert (62 + 66) // 2 == 64
    assert (miss(128, 63, 62) + miss(128, 63, 66)) / 2 > threshold
    single = miss(128, 63, 16)
    assert single**7 > threshold >= single**8
    print(f"Exhaustive checks: {cases} parameter triples, plus 3 overlap models")
    print("16 columns/sampler; shared core; min samplers; union; exact threshold")
    for core in (0, 1, 4, 5, 8, 12, 15):
        samplers = next(
            m for m in range(1, 129)
            if common_core_union(m, 16, core) >= 64
        )
        distinct = common_core_union(samplers, 16, core)
        assert distinct <= 128
        assert miss(128, 63, distinct) <= threshold
        assert miss(128, 63, common_core_union(samplers - 1, 16, core)) > threshold
        print(f"{core:2} {samplers:2} {distinct:2} PASS")
    print(f"One 63-column union: {-log2(miss(128, 63, 63)):.6f} bits")
    print(f"Independent 16-column samplers: 7 fail, 8 pass")
    print("PASS: all threshold comparisons used exact fractions")


if __name__ == "__main__":
    main()
```
