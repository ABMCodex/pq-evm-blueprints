# Certified rounding for W3-D committee capture probabilities

This note gives a reproducible way to bracket the probability that a fixed stake
roster puts at least t adversarial validators in a k-seat committee. It uses the
ideal W3-D accepted-draw model from [PR #74](https://github.com/MuncleUscles/pq-evm-blueprints/pull/74):
at each draw, remove the chosen validator and choose among the remaining ones
with probability proportional to positive integer stake. It does not specify
seed generation or a finite retry schedule.

## Result

For a step g that is a positive power of two, round a stake w down to
max(1, g floor(w/g)) or up to g ceil(w/g). The lower roster rounds adversarial
stakes down and honest stakes up. The upper roster does the reverse. The exact
capture probabilities of these two rosters bound the original probability.
The intervals are nested when g is halved and become exact at g = 1. Identical
pairs (side, rounded stake) can be grouped and counted, losing no accuracy
on either rounded roster.

**Proof of the enclosure.** Associate independent unit exponential variables
E_j with individual validators. Rank ascending by T_j = E_j/w_j, breaking
ties arbitrarily on the probability-zero tie event. The first index's chance
of being j is the integral of w_j exp(-sum(w) x) over nonnegative x,
which is w_j/sum(w). Exponential memorylessness applied to the surviving
clocks after the first arrival gives the same law among survivors, so the
first k indices realize the W3-D ideal committee.

Use the same E_j for all three rosters. In the upper roster, adversarial
arrival times only decrease and honest ones only increase. For 1 <= t <= k
with enough validators on both sides for the comparison, capture is equivalent
to the t-th adversarial arrival preceding the (k-t+1)-th honest arrival.
Missing arrivals can be treated as +infinity, or the forced outcome handled
directly by side counts. Each order statistic moves in the same direction as
its contributing clocks. Hence capture on the original roster implies capture
on the upper roster, and capture on the lower implies capture on the original.
For powers of two, halving the grid step moves the lower and upper rounded
stakes weakly toward the originals in the appropriate directions. Apply the
same comparison again. Both rounded rosters equal the original at g = 1.

**Exact computation.** Let the remaining counts be n_i, class weight w_i
and side bit a_i (honest 0, adversarial 1). With s seats left and t' more
adversarial seats needed, condition on the first selected class:
state (s,t',n) has value sum_i n_i w_i/(sum_j n_j w_j) times the respective
child value at (s-1,t'-a_i,n-e_i), omitting empty classes. Return 1 when
t' <= 0 and 0 when t' exceeds remaining seats or remaining adversarial
validators. Thus counts suffice by induction on s, because equal class
members have the same transition and child. With c nonempty classes,
the number of stored states is at most binom(k+c,c): the number of
vectors of removals with sum at most k. For a fixed initial query the
remaining seats and threshold are determined by that removal vector.
This is a bound on cache states, not on fraction bit complexity.
Computational cost can grow quickly as the steps are refined or k grows.
A coarse grid need not improve a roster-independent bound.

## Comparison and scope

[PR #97](https://github.com/MuncleUscles/pq-evm-blueprints/pull/97) derives
a count-conditioned envelope from summary statistics and uses exact small-roster
enumeration as a check. [PR #100](https://github.com/MuncleUscles/pq-evm-blueprints/pull/100)
proves a binomial domination; [PR #107](https://github.com/MuncleUscles/pq-evm-blueprints/pull/107)
covers equal weights and [PR #126](https://github.com/MuncleUscles/pq-evm-blueprints/pull/126)
studies finite-retry correction. The contribution here is the W3-D
application of directional rounding with coupled lower and upper guarantees and
exact grouped evaluation, with a bracket that can be tightened as budget allows.
The weighted urn and the grouping recurrence are classical, see
[Agner Fog, 2008](https://doi.org/10.1080/03610910701790269).
The independent clocks are a proof device, not a protocol implementation.

Two different honest stake vectors can have the same A, H and maximum honest
stake but different risks. The script compares honest rosters (1,3,3) and
(2,2,3) with adversarial stakes (2,3) and a two-of-three threshold. It also
tests a synthetic 48-validator roster with distinct weights on a three-of-five
threshold. The two-sided enclosure supplies a decision about the model's
risk even when a summary-statistics upper bound is inconclusive. These are
illustrative rosters and no deployment estimates, gas claims, QROM security
or conclusions about biased seeds and finite retries follow from them.

## Reproduce

Extract the single Python code block and run it with Python 3.9+ (standard
library only, assertions enabled). The small-roster oracle enumerates ordered
committees separately from the rounded grouped recurrence. Assertions operate
on exact fractions. Printed decimals are rounded for display.

```python
from collections import Counter
from fractions import Fraction as F
from functools import cache
from itertools import permutations, product
from math import comb

def probability(roster, seats, threshold):
    groups = sorted(Counter(roster).items())
    classes = [group for group, _ in groups]
    start = tuple(count for _, count in groups)

    @cache
    def visit(left, need, remaining):
        if need <= 0:
            return F(1)
        if need > left or need > sum(n for (a, _), n in zip(classes, remaining) if a):
            return F(0)
        masses = [n * w for (_, w), n in zip(classes, remaining)]
        total = sum(masses)
        result = F(0)
        for i, ((a, _), mass) in enumerate(zip(classes, masses)):
            if mass:
                smaller = remaining[:i] + (remaining[i] - 1,) + remaining[i+1:]
                result += F(mass, total) * visit(left - 1, need - a, smaller)
        return result

    value = visit(seats, threshold, start)
    return value, visit.cache_info().currsize

def bounds(roster, seats, threshold, step):
    def rounded(upper):
        return [(a, (w + step - 1) // step * step if a == upper
                 else max(1, w // step * step)) for a, w in roster]
    return (probability(rounded(False), seats, threshold),
            probability(rounded(True), seats, threshold))

def brute(roster, seats, threshold):
    result = F(0)
    for order in permutations(range(len(roster)), seats):
        if sum(roster[i][0] for i in order) < threshold:
            continue
        remaining, mass = sum(w for _, w in roster), F(1)
        for i in order:
            w = roster[i][1]
            mass *= F(w, remaining)
            remaining -= w
        result += mass
    return result

points = tuple(product((False, True), (1, 2, 3)))
checks = 0
for n in range(1, 5):
    for roster in product(points, repeat=n):
        for k in range(1, n+1):
            t = k//2+1
            exact = brute(roster, k, t)
            lo, hi = F(0), F(1)
            for step in (4, 2, 1):
                (lower, _), (upper, _) = bounds(roster, k, t, step)
                assert lo <= lower <= exact <= upper <= hi
                lo, hi = lower, upper
            assert lo == hi == exact
            checks += 1
print("exhaustive roster/committee cases:", checks)

roster = [(i % 3 == 0, 80 + i) for i in range(48)]
k, t = 5, 3
W = sum(w for _, w in roster)
A = sum(w for a, w in roster if a)
h = max(w for a, w in roster if not a)
beta = min(F(1), F(A, W - (k-1)*h))
tail = sum(comb(k,j) * beta**j * (1-beta)**(k-j) for j in range(t,k+1))
@cache
def count_upper(i, c):
    if i == k:
        return F(c >= t)
    x, y = A - c, max(0, W - A - (i - c)*h)
    b = F(x, x+y) if x > 0 else F(0)
    stay = count_upper(i+1, c)
    move = count_upper(i+1, c+1)
    return max(stay, (1-b)*stay + b*move)

print("baseline upper:", f"{float(tail):.8f}")
print("PR #97 upper:", f"{float(count_upper(0, 0)):.8f}")
lo, hi = F(0), F(1)
for step in (32, 16, 8):
    (lower, lc), (upper, uc) = bounds(roster, k, t, step)
    assert lo <= lower <= upper <= hi
    lo, hi = lower, upper
    print(step, f"{float(lower):.8f}", f"{float(upper):.8f}", lc, uc)
assert hi < count_upper(0, 0) <= tail

# Same A, H, maximum honest stake, k and t; different exact probabilities.
fixed = [(True, 2), (True, 3)]
pair = [fixed + [(False, w) for w in honest]
        for honest in ((1, 3, 3), (2, 2, 3))]
values = [brute(r, 3, 2) for r in pair]
assert all(probability(r, 3, 2)[0] == value for r, value in zip(pair, values))
assert values[0] != values[1]
print("same-summary rosters:", *(str(v) for v in values))
```
