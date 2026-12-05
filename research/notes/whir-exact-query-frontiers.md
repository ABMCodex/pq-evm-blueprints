# Exact query-budget frontiers for two pinned WHIR calculator schedules

Original note/checker: Apache-2.0. Upstream calculator and parameter studies are attributed, not claimed as our work.

## Result and scope

For mu0=18, kFold=4, finalVars=6 in the calculator at commit `62577ac81cc2864dd95d7ee2bb7376a2edc1db52`, we certify minimum total queries for grinding22..30, two schedules, and both MCA and zero-slack Johnson branches. This is a result about that published model, not a proof of WHIR soundness, the MCA conjecture, Fiat-Shamir/QROM security or EVM gas. No percentage gas saving is asserted.

Let p=2130706433, mu=(18,14,10), d=logDomains, a=d-mu and g be the same grinding parameter in all rounds. Transcribing soundness.mjs, including its final sumcheck:

S(d) = (sum_r(2^(4+d_r) + 2^mu_r + 8) +12) / p^5.
E_MCA(q,g,d) = S(d) + sum_r 2^(-(a_r*q_r+g)).
E_J(q,g,d) = S(d) + sum_r 2^(-(a_r*q_r/2+g)).

The threshold is E<=2^-128 in the calculator model. Query counts are nonnegative integers. The formula is sourced, not a stipulated cost model. Even Johnson here means only the calculator's zero-slack algebraic branch, not an independently validated reduction for the entire protocol.

## Complete finite optimality certificate

Each query-error term must separately fit the target, giving q_r>=ceil((128-g)/a_r) for MCA and ceil(2*(128-g)/a_r) for Johnson. This is only a starting lower bound. Find a feasible allocation of budget Q and check *every* triple of budget Q-1. If all exceed the target, every smaller budget is impossible: pad it to Q-1 and use the fact that increasing any query count decreases error. Thus the certificate covers all nonnegative triples, not a small search box.

MCA arithmetic is rational. Johnson odd half-powers are sqrt(2)/2^k. Integer isqrt bounds sqrt(2) between floor(sqrt(2)*2^256)/2^256 and its successor; the checker verifies their squares straddle2. Witness upper bounds are<=target and all predecessor lower bounds are>target. Intervals separate strictly in all36 cases, with no floating-point threshold. A separate min-plus convolution finds the same minimum budgets. It checks the search organization, not the underlying cryptographic assumption. The certificate file gives exact normalized rational bounds and witnesses.

## Frontier

Entries are ordered by grinding22,23,24,25,26,27,28,29,30:

- Domains(21,18,15), MCA:85,85,84,83,82,81,81,80,79.
- Domains(21,18,15), Johnson:170,168,167,165,164,162,160,159,157.
- Domains(22,19,16), MCA:68,67,67,66,65,65,64,64,63.
- Domains(22,19,16), Johnson:135,134,132,132,130,129,128,126,125.

Selected witnesses are MCA(21,18,15):g22->(36,27,22), g28->(34,26,21), g30->(34,25,20); MCA(22,19,16):g30->(25,21,17); Johnson(22,19,16):g22->(54,44,37), g30->(50,41,34).

At unchanged domains(21,18,15), grinding22->30 can reduce85 queries only to79, not by35–45%. This does not refute the README's *combined* higher-grinding + schedule recommendation. Domains(22,19,16) allow63 at grinding30 under MCA, but double each evaluation-domain size. This is a distinct prover-resource tradeoff. Other schedules and protocol improvements remain outside the claim. The published Johnson allocation(56,45,37), budget138, is feasible but not minimal in its own model:135 suffices. Actual verifier/transcript correctness and measured gas must be established separately before deployment.

## Reproduction and limits

Save the Python block below as check_frontier.py, then run `python3 check_frontier.py` (stdlib, no network/packages/wallet). It regenerates36 exact certificates, checks every predecessor triple and the independent DP. Local output was PASS for all36 points and source-profile/boundary checks. The upstream JS cross-check below also passed36 feasible and36 boundary witnesses. This is a nonformal note, not a Lean/six-kernel proof.

Parameter optimization, union bounds, exhaustive enumeration and min-plus convolution are established methods. The proposed increment is this pinned-model36-point certificate, exact Johnson interval thresholds and explicit separation of the two optimization effects. Inspected open PRs6,8,11,13,14 concern other nodes; the native ledger had4 records about field irreducibility, packed arithmetic, preimage injectivity and PeerDAS. This search does not establish global novelty.

Sources:
- Calculator/profiles: https://github.com/MuncleUscles/pq-evm-blueprints/blob/62577ac81cc2864dd95d7ee2bb7376a2edc1db52/baselines/evm-leanpcs-verifier/src/soundness.mjs
- Same commit, README hotspot2 and BENCHMARK-128BIT.md; koalabear5.mjs supplies P. No new proof of field construction is claimed.
- Prior study: https://ethresear.ch/t/on-the-gas-efficiency-of-the-whir-polynomial-commitment-scheme/21301
- Prior parameter sweep: https://github.com/privacy-ethereum/sol-spartan-whir/blob/main/whir_param_sweep.py

```python
"""Exact certificates for the pinned WHIR calculator, not a proof of WHIR security.

Python stdlib only. Both MCA and zero-slack Johnson branches are modeled.
All stochastic / reduction assumptions are inherited, not established here.
"""
from fractions import Fraction as F
from math import isqrt, ceil
import json
from pathlib import Path
P = 2130706433
TARGET = F(1, 2**128)
PREC = 256
ROOT = isqrt(2 << (2 * PREC))
SQRT_LO = F(ROOT, 2**PREC)
SQRT_HI = F(ROOT + 1, 2**PREC)
assert SQRT_LO**2 < 2 < SQRT_HI**2

def static_error(domains):
    return F(sum(2**(4+d) + 2**mu + 8 for d, mu in zip(domains, (18, 14, 10))) + 12, P**5)

def query_bounds(q, rate, grinding, branch):
    twice_exponent = 2*(q*rate+grinding) if branch == 'MCA' else q*rate+2*grinding
    if twice_exponent % 2 == 0:
        value = F(1, 2**(twice_exponent//2))
        return value, value
    scale = F(1, 2**((twice_exponent+1)//2))
    return SQRT_LO*scale, SQRT_HI*scale

def tables(domains, grinding, branch, limit=200):
    rates = [d-mu for d,mu in zip(domains,(18,14,10))]
    return [[query_bounds(q, rate, grinding, branch) for q in range(limit+1)] for rate in rates]

def compositions(total):
    for a in range(total+1):
        for b in range(total-a+1):
            yield a,b,total-a-b

def best_at(total, tab, static):
    best_lo, best_hi, winner = None,None,None
    for qs in compositions(total):
        lo = static+sum(tab[i][q][0] for i,q in enumerate(qs))
        hi = static+sum(tab[i][q][1] for i,q in enumerate(qs))
        if best_lo is None or lo<best_lo:best_lo=lo
        if best_hi is None or hi<best_hi:best_hi,winner=hi,qs
    assert best_lo is not None and best_hi is not None and winner is not None
    return best_lo,best_hi,winner

def frontier(domains, grinding, branch):
    tab=tables(domains,grinding,branch)
    static=static_error(domains)
    rates=[d-mu for d,mu in zip(domains,(18,14,10))]
    # Each nonnegative query-error term must separately fit TARGET.
    lower=sum(ceil(F((128-grinding)*(1 if branch=='MCA' else 2),r)) for r in rates)
    for budget in range(lower,200):
        lo,hi,qs=best_at(budget,tab,static)
        if hi<=TARGET:
            prev_lo,prev_hi,prev_q=best_at(budget-1,tab,static)
            assert prev_lo>TARGET
            return {'domains':list(domains),'branch':branch,'grinding':grinding,'queries':list(qs),'total':budget,'normalized_feasible_upper':str(hi/TARGET),'normalized_previous_lower':str(prev_lo/TARGET),'previous_best_queries':list(prev_q),'previous_compositions_checked':budget*(budget+1)//2}
        assert lo>TARGET, 'Interval ambiguity: increase PREC'
    raise AssertionError('Search limit exceeded')

def independent_dp(domains,grinding,branch,max_budget):
    # Different search organization: exact separable min-plus convolution.
    tab=tables(domains,grinding,branch,max_budget)
    dp=[F(0)]+[None]*max_budget
    for round_terms in tab:
        dp=[min((dp[t-q]+round_terms[q][1] for q in range(t+1) if dp[t-q] is not None),default=None) for t in range(max_budget+1)]
    return next(t for t,x in enumerate(dp) if x+static_error(domains)<=TARGET)

if __name__=='__main__':
    results=[]
    for ds in [(21,18,15),(22,19,16)]:
        for branch in ['MCA','Johnson']:
            for g in range(22,31):
                row=frontier(ds,g,branch)
                assert independent_dp(ds,g,branch,row['total'])==row['total']
                results.append(row)
                print(ds,branch,g,row['total'],row['queries'],flush=True)
    # Source-profile checks and infeasible boundary mutations.
    for branch,ds,g,qs in [('MCA',(21,18,15),22,(36,27,22)),('Johnson',(22,19,16),22,(56,45,37))]:
        tab=tables(ds,g,branch)
        assert static_error(ds)+sum(tab[i][q][1] for i,q in enumerate(qs))<=TARGET
    assert frontier((21,18,15),22,'MCA')['total']==85
    assert frontier((21,18,15),30,'MCA')['total']==79
    assert frontier((22,19,16),30,'MCA')['total']==63
    Path(__file__).with_name('certificates.json').write_text(json.dumps({'source_commit':'62577ac81cc2864dd95d7ee2bb7376a2edc1db52','sqrt_precision_bits':PREC,'results':results},indent=2))
    print('PASS: 36 frontier points, exhaustive predecessor certificates, independent DP and source-profile/boundary checks')
```

For the JS cross-check, save the following as compare.mjs beside certificates.json and the unchanged pinned soundness.mjs. Its imported koalabear5.mjs needs only `export const P = 2130706433n;` for this calculator; that constant is transcribed from the pinned upstream module. Run `node compare.mjs`.

```javascript
import fs from 'node:fs';
import assert from 'node:assert/strict';
import {evaluateWhirSoundness} from './soundness.mjs';
const certificates=JSON.parse(fs.readFileSync(new URL('./certificates.json',import.meta.url)));
let count=0;
for(const r of certificates.results){
 const profile={mu0:18,kFold:4,logDomains:r.domains,queries:r.queries,powBits:r.grinding,finalVars:6,johnsonSlack:0};
 const result=evaluateWhirSoundness(profile);
 const key=r.branch==='MCA'?'meetsMca128':'meetsJohnson128';
 assert.equal(result[key],true);
 const boundary=evaluateWhirSoundness({...profile,queries:r.previous_best_queries});
 assert.equal(boundary[key],false);
 count++;
}
console.log(`PASS: pinned upstream JS agrees on all ${count} feasible witnesses and ${count} infeasible predecessor minimizers`);
```
