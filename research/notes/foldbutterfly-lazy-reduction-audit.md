# Lazy-Reduction & Stack-Unrolling Audit for `foldButterfly` in `LeanPcs8288Verifier.sol`

Track `pq-evm-blueprints`, Front 1 (`README.md` Hotspot #4, L50). Audits `LeanPcs8288Verifier.sol` (`baselines/evm-leanpcs-verifier/contracts/LeanPcs8288Verifier.sol` L269–302) for exact arithmetic equivalence, `uint256` non-underflow/non-overflow margins, and EVM opcode savings under `KoalaBear^5` ($P = 2130706433$, irreducible $X^5 + X^2 - 1$).

## Summary of Findings

1. **Eliminating `5` `mod(..., P)` reductions on `t_0..t_4` preserves exact `KoalaBear^5` semantics:**
   In `foldButterfly(u, v, yInv)` (L269–302), each limb computes `sk = uk + vk < 2*P`, `dk = mulmod(uk + P - vk, yInv, P) < P`, and `t_k = mod(dk + TWO_P - sk, P)`. Dropping the intermediate `mod(..., P)` leaves `0 < t_k_lazy = dk + 2*P - sk < 3*P` (`<= 6,392,119,298 < 2^{33}`). Because all five final outputs `r0..r4` are reduced modulo `P` at L296–300 and `t_k_lazy ≡ t_k (mod P)`, the output is **bit-for-bit identical** for every canonical `(u, v, alpha, yInv) in [0, P)^5 x ...`.
2. **Exact `uint256` non-underflow & non-overflow proof (`OFF_LAZY = 12 * P^2`):**
   With `0 <= a_i < P` and `0 <= t_j < 3*P`, the largest subtracted cross-term is `c5 = a1*t4 + a2*t3 + a3*t2 + a4*t1 <= 4 * (P - 1) * (3*P - 1) < 12 * P^2`. Setting `OFF_LAZY = 12 * P^2 = 54,478,918,864,613,562,668` (`66` bits, `mod P == 0`) guarantees **zero `uint256` underflow** in `r0, r2, r3, r4`, while the maximum intermediate numerator `OFF_LAZY + 2*(P-1) + 8*(P-1)*(3*P-1)` is **`68` bits (`<< 256`)**, leaving **188 bits of headroom**.
3. **EVM opcode & memory-scratch elimination:**
   Unrolling the `k = 0..4` loop (L270–278) into stack variables eliminates **all `10` `mstore`s** (`0x9a0..0xa20`, `0xb00..0xb80`), **all `10` corresponding `mload`s** (L280–284, L296–300), **loop counter/branch overhead** (`5` `lt`/`iszero`/`jumpi`/`add`), and **`5` `MOD` instructions** (`5 * 5 = 25` gas) per `foldButterfly` call — saving `~140+` gas per call without altering any transcript byte or soundness bound (`>= 128.22`-bit `MCA-128` / `>= 128.61`-bit `Johnson-128` unchanged).

---

## Reproducible Verification (`5,004` Random & Corner Cases)

```python
import random

P = 2130706433
OFF_LAZY = 12 * P * P
max_val = OFF_LAZY + 2 * (P - 1) + 8 * (P - 1) * (3 * P - 1)
assert OFF_LAZY.bit_length() == 66 and max_val.bit_length() == 68 and max_val < (1 << 256)

def fold_orig(u, v, yInv, a):
    sk = [u[k] + v[k] for k in range(5)]
    t = [(((u[k] + P - v[k]) * yInv % P) + 2 * P - sk[k]) % P for k in range(5)]
    c5 = a[1]*t[4] + a[2]*t[3] + a[3]*t[2] + a[4]*t[1]
    c6 = a[2]*t[4] + a[3]*t[3] + a[4]*t[2]
    c7 = a[3]*t[4] + a[4]*t[3]
    c8 = a[4]*t[4]
    OFF5 = 5 * P * P
    return [
        (OFF5 + sk[0] + a[0]*t[0] + c5 - c8) % P,
        (sk[1] + a[0]*t[1] + a[1]*t[0] + c6) % P,
        (OFF5 + sk[2] + a[0]*t[2] + a[1]*t[1] + a[2]*t[0] - c5 + c7 + c8) % P,
        (OFF5 + sk[3] + a[0]*t[3] + a[1]*t[2] + a[2]*t[1] + a[3]*t[0] - c6 + c8) % P,
        (OFF5 + sk[4] + a[0]*t[4] + a[1]*t[3] + a[2]*t[2] + a[3]*t[1] + a[4]*t[0] - c7) % P,
    ]

def fold_lazy(u, v, yInv, a):
    sk = [u[k] + v[k] for k in range(5)]
    t = [((u[k] + P - v[k]) * yInv % P) + 2 * P - sk[k] for k in range(5)]
    c5 = a[1]*t[4] + a[2]*t[3] + a[3]*t[2] + a[4]*t[1]
    c6 = a[2]*t[4] + a[3]*t[3] + a[4]*t[2]
    c7 = a[3]*t[4] + a[4]*t[3]
    c8 = a[4]*t[4]
    assert OFF_LAZY + sk[2] + a[0]*t[2] + a[1]*t[1] + a[2]*t[0] >= c5
    return [
        (OFF_LAZY + sk[0] + a[0]*t[0] + c5 - c8) % P,
        (sk[1] + a[0]*t[1] + a[1]*t[0] + c6) % P,
        (OFF_LAZY + sk[2] + a[0]*t[2] + a[1]*t[1] + a[2]*t[0] - c5 + c7 + c8) % P,
        (OFF_LAZY + sk[3] + a[0]*t[3] + a[1]*t[2] + a[2]*t[1] + a[3]*t[0] - c6 + c8) % P,
        (OFF_LAZY + sk[4] + a[0]*t[4] + a[1]*t[3] + a[2]*t[2] + a[3]*t[1] + a[4]*t[0] - c7) % P,
    ]

rng = random.Random(42)
for _ in range(5000):
    u = [rng.randrange(P) for _ in range(5)]
    v = [rng.randrange(P) for _ in range(5)]
    a = [rng.randrange(P) for _ in range(5)]
    y = rng.randrange(P)
    assert fold_orig(u, v, y, a) == fold_lazy(u, v, y, a)
for u0 in (0, P - 1):
    for v0 in (0, P - 1):
        assert fold_orig([u0]*5, [v0]*5, P - 1, [P - 1]*5) == fold_lazy([u0]*5, [v0]*5, P - 1, [P - 1]*5)
```

## Limitations

- Non-formal research note; does not compile a modified `.sol` in `revm` or formalize EVM bytecode refinement in Lean 4 (`W3B.VerifierBytecodeRefinement`).
- Assumes canonical inputs `uk, vk, a_i, yInv in [0, P)` as maintained by `LeanPcs8288Verifier.sol`.
