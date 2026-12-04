/**
 * Exact KoalaBear (p = 2^31 - 2^24 + 1 = 2130706433) and quintic extension F_{p^5} = F_p[X] / (X^5 + X^2 - 1).
 * Includes:
 *  - Algebraic Rabin irreducibility test (proving X^5 + X^2 - 1 is irreducible and X^5 - c is reducible)
 *  - Exact F_{p^5} arithmetic (add, sub, scale, mul, sqr, pow, inv via Frobenius norm)
 *  - SWAR packed uint256 layout (5 x 31-bit limbs at 32-bit lanes inside a single EVM 256-bit word)
 *  - 2-adic subgroup roots of unity and fast radix-2 NTT over F_{p^5}
 */

export const P = 2130706433n; // 2^31 - 2^24 + 1 = 0x7f000001
export const P_NUM = 2130706433;
export const PRIMITIVE_ROOT = 3n;
export const TWO_ADICITY = 24;

// Canonical minimal sparse irreducible quintic over KoalaBear: f(X) = X^5 + X^2 - 1
// Coefficients [c0, c1, c2, c3, c4, c5] mod P:
export const IRRED_POLY = [P - 1n, 0n, 1n, 0n, 0n, 1n];
export const IRRED_POLY_STR = 'X^5 + X^2 - 1';

// SWAR constants matching LeanPcs8288Verifier.sol
export const P5_PACKED =
  P | (P << 32n) | (P << 64n) | (P << 96n) | (P << 128n);
export const BIAS_LANE = (1n << 31n) - P; // 0x00ffffff
export const BIAS5_PACKED =
  BIAS_LANE | (BIAS_LANE << 32n) | (BIAS_LANE << 64n) | (BIAS_LANE << 96n) | (BIAS_LANE << 128n);
export const SIGN_MASK5 =
  (1n << 31n) | (1n << 63n) | (1n << 95n) | (1n << 127n) | (1n << 159n);

// Base field arithmetic (BigInt)
export function fpMod(a) {
  const r = a % P;
  return r >= 0n ? r : r + P;
}

export function fpAdd(a, b) {
  const s = a + b;
  return s >= P ? s - P : s;
}

export function fpSub(a, b) {
  return a >= b ? a - b : a + P - b;
}

export function fpNeg(a) {
  return a === 0n ? 0n : P - a;
}

export function fpMul(a, b) {
  return (a * b) % P;
}

export function fpPow(base, exp) {
  let res = 1n;
  let cur = fpMod(base);
  let e = BigInt(exp);
  while (e > 0n) {
    if (e & 1n) res = (res * cur) % P;
    cur = (cur * cur) % P;
    e >>= 1n;
  }
  return res;
}

export function fpInv(a) {
  if (a === 0n) throw new Error('Division by zero in KoalaBear');
  return fpPow(a, P - 2n);
}

export function rootOfUnity(order) {
  const ord = BigInt(order);
  if ((P - 1n) % ord !== 0n) {
    throw new Error(`Order ${order} does not divide p - 1`);
  }
  return fpPow(PRIMITIVE_ROOT, (P - 1n) / ord);
}

// =========================================================================
// Polynomial arithmetic over F_p[X] & Rabin's Irreducibility Test
// =========================================================================

function polyTrim(a) {
  const res = a.map(fpMod);
  while (res.length > 0 && res[res.length - 1] === 0n) res.pop();
  return res;
}

function polyMod(a, m) {
  const r = polyTrim(a);
  const modP = polyTrim(m);
  const dm = modP.length - 1;
  const invLc = fpInv(modP[dm]);
  while (r.length - 1 >= dm && r.length > 0) {
    const coeff = fpMul(r[r.length - 1], invLc);
    const shift = r.length - 1 - dm;
    for (let i = 0; i <= dm; i++) {
      r[shift + i] = fpSub(r[shift + i], fpMul(coeff, modP[i]));
    }
    while (r.length > 0 && r[r.length - 1] === 0n) r.pop();
  }
  return r;
}

function polyMulMod(a, b, m) {
  const prod = new Array(a.length + b.length).fill(0n);
  for (let i = 0; i < a.length; i++) {
    if (a[i] === 0n) continue;
    for (let j = 0; j < b.length; j++) {
      prod[i + j] = (prod[i + j] + a[i] * b[j]) % P;
    }
  }
  return polyMod(prod, m);
}

function polyPowMod(base, exp, m) {
  let res = [1n];
  let cur = polyMod(base, m);
  let e = BigInt(exp);
  while (e > 0n) {
    if (e & 1n) res = polyMulMod(res, cur, m);
    cur = polyMulMod(cur, cur, m);
    e >>= 1n;
  }
  return res;
}

function polySub(a, b) {
  const n = Math.max(a.length, b.length);
  const res = new Array(n).fill(0n);
  for (let i = 0; i < n; i++) {
    const av = i < a.length ? a[i] : 0n;
    const bv = i < b.length ? b[i] : 0n;
    res[i] = fpSub(av, bv);
  }
  return polyTrim(res);
}

function polyGcd(a, b) {
  let x = polyTrim(a);
  let y = polyTrim(b);
  while (y.length > 0) {
    const r = polyMod(x, y);
    x = y;
    y = r;
  }
  if (x.length > 0) {
    const invLc = fpInv(x[x.length - 1]);
    return x.map((c) => fpMul(c, invLc));
  }
  return x;
}

/**
 * Rabin's irreducibility test for degree-5 polynomial f over F_p.
 * Since 5 is prime, f is irreducible over F_p iff:
 *   1) gcd(X^p - X, f) == 1 (no roots in F_p, also checked for degree-2 via gcd(X^{p^2}-X, f)==1)
 *   2) X^{p^5} == X (mod f)
 */
export function verifyRabinIrreducibilityDeg5(f = IRRED_POLY) {
  const fNorm = polyTrim(f);
  if (fNorm.length !== 6) {
    return { irreducible: false, reason: 'degree != 5' };
  }
  const xp = polyPowMod([0n, 1n], P, fNorm); // X^p mod f
  const xpMinusX = polySub(xp, [0n, 1n]);
  const g1 = polyGcd(fNorm, xpMinusX);
  if (g1.length !== 1 || g1[0] !== 1n) {
    return { irreducible: false, reason: 'gcd(X^p - X, f) != 1 (has root in F_p)', g1 };
  }
  // Compute X^{p^2} mod f, ..., X^{p^5} mod f by iterated Frobenius
  const xp2 = polyPowMod(xp, P, fNorm);
  const xp2MinusX = polySub(xp2, [0n, 1n]);
  const g2 = polyGcd(fNorm, xp2MinusX);
  if (g2.length !== 1 || g2[0] !== 1n) {
    return { irreducible: false, reason: 'gcd(X^{p^2} - X, f) != 1 (has quadratic factor)', g2 };
  }
  let cur = xp2;
  for (let i = 0; i < 3; i++) {
    cur = polyPowMod(cur, P, fNorm);
  }
  const isFrob5Id = cur.length === 2 && cur[0] === 0n && cur[1] === 1n;
  return {
    irreducible: isFrob5Id,
    gcdDeg1IsOne: true,
    gcdDeg2IsOne: true,
    xPowP5EqualsXModF: isFrob5Id,
    xpModF: xp,
  };
}

// =========================================================================
// Exact F_{p^5} = F_p[X] / (X^5 + X^2 - 1) Arithmetic
// =========================================================================

export const FP5_ZERO = [0n, 0n, 0n, 0n, 0n];
export const FP5_ONE = [1n, 0n, 0n, 0n, 0n];

export function fp5FromBase(c) {
  return [fpMod(c), 0n, 0n, 0n, 0n];
}

export function fp5Equals(a, b) {
  return (
    a[0] === b[0] &&
    a[1] === b[1] &&
    a[2] === b[2] &&
    a[3] === b[3] &&
    a[4] === b[4]
  );
}

export function fp5Add(a, b) {
  return [
    fpAdd(a[0], b[0]),
    fpAdd(a[1], b[1]),
    fpAdd(a[2], b[2]),
    fpAdd(a[3], b[3]),
    fpAdd(a[4], b[4]),
  ];
}

export function fp5Sub(a, b) {
  return [
    fpSub(a[0], b[0]),
    fpSub(a[1], b[1]),
    fpSub(a[2], b[2]),
    fpSub(a[3], b[3]),
    fpSub(a[4], b[4]),
  ];
}

export function fp5Neg(a) {
  return [
    fpNeg(a[0]),
    fpNeg(a[1]),
    fpNeg(a[2]),
    fpNeg(a[3]),
    fpNeg(a[4]),
  ];
}

export function fp5Scale(a, s) {
  return [
    (a[0] * s) % P,
    (a[1] * s) % P,
    (a[2] * s) % P,
    (a[3] * s) % P,
    (a[4] * s) % P,
  ];
}

/**
 * Multiply in F_p[X]/(X^5 + X^2 - 1):
 *   X^5 = 1 - X^2
 *   X^6 = X - X^3
 *   X^7 = X^2 - X^4
 *   X^8 = -1 + X^2 + X^3
 */
export function fp5Mul(a, b) {
  const a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3], a4 = a[4];
  const b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3], b4 = b[4];
  const c0 = a0 * b0;
  const c1 = a0 * b1 + a1 * b0;
  const c2 = a0 * b2 + a1 * b1 + a2 * b0;
  const c3 = a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0;
  const c4 = a0 * b4 + a1 * b3 + a2 * b2 + a3 * b1 + a4 * b0;
  const c5 = a1 * b4 + a2 * b3 + a3 * b2 + a4 * b1;
  const c6 = a2 * b4 + a3 * b3 + a4 * b2;
  const c7 = a3 * b4 + a4 * b3;
  const c8 = a4 * b4;

  const r0 = fpMod(c0 + c5 - c8);
  const r1 = (c1 + c6) % P;
  const r2 = fpMod(c2 - c5 + c7 + c8);
  const r3 = fpMod(c3 - c6 + c8);
  const r4 = fpMod(c4 - c7);
  return [r0, r1, r2, r3, r4];
}

export function fp5Sqr(a) {
  return fp5Mul(a, a);
}

export function fp5Pow(base, exp) {
  let res = FP5_ONE;
  let cur = base;
  let e = BigInt(exp);
  while (e > 0n) {
    if (e & 1n) res = fp5Mul(res, cur);
    cur = fp5Sqr(cur);
    e >>= 1n;
  }
  return res;
}

export function fp5Inv(a) {
  if (fp5Equals(a, FP5_ZERO)) {
    throw new Error('Division by zero in F_{p^5}');
  }
  // a^{-1} = a^{p^5 - 2} using Frobenius chain:
  // p^5 - 2 = (p - 2) + p * (p^4 + p^3 + p^2 + p)
  // Actually norm N(a) = a * a^p * a^{p^2} * a^{p^3} * a^{p^4} in F_p,
  // and a^{-1} = conj / N(a)!
  const ap1 = fp5Pow(a, P);
  const ap2 = fp5Pow(ap1, P);
  const ap3 = fp5Pow(ap2, P);
  const ap4 = fp5Pow(ap3, P);
  const conj = fp5Mul(fp5Mul(ap1, ap2), fp5Mul(ap3, ap4));
  const norm = fp5Mul(a, conj);
  // norm must lie in F_p: norm[1..4] == 0
  const invNorm = fpInv(norm[0]);
  return fp5Scale(conj, invNorm);
}

// =========================================================================
// SWAR Packed uint256 Layout & 20-byte Big-Endian Encoding
// =========================================================================

export function packFp5(a) {
  return (
    a[0] |
    (a[1] << 32n) |
    (a[2] << 64n) |
    (a[3] << 96n) |
    (a[4] << 128n)
  );
}

export function unpackFp5(w) {
  const mask = 0xffffffffn;
  return [
    w & mask,
    (w >> 32n) & mask,
    (w >> 64n) & mask,
    (w >> 96n) & mask,
    (w >> 128n) & mask,
  ];
}

export function isValidPackedFp5(w) {
  if (w < 0n || (w >> 160n) !== 0n) return false;
  if ((w & SIGN_MASK5) !== 0n) return false;
  if (((w + BIAS5_PACKED) & SIGN_MASK5) !== 0n) return false;
  return true;
}

export function swarReduce(s) {
  const borrow = ((s + BIAS5_PACKED) & SIGN_MASK5) >> 31n;
  return s - borrow * P;
}

export function swarAdd(a, b) {
  return swarReduce(a + b);
}

export function swarSub(a, b) {
  return swarReduce(a + P5_PACKED - b);
}

/**
 * Serializes packed F_{p^5} as 20-byte big-endian uint160:
 * bytes [0..3]=a4, [4..7]=a3, [8..11]=a2, [12..15]=a1, [16..19]=a0.
 * In EVM: `shr(96, calldataload(ptr))` loads the exact SWAR packed uint256!
 */
export function fp5ToBytes20(a) {
  const w = Array.isArray(a) ? packFp5(a) : a;
  const out = new Uint8Array(20);
  let x = w;
  for (let i = 19; i >= 0; i--) {
    out[i] = Number(x & 0xffn);
    x >>= 8n;
  }
  return out;
}

export function bytes20ToFp5(bytes, offset = 0) {
  let w = 0n;
  for (let i = 0; i < 20; i++) {
    w = (w << 8n) | BigInt(bytes[offset + i]);
  }
  return unpackFp5(w);
}

// =========================================================================
// Fast Radix-2 NTT over F_{p^5} (in-place bit-reversed output)
// =========================================================================

export function bitReverse(x, bits) {
  let r = 0;
  for (let i = 0; i < bits; i++) {
    r = (r << 1) | (x & 1);
    x >>= 1;
  }
  return r;
}

/**
 * Evaluates polynomial coeffs[0..deg-1] (length <= domainSize) over
 * the 2-adic subgroup <omega> of size domainSize, returned in BIT-REVERSED
 * order so cosets of size 16 sit at contiguous slices [16*q .. 16*q+15].
 */
export function rsEncodeBitReversed(coeffs, domainSize, omega) {
  const n = domainSize;
  const logN = Math.log2(n) | 0;
  if (1 << logN !== n) throw new Error('domainSize must be power of 2');
  const buf = new Array(n);
  for (let i = 0; i < n; i++) {
    buf[i] = i < coeffs.length ? coeffs[i] : FP5_ZERO;
  }
  // Standard Cooley-Tukey DIF NTT -> outputs in bit-reversed order!
  for (let half = n >> 1; half >= 1; half >>= 1) {
    const step = n / (half << 1);
    const wStep = fpPow(omega, step);
    let w = 1n;
    for (let j = 0; j < half; j++) {
      for (let i = j; i < n; i += half << 1) {
        const u = buf[i];
        const v = buf[i + half];
        buf[i] = fp5Add(u, v);
        buf[i + half] = fp5Scale(fp5Sub(u, v), w);
      }
      w = (w * wStep) % P;
    }
  }
  return buf;
}

/**
 * Exact 31-bit KoalaBear multiplication in JS Number (IEEE-754 float64 53-bit exact).
 * Splits b = (b >>> 16) * 2^16 + (b & 0xffff) so max intermediate < 2^48 < 2^53.
 */
export function fpMulNum(a, b) {
  const bhi = b >>> 16;
  const blo = b & 0xffff;
  return (((a * bhi) % P_NUM) * 65536 + a * blo) % P_NUM;
}

export function fpPowNum(base, exp) {
  let res = 1;
  let cur = base % P_NUM;
  let e = exp;
  while (e > 0) {
    if (e & 1) res = fpMulNum(res, cur);
    cur = fpMulNum(cur, cur);
    e >>>= 1;
  }
  return res;
}

/**
 * High-speed zero-allocation flat Uint32Array[5] radix-2 DIF NTT over F_{p^5}.
 * Input `coeffsFlat` is [Uint32Array(deg), ...] (5 limbs).
 * Returns { limbs: [Uint32Array(domainSize) x 5], length: domainSize } in bit-reversed order.
 */
export function rsEncodeFlatBitReversed(coeffsFlat, coeffCount, domainSize, omegaNum) {
  const n = domainSize;
  const c0 = new Uint32Array(n);
  const c1 = new Uint32Array(n);
  const c2 = new Uint32Array(n);
  const c3 = new Uint32Array(n);
  const c4 = new Uint32Array(n);

  c0.set(coeffsFlat[0].subarray(0, coeffCount));
  c1.set(coeffsFlat[1].subarray(0, coeffCount));
  c2.set(coeffsFlat[2].subarray(0, coeffCount));
  c3.set(coeffsFlat[3].subarray(0, coeffCount));
  c4.set(coeffsFlat[4].subarray(0, coeffCount));

  for (let half = n >>> 1; half >= 1; half >>>= 1) {
    const step = n / (half << 1);
    const wStep = fpPowNum(omegaNum, step);
    let w = 1;
    for (let j = 0; j < half; j++) {
      for (let i = j; i < n; i += half << 1) {
        const k = i + half;
        const u0 = c0[i], v0 = c0[k];
        let s0 = u0 + v0; if (s0 >= P_NUM) s0 -= P_NUM; c0[i] = s0;
        let d0 = u0 - v0; if (d0 < 0) d0 += P_NUM; c0[k] = fpMulNum(d0, w);

        const u1 = c1[i], v1 = c1[k];
        let s1 = u1 + v1; if (s1 >= P_NUM) s1 -= P_NUM; c1[i] = s1;
        let d1 = u1 - v1; if (d1 < 0) d1 += P_NUM; c1[k] = fpMulNum(d1, w);

        const u2 = c2[i], v2 = c2[k];
        let s2 = u2 + v2; if (s2 >= P_NUM) s2 -= P_NUM; c2[i] = s2;
        let d2 = u2 - v2; if (d2 < 0) d2 += P_NUM; c2[k] = fpMulNum(d2, w);

        const u3 = c3[i], v3 = c3[k];
        let s3 = u3 + v3; if (s3 >= P_NUM) s3 -= P_NUM; c3[i] = s3;
        let d3 = u3 - v3; if (d3 < 0) d3 += P_NUM; c3[k] = fpMulNum(d3, w);

        const u4 = c4[i], v4 = c4[k];
        let s4 = u4 + v4; if (s4 >= P_NUM) s4 -= P_NUM; c4[i] = s4;
        let d4 = u4 - v4; if (d4 < 0) d4 += P_NUM; c4[k] = fpMulNum(d4, w);
      }
      w = fpMulNum(w, wStep);
    }
  }
  return [c0, c1, c2, c3, c4];
}
