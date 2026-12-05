# Johnson-128 is not 128-bit under any published proven bound; MCA-128 rests on a conjecture reported false

Track `pq-evm-blueprints`, Challenge II (the `>= 128`-bit gate behind ladders II-B and II-C). Non-formal audit of `baselines/evm-leanpcs-verifier/src/soundness.mjs` at main `62577ac8`. Cited lines: fold term L67-69, OOD term L71-73, query terms L58-64, slack `johnsonSlack = 0` at L36, profiles L150-179. The calculator yields `Johnson-128` = 128.61 bits, called "unconditional" (README L20, BOUNTIES L14 and L83) and "Proven List-Decoding" (BENCHMARK-128BIT L29), and `MCA-128` = 128.22 bits.

**Sources.**
- WHIR, ePrint 2024/1586: Thm 4.3 (list size `1/(2 eta sqrt rho)`), Thm 4.7, Cor. 4.10 (unique-decoding MCA), Conj. 4.11 and Thm 5.2. Folds use the codes `C^(i,s) = RS[F, L_i^(2^s), m_i - s]` for `s = 1..k`.
- BCGM25, ePrint 2025/2051 (rev. 2026-05-19), Def. 9.1 / Thm 9.2: MCA for polynomial generators up to Johnson, with error `(tau+1/2)^7 n^2 / (3 rho^1.5 |F|)` for `gamma <= 1 - (1 + 1/(2 tau)) sqrt(rho)` and `tau >= 3`. The generator `(1, x)` has `d = 1`.
- BCHKS25, ePrint 2025/2055, Thm 1.5: line correlated agreement (not mutual) with `O(n)` exceptional `z`.
- Crites-Stewart, ePrint 2025/2046: WHIR's MCA up-to-capacity conjecture is false as formulated.
- arXiv 2611.15128: scalar combiners have worst-case MCA error `Omega(n/q)`.

Notation: `n` is the code's domain size, `log2 |F| = log2 p^5 = 154.943`. `Johnson-128` has `mu0 = 18`, `k = 4`, domains `2^22, 2^19, 2^16`, queries `(56, 45, 37)` and 22 grinding bits.

## Findings

1. **Regime.** MCA up to Johnson was WHIR's Conj. 4.11(1) and is now proven (BCGM25). The proven error grows as `n^2`, while the calculator's fold term `2^k |D| / p^5` has the linear, unique-decoding shape.
2. **The cap is 95.4 bits.** Take BCGM25 at its best trade-off, `tau = 3`. The first fold of round 0 (`n = 2^21`, `rho = 1/16`) then has error `2^-95.88`, and the 12 folds together `2^-95.40`. The calculator gives `2^-128.94` for this term. Optimising `tau` over 3..200 for the whole Theorem 5.2 sum (folds, `d* l/|F|`, OOD with list size, shift and query terms) gives at best **95.40 bits**, at `tau = 3`. Field terms set this cap, so no query count changes it.
3. **The cap cannot be fixed within KoalaBear^5.** For the folds to reach `2^-128`, the field needs `log2 |F| >= 187.54`. `p^6` (185.93) falls short and `p^7` (216.92) suffices. Over `p^5`, a single BCGM25 fold term is `<= 2^-128` only when `n <= 2^7.94`, at any rate.
4. **Little room remains.** Suppose BCHKS25's linear line bound held for MCA. The folds would still total `2^-118.02`, which needs `log2 |F| >= 164.92` (so `p^6` would do). At the `Omega(n/q)` floor the 12 folds sum to the `2^-132.85` scale. A future Johnson-regime analysis of the `(1, alpha)` fold at `|L_0| = 2^22` over `p^5` therefore has about 4.9 bits for its constant.
5. **Boundary effects.** Under the proven bound the per-query base is `(1 + 1/(2 tau)) sqrt(rho)`, not `sqrt(rho)` with slack 0. At `tau = 3` the three Johnson-128 query terms give 121.55, 124.49 and 124.77 bits. At `tau = 10` they give 130.06, 131.33 and 130.40, but the fold term rises to about `2^-85`. The OOD term at L71-73 also leaves out Thm 5.2's `l^2/2` list factor.
6. **MCA-128.** Its query base `rho` is MCA up to capacity (Conj. 4.11(2)), which Crites-Stewart report false as formulated. I do not show that their counterexample covers the smooth KoalaBear^5 domains used here. Separately, the calculator's own code gives 127.81 bits when slack `eta = 0.001` is added to the base, and 122.47 bits at `eta = 0.01`.
7. **The cheapest proven 128-bit schedule.** This uses unique decoding (Cor. 4.10 with Thm 5.2), list size 1, `delta_i = (1 - rho_i)/2 - 2^-30`, and the calculator's grinding. Each exact minimum is certified by checking every query vector with one query fewer:

| Domains | grinding 22 | grinding 30 |
|---|---|---|
| `2^22, 2^19, 2^16` | **341** (118, 113, 110) | 316 (109, 104, 103) |
| `2^21, 2^18, 2^15` | 361 (129, 118, 114) | 334 (119, 110, 105) |

The calculator uses 138 queries for `Johnson-128` and 85 for `MCA-128`. PR #15, merged into `research`, shows that 135 and 85 are minimal within the calculator's own model. A proven II-C baseline at these domains therefore needs about 2.5 times as many queries. I make no gas estimate.

**Consequence.** The II-C baseline (10,759,524 gas, `B* = 431`) is not a proven 128-bit configuration. Proven 128-bit WHIR over `KoalaBear^5` currently requires one of three things: unique decoding (item 7), a larger field, or a Johnson-regime analysis that has not yet been published. II-B profiles should name a conjecture that has not been reported false, state their `eta`, and use a field term with the right dependence on `n`.

## Self-check

- By hand: `7 log2 3.5 - log2 3 + 6 + 42 - 154.943 = -95.877`, and WHIR's Thm 4.7 form gives `34 + 37.253 - 154.943 = -83.69`.
- An earlier draft of this audit used `m = mu`, `n = |L|` and got -81.69. That was wrong, because Thm 5.2's first fold already has `m = mu - 1`.
- A separate log-domain JavaScript recomputation reproduces -95.88, -83.69 and -119.49. The witness (118, 113, 110) sums to `2^-128.138`, and (117, 113, 110) to `2^-127.756`.
- Importing the pinned `soundness.mjs` in node reproduces 128.61, 128.22 and 128.22, with 138, 85 and 170 queries.

## Limitations and counter-arguments

- Formulas were read from PDF text layers and should be checked against the typeset papers. A different leading constant would shift item 2 by a few bits, but not the `n^2` scaling.
- Newer MCA results could help, but only within the margin in item 4. The affine-combiner MCA of arXiv 2611.15128 changes the generator, so it does not cover the `(1, alpha)` fold.
- Round-by-round soundness with grinding subtracted is taken from the calculator, and Fiat-Shamir is not analysed. Item 7 counts the `d* l/|F|`, OOD and shift field terms, but no separate round-0 OOD sample, which would add at most one query.
- No Lean, bytecode or gas claim is made, and the deployed verifier's parameters are not audited.

## Reproduction

Save the script below as `w.py` and run `python3 -I w.py` (standard library only, about 7 s). It asserts each figure and prints `PASS`. For the calculator figures, run from the repository root at `62577ac8`:
`node -e "import('./baselines/evm-leanpcs-verifier/src/soundness.mjs').then(m=>{for(const k of ['MCA_128','JOHNSON_128'])console.log(k,m.evaluateWhirSoundness(m.PROFILES[k]))})"`

```python
from fractions import Fraction as Fr
from math import log2
P=2130706433;F=P**5;LF=log2(F);K=4
J=dict(dom=[22,19,16],q=[56,45,37],pw=22)
def codes(dom):  # WHIR Thm 5.2 fold codes RS[F,L_i^(2^s),m_i-s], s=1..k
  for i in range(3):
    for s in range(1,K+1):yield i,dom[i]-s,2.0**(18-K*i-dom[i])
def bcgm(ln,r,t):return 7*log2(t+.5)-log2(3)-1.5*log2(r)+2*ln-LF
def whir(ln,r):return 2*(ln+log2(r))-LF-7*log2(2*r**.5/20)
def bchks(ln,r,t):
  g=1-(1+1/(2*t))*r**.5
  return log2((2*(t+.5)**5+3*(t+.5)*g*r)/(3*r**1.5)*2**ln+(t+.5)/r**.5)-LF
def calc(dom,q,base):  # transcription of soundness.mjs L49-112, base(rho) = per-query base
  e=sum(base(2.0**(18-K*i-dom[i]))**q[i]*2**-22+2**-(LF-K-dom[i])+2**(18-K*i-LF)+2**(log2(8)-LF) for i in range(3))
  return round(-log2(e+2**(log2(12)-LF)),2)
M=([21,18,15],[36,27,22])
assert calc(J['dom'],J['q'],lambda r:r**.5)==128.61 and calc(*M,lambda r:r)==128.22
assert calc(*M,lambda r:r+.001)==127.81 and calc(*M,lambda r:r+.01)==122.47
ls=lambda xs:log2(sum(2.0**x for x in xs))
C=list(codes(J['dom']))
b=[bcgm(l,r,3) for _,l,r in C];w=[whir(l,r) for _,l,r in C];h=[bchks(l,r,3) for _,l,r in C]
assert [round(x,2) for x in (b[0],w[0],h[0])]==[-95.88,-83.69,-119.49]
assert [round(ls(x),2) for x in (b,w,h)]==[-95.4,-83.22,-118.02]
assert all(bcgm(21,1/16,t)>b[0] for t in range(4,200))
def total(t):  # full Thm 5.2 sum under BCGM25, eta=sqrt(rho)/(2t), list size t/rho, d*=3
  T=[]
  for i,l,r in C:T+=[bcgm(l,r,t),log2(3*t/r)-LF]
  for i in range(3):
    r=2.0**(18-K*i-J['dom'][i]);T.append(J['q'][i]*log2((1+1/(2*t))*r**.5)-J['pw'])
    if i:T+=[18-K*i+2*log2(t/r)-1-LF,log2(t/r*(J['q'][i-1]+1))-LF]
  return ls(T)
best=min((total(t),t) for t in range(3,201));assert (round(-best[0],2),best[1])==(95.4,3)
qb=lambda t:[round(J['q'][i]*-log2((1+1/(2*t))*2.0**((18-K*i-J['dom'][i])/2))+22,2) for i in range(3)]
assert qb(3)==[121.55,124.49,124.77] and qb(10)==[130.06,131.33,130.4]
print('needF',round(128+ls(b)+LF,2),'p^6',round(6*log2(P),2),'bchks needF',round(128+ls(h)+LF,2),
 'n/q sum',round(ls([l-LF for _,l,r in C]),2),'max log2 n',round((LF-128-7*log2(3.5)+log2(3))/2,2))
def ud(dom,pw,gap=30,M=400):  # Cor 4.10 + Thm 5.2, delta=(1-rho)/2-2^-gap, list size 1, exact
  f=sum(Fr(2**(dom[i]-s)+3,F) for i in range(3) for s in range(1,K+1))
  f+=sum(Fr(2**(18-K*i),2*F)+Fr(M+1,F) for i in (1,2))
  B=Fr(1,2**128)-f;D=gap*M+pw
  N=[2**(gap-1)+2**(gap-1-(dom[i]-18+K*i))+1 for i in range(3)]
  t=[[(N[i]**q)<<(D-gap*q-pw) for q in range(M)] for i in range(3)]
  ok=lambda S:S*B.denominator<=B.numerator<<D
  feas=lambda Q:next(((a,c,Q-a-c) for a in range(Q+1) for c in range(Q-a+1) if Q-a-c<M and ok(t[0][a]+t[1][c]+t[2][Q-a-c])),None)
  Q=sum(next(q for q in range(M) if ok(t[i][q])) for i in range(3))  # each term alone must fit
  while not feas(Q):Q+=1
  assert feas(Q-1) is None;return Q,feas(Q)
for d in([22,19,16],[21,18,15]):
  for pw in(22,30):print(d,pw,ud(d,pw))
print('PASS')
```
