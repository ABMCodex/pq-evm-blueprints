# W3-D weighted sortition: count-conditioned committee-capture bound

Status: one research-note candidate. This is not a Lean theorem, six-checker result, accepted contribution, or PNP credit.

## Result and argument

The accepted theorem W3D.WeightedRejectionSortitionExact in PR #74 proves the exact law of one accepted draw and a stage-only adversarial bound. Its record explicitly leaves the history-dependent step to a committee-capture tail unproved. This note gives a count-conditioned upper envelope. Since this draft was opened, merged and credited PR #100 formally proved the broader constant-β adapted tail and the scaffold-specific committee bound. The candidate here is narrower: it retains the history-dependent state bound β(i,c), yielding a Bellman envelope that can be strictly tighter than PR #100's constant-β binomial tail. It is an extension candidate, not a claim to close the same gap first. PR #100 explicitly acknowledges draft #97 as proposing a sharper count-conditioned envelope, says it is cited, and says that envelope is not formalized in #100. In the five-validator example below, #100's stake-specific corollary requires beta' = A/(W-3h) = 4/2 = 2 > 1, so its beta<=1 hypotheses cannot certify that case; the generic lemma at beta=1 gives only the trivial bound 1, versus the count-conditioned 1/5.

Let A and H be the initial adversarial and honest stake totals, h the maximum stake of any positive-stake honest validator, and (i,c) a reachable history after i selections with c adversarial selections. Since each selected adversary has positive integer stake, remaining adversarial stake x is at most A-c. At most (i-c)h honest stake was removed, so remaining honest stake y is at least max(0,H-(i-c)h). The next adversarial probability x/(x+y) is therefore at most

    beta(i,c) = (A-c)/(A-c + max(0,H-(i-c)h)),

with beta=0 when A-c<=0. This uses monotonicity of x/(x+y) in x and y. It is conditional on the scaffold's weighted sampling without replacement and the stated integer-stake model.

For k draws and capture threshold t, set U_k(c)=1 when c>=t and 0 otherwise. Backwards, define

    U_i(c)=max(U_(i+1)(c),
               (1-beta(i,c))*U_(i+1)(c)+beta(i,c)*U_(i+1)(c+1)).

At any history, continuation is affine in its actual next-draw probability p in [0,beta]. Its maximum is at p=0 or p=beta. Backward induction thus bounds capture probability for any adapted process satisfying this state bound, even if its next-draw law depends on more than (i,c).

Also beta(i,c)<=b_i=A/(A+max(0,H-i*h)). Coupling each adaptive draw with an independent uniform variate bounds its indicator by a Bernoulli(b_i), so U is no larger than the stage-only Poisson-binomial tail. Example: five unit-stake validators, four adversaries, k=t=4 gives exact capture 1/5, U=1/5, and stage-only tail 4/5.

## Assumptions, scope, and prior art

Active stakes are positive integers; zero-stake validators are excluded. h is an input bound, not inferred from a deployed configuration. The sampler follows the pinned scaffold's accepted rejection-sampling law. This does not analyze seed bias or correlation, PREVRANDAO, proposer choice, censorship, a QROM game, or an end-to-end protocol. The recurrence argument is general under its conditional bound, but the executable enumeration below checks only the finite domain stated; it is not a formal proof for arbitrary inputs.

Current canonical research head, read from the live Git ref at 2026-12-06T15:14:37Z: 397f39155d0c233cf7875c92551cac9e5e94d374, the merge of PR #160 (W3C.ForsPlusC multi-target QROM bound), distinct from weighted-sortition committee capture. PR #97 is maintained as a single-commit candidate based on this exact head; hosted preflight is checked against it. The target semantics come from PqRollupConsensusSpec.lean at main@80798fa29af5bd37c95b65614eeb4e197a067603, node W3D.WeightedRejectionSortition; the baseline is not present in the research branch tree. Merged PR #74 proves exact one-draw stake proportionality and a per-draw bound; its credited record says the stochastic-domination step to a committee tail is outside its theorem. Merged PR #82 treats a distinct random-oracle selective-capture question. Merged [PR #100](https://github.com/MuncleUscles/pq-evm-blueprints/pull/100) proves a constant-beta adapted tail and the scaffold-specific committee bound; its body explicitly attributes the sharper count-conditioned proposal to draft [PR #97](https://github.com/MuncleUscles/pq-evm-blueprints/pull/97), says it is cited, and says it is not formalized in #100. The mathematical distinction is that #100 bounds each history by one constant beta and then uses a binomial tail, while #97 uses the state-varying beta(i,c) and Bellman recurrence; for the included five-validator case #100's stake corollary requires beta'=2>1 and its generic beta=1 bound is 1, whereas the candidate gives 1/5. Merged [PR #101](https://github.com/MuncleUscles/pq-evm-blueprints/pull/101) proves finite rejection retries for one fixed-eligibility draw, not multi-draw committee capture. Open PR #85 concerns QROM; merged PR #94 concerns the seed ratchet; open PR #98 concerns the EIPAA bridge. Merged PR #123 addresses LeanPCS round-0 sum-check soundness, and the newly merged PR #21 concerns a WHIR Kronecker FP5 gas hotspot and 5-MUL 64-bit reduction; this is a distinct WHIR target. These topics are distinct from weighted-sortition committee capture. These are public-scope checks only; private or unsubmitted work is unknown.

Policy v7 blob: 23453dbe6f74b73cb133537b02b8df063fa9f5b5. Current wallet intake blob: 8027f8a2c96f293a2340d2714716037c9ccc57ca; pinned PNP client af4b4ad93faed2d50a02ec0f17de108524758ebc. The official preflight limits a research-note Markdown blob to 12,000 UTF-8 bytes; this candidate is kept below 11,500 bytes.

## Reproduce

Extract the sole indented Python block below into check.py and run python3 check.py (Python 3.12+, standard library). It exhaustively checks all positive weight vectors in {1,2,3}^n for n=2..5, all adversarial subsets, k=1..n, every threshold, all reachable conditional states, exact weighted draws, and both tail comparisons.

    from fractions import Fraction as F
    from functools import lru_cache
    from itertools import product
    
    def beta(A,H,h,i,c):
        x=A-c
        return F(x,x+max(0,H-(i-c)*h)) if x>0 else F(0)
    
    def envelope(A,H,h,k,t):
        @lru_cache(None)
        def u(i,c):
            if i==k: return F(c>=t)
            b=beta(A,H,h,i,c); a=u(i+1,c); z=u(i+1,c+1)
            return max(a,(1-b)*a+b*z)
        return u(0,0)
    
    def tail(ps,t):
        d=[F(1)]+[F(0)]*len(ps)
        for n,p in enumerate(ps,1):
            z=[F(0)]*len(d)
            for c in range(n):
                z[c]+=d[c]*(1-p); z[c+1]+=d[c]*p
            d=z
        return sum(d[t:],F(0))
    
    def exact(ws,adv,k):
        @lru_cache(None)
        def visit(mask,c):
            if mask.bit_count()==k: return tuple(F(j==c) for j in range(k+1))
            left=[j for j,w in enumerate(ws) if w and not (mask>>j)&1]
            total=sum(ws[j] for j in left); out=[F(0)]*(k+1)
            for j in left:
                for r,p in enumerate(visit(mask|1<<j,c+(j in adv))):
                    out[r]+=F(ws[j],total)*p
            return tuple(out)
        return visit(0,0)
    
    def check_states(ws,adv,k,A,H,h):
        @lru_cache(None)
        def visit(mask,c):
            i=mask.bit_count()
            if i==k: return
            left=[j for j,w in enumerate(ws) if w and not (mask>>j)&1]
            total=sum(ws[j] for j in left)
            p=F(sum(ws[j] for j in left if j in adv),total)
            assert p<=beta(A,H,h,i,c),(ws,adv,k,mask,c,p,beta(A,H,h,i,c))
            for j in left: visit(mask|1<<j,c+(j in adv))
        visit(0,0)
    
    def main():
        checked=0; example=None
        for n in range(2,6):
            for ws in product((1,2,3),repeat=n):
                for bits in range(1<<n):
                    adv=frozenset(j for j in range(n) if bits>>j&1)
                    A=sum(ws[j] for j in adv); H=sum(ws)-A
                    h=max((ws[j] for j in range(n) if j not in adv),default=0)
                    for k in range(1,n+1):
                        check_states(ws,adv,k,A,H,h)
                        dist=exact(ws,adv,k)
                        stage=[F(A,A+max(0,H-i*h)) if A else F(0) for i in range(k)]
                        for t in range(1,k+1):
                            q=sum(dist[t:],F(0)); u=envelope(A,H,h,k,t); b=tail(stage,t)
                            assert q<=u<=b,(ws,adv,k,t,q,u,b)
                            checked+=1
                            if (ws,adv,k,t)==((1,1,1,1,1),frozenset({0,1,2,3}),4,4):
                                example=(q,u,b)
        assert checked==131004 and example==(F(1,5),F(1,5),F(4,5)),(checked,example)
        print("PASS: 131,004 exact-rational committee/threshold cases; state bounds and capture <= Bellman <= stage-only tail")
        print("W=(1,1,1,1,1), four adversaries, k=t=4: exact=1/5, Bellman=1/5, stage-only=4/5")
    
    if __name__=="__main__": main()
