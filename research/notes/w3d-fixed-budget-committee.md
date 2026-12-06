# Exact W3-D committee law under bounded rejection sampling

A finite retry cap preserves the law of one successful weighted draw from
a fixed set. Applying that cap repeatedly while deleting successful
validators can change the law of a *completed committee*. This note
gives the exact distortion and a correction with optimal completion
probability among rules that only retain or discard completed committees
from the capped sampler.

## Model and result

Use the proposal space from the W3-D weighted sortition baseline.
There are n validators with positive integer stakes w[j]. Each independent
trial samples one of Q = n*M index/coin pairs uniformly, with M at least
the maximum stake. An eligible j has w[j] accepting pairs. Remove each
selected validator from eligibility, while leaving the raw proposal
space unchanged. Fix positive stage budgets T[i] in advance for i = 0
through k-1, where 1 <= k <= n. Abort the committee on a timeout.

At remaining stake R, the probability of seeing a valid proposal within
T trials is f(T,R) = 1 - (1 - R/Q)^T. Add the probabilities that proposal
j is the first success at each trial. The resulting transition mass is
(w[j]/R)*f(T,R). For an ordered sequence pi of k distinct validators,
write P(pi) for its ideal weighted-without-replacement probability and
R_i(pi) for the stake before its ith selection. Its joint capped mass is

    P_cap(pi, completed) = P(pi) * product_i f(T[i], R_i(pi)).

This follows by multiplying the one-stage transition masses along pi.
On conditioning on completion, the product is a path-dependent likelihood
factor. For stakes (1,2,3), cap M=3, k=2 and one try per stage, the first
validator in completed committees has probabilities (5,8,9)/22, while
the ideal first validator has probabilities (1,2,3)/6. Indeed the capped
unconditional contribution for first j and second l is w[j]*w[l]/81.
Completion has probability 22/81. This changes the capture probability
of the event that the highest-stake validator is selected first.

### Exact repair and optimality

Let B_i be the total initial stake minus the sum of the i largest
stakes. It is positive for i<k and is the minimum possible remaining
stake at stage i. Before each trial, retain the baseline proposal rule.
When a proposal for j passes that rule, accept it with an additional
independent probability B_i/R. Implement the idealized extra gate by
drawing a uniform integer in [0,R) and accepting values below B_i.
The trial selects j with probability (B_i/Q)*(w[j]/R). Thus the capped
stage succeeds with probability f(T[i],B_i), independent of the previous
selections. Multiplying gives the exact ideal law conditional on full
completion and total success probability

    C = product_i f(T[i], B_i).

The added gate preserves the relative weight of every eligible validator.
No per-validator prefix sums are required after removing a validator:
maintain R by subtraction, and compute the B_i table once.

For comparison, consider *any* output-only correction of the original
capped procedure. It may keep or drop a completed ordered committee using
arbitrary extra randomness, and must produce the ideal law conditional
on retention. If its completion probability is C', the kept mass at
pi is C'*P(pi) and cannot exceed the original P(pi)*product_i f(T[i],R_i(pi)).
As P(pi)>0, C' is bounded by the minimum product over pi. Each factor is
monotone in R and R_i>=B_i. The sequence selecting the largest stakes
first attains every stage minimum simultaneously, so this global upper
bound is exactly C. The online correction achieves it with the same raw
trial budgets, using additional uniform draws only on baseline successes.
The comparison concerns algorithms that discard original output paths;
it does not bound general committee sampling algorithms.

### Timeout sizing

The rejection probability for the corrected committee is at most
sum_i (1 - B_i/Q)^T[i], by the product formula and union bound. For k
stages, each satisfying
(1 - B_i/Q)^T[i] <= 2^-(128+ceil(log2(k))), the full committee times out
with probability at most 2^-128. This is a timeout guarantee in the
independent-uniform model. It assumes exact uniform draws, keeps all
existing seed assumptions, and makes no claim about VRF security or gas.
A fixed bound on the number of unbiased bits for sampling a non-power-of-two
R is outside this model.

## Reproduce

Run this Python 3 snippet. It checks the path masses, optimality bound,
and the stage-thinning identity with exact rational arithmetic.

```python
from fractions import Fraction as F
from itertools import permutations, product
from math import prod

def success(t, r, q):
    return 1 - (1 - F(r, q)) ** t

for n in range(2, 5):
    for w in product(range(1, 4), repeat=n):
        q = n * max(w)
        for k in range(1, n + 1):
            budgets = tuple(1 + i % 2 for i in range(k))
            biggest = sorted(w, reverse=True)
            floors = [sum(w) - sum(biggest[:i]) for i in range(k)]
            optimal = prod(success(t, b, q)
                           for t, b in zip(budgets, floors))
            original_multipliers = []
            total_ideal = total_repaired = F(0)
            for pi in permutations(range(n), k):
                r = sum(w)
                ideal = original = repaired = F(1)
                for j, t, b in zip(pi, budgets, floors):
                    ideal *= F(w[j], r)
                    original *= sum((1 - F(r, q)) ** a * F(w[j], q)
                                    for a in range(t))
                    repaired *= sum((1 - F(b, q)) ** a * F(w[j], q) * F(b, r)
                                    for a in range(t))
                    r -= w[j]
                original_multipliers.append(original / ideal)
                assert repaired == ideal * optimal
                total_ideal += ideal
                total_repaired += repaired
            assert total_ideal == 1 and total_repaired == optimal
            assert min(original_multipliers) == optimal

w = (1, 2, 3)
raw_first = [F(x * (sum(w) - x), 81) for x in w]
assert sum(raw_first) == F(22, 81)
assert [x / sum(raw_first) for x in raw_first] == [F(x, 22) for x in (5, 8, 9)]
```

## Relation to the blueprint

[PR #74](https://github.com/MuncleUscles/pq-evm-blueprints/pull/74)
establishes the one-draw stake law. [PR #101](https://github.com/MuncleUscles/pq-evm-blueprints/pull/101)
proves the fixed-eligibility timeout result. [PR #100](https://github.com/MuncleUscles/pq-evm-blueprints/pull/100)
bounds capture under the ideal accepted-draw law, while
[PR #97](https://github.com/MuncleUscles/pq-evm-blueprints/pull/97)
studies count-conditioned capture under that law. Neither committee
argument analyzes conditioning on an entire sequence of finite retries.
The repair restores the target committee law before applying those
capture bounds. This submission supplies a counting argument and an
exact-rational cross-check, rather than a Lean proof.
