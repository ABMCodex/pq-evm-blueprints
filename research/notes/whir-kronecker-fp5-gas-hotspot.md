# KoalaBear^5 arithmetic is 73% of LeanPcs8288Verifier execution gas; 14-mul Karatsuba fails on EVM while 5-MUL 64-bit Kronecker cuts it by 23%

Scope: `BENCHMARK-128BIT.md` L53 lever (4) and `LeanPcs8288Verifier.sol` at `MuncleUscles/pq-evm-blueprints@62577ac81cc2864dd95d7ee2bb7376a2edc1db52` (Apache-2.0; upstream baseline/vectors credited). Compiling `LeanPcs8288Verifier.sol` via `solc 0.8.37 --via-ir --optimize-runs 3000 --evm-version osaka` matches `leanpcs-8288-128bit.evm-artifact.v1.json` (`9,520 B`) sans 53-byte CBOR suffix. Pure `revm` (`pyrevm 0.3.7`, `LATEST`, minus `21,000+16*nz+4*z` intrinsic) matches `BENCHMARKS.md` L70-71 compute gas to zero diff: **`5,779,031`** (`MCA-128 B=256`) and **`9,351,266`** (`Johnson-128 B=256`); `BENCHMARK-128BIT.md` (`5,789,363`/`9,364,772`) adds `+10,332`/`+13,506` Solidity caller overhead.

## 1. Baseline `revm` phase attribution

Disjoint `gasleft()` probes (`0x6400..0x65a0`) capture every phase with `<0.09%` probe delta (`5,781,092` sum on `MCA-128 B=256`; `9,359,201` on `Johnson-128 B=256`):

| Phase (`LeanPcs8288Verifier.sol`) | MCA-128 | Share | Johnson-128 | Share |
| --- | ---: | ---: | ---: | ---: |
| `foldCoset4` butterfly+scale (`L269-302,437-455`) | 2,169,880 | 37.53% | 3,522,864 | 37.64% |
| `wTotal` shifts `evalPowKernelBase` (`L473-492,818-838`) | 1,499,607 | 25.94% | 2,331,535 | 24.91% |
| `clm` / `evalFinalPolyBase` (`L727-758`) | 593,164 | 10.26% | 979,510 | 10.47% |
| `foldCoset4` `bitRev+fpPow+inv` (`L430-435`) | 418,883 | 7.25% | 699,993 | 7.48% |
| `verifyMultiproof` Merkle (`L374-426`) | 338,841 | 5.86% | 575,741 | 6.15% |
| Leaf copy, `keccak256`, unpack (`L704-715`) | 261,646 | 4.53% | 424,659 | 4.54% |
| `squeezeIndices` + `verifyMultiproof` sort (`L331-372`) | 214,954 | 3.72% | 540,782 | 5.78% |
| Final sumcheck + fold (`L762-803`) | 120,648 | 2.09% | 120,648 | 1.29% |
| `wTotal_ood0` + `round_sumcheck` + setup + PoW | 163,469 | 2.83% | 163,469 | 1.75% |

`F_{p^5}` arithmetic (`foldButterfly`, `fp5Mul`) consumes **73.73%** (`MCA-128`) and **73.02%** (`Johnson-128`) of baseline compute gas.

## 2. Testing Lever (4) in `solc 0.8.37` + `revm`

1. **Stack-unrolling hits 16-slot limits:** Unrolling `foldButterfly` over live `u,v,yInv,s_0..4,t_0..4,a_0..4` fails `--via-ir` with `YulException: Cannot swap ... too deep in the stack by 4..8 slots`. Packed workarounds (`4d`/`4e`) add `+72,675`/`+10,200` gas (`MCA-128`).
2. **Lazy-mod on $t_k$ (`4h`):** Skipping `mod(...,P)` on $t_k=d_k+2p-s_k<3p$ using `OFF15=15p^2` shrinks runtime to `9,518 B` and saves **`51,000`** (`MCA-128`, `600/query`) / **`82,800`** (`Johnson-128`).
3. **14-`MUL` Karatsuba (`4j`, `4f`) regresses:** Trading 11 `MUL`s (`55 gas`) for ~30 `ADD/SUB/DUP/SWAP` ops (`3 gas` each, `1.67:1`) and `--via-ir` spills slows `fp5Mul` (`4j`, `10,616 B`) by **+41.48%** (`+2,397,434`) and `foldButterfly` (`4f`, `14,103 B`) by **+154.08%** (`+8,904,600`) on `MCA-128`.

## 3. 64-bit-lane 5-`MUL` Kronecker multiplication (`4k`, `4l`, `4n`)

For $p=2^{31}-2^{24}+1$, canonical $a_i,b_j<p$ give $4(p-1)^2=18{,}159{,}639{,}597{,}464{,}682{,}496<2^{64}$, yielding zero carry in 64-bit lanes. Packing $(2,2,1)\times(3,2)$ cuts 25 `MUL`s (`125 gas`) to **5 `MUL`s (`25 gas`)**:
- $A_{01}=a_0+2^{64}a_1$, $A_{23}=a_2+2^{64}a_3$, $A_{012}=A_{01}+2^{128}a_2$, $A_{34}=a_3+2^{64}a_4$; $B_{012}=b_0+2^{64}b_1+2^{128}b_2$, $B_{34}=b_3+2^{64}b_4$
- $M_0=A_{01}B_{012}$, $M_1=A_{23}B_{012}$, $M_2=A_{012}B_{34}$, $M_3=A_{34}B_{34}$, $M_4=a_4B_{012}$ ($<2^{254}$)
- $L=M_0+2^{128}M_1+2^{192}M_2$ gives $(c_0..c_3)$; $H=(M_1\gg192)+(M_2\gg128)+(M_3\ll64)+(M_4\gg64)$ gives $(c_5..c_8)$; $c_4=(M_1\gg128)\&m_{64}+(M_2\gg64)\&m_{64}+M_4\&m_{64}$.

`OFF5=5p^2` prevents underflow mod $(p,X^5+X^2-1)$. `foldButterfly` keeps `s=add(u,v)` packed in 32-bit lanes, packs $t_k<p$ into `(t012,t34)`, and `4n` pre-packs $\alpha$ at `0x900..0x980` per round.

## 4. Measured `revm` results & crossover impact

| Variant | Size | M1-Toy B=1 | MCA-128 B=256 | Johnson-128 B=256 |
| --- | ---: | ---: | ---: | ---: |
| `baseline` | 9,520 B | 608,933 | 5,779,031 | 9,351,266 |
| `4h_lazy_mod_t` | 9,518 B | 603,533 (-0.89%) | 5,728,031 (-0.88%) | 9,268,466 (-0.89%) |
| `4j_kara_fp5Mul` | 10,616 B | 963,334 (+58.20%) | 8,176,465 (+41.48%) | 12,884,072 (+37.78%) |
| `4f_kara_bf` | 14,103 B | 1,551,773 (+154.83%) | 14,683,631 (+154.08%) | 23,808,146 (+154.61%) |
| `4k_kron_fp5Mul` | **9,370 B** | 495,268 (-18.67%) | 5,009,411 (-13.32%) | 8,217,156 (-12.13%) |
| `4l_kron_bf` | 9,802 B | 555,203 (-8.82%) | 5,271,581 (-8.78%) | 8,527,406 (-8.81%) |
| `4n_kron_both` | 9,712 B | **435,085 (-28.55%)** | **4,441,016 (-23.15%)** | **7,294,350 (-22.00%)** |

Across all $B\in\{1,32,64,128,256\}$, `4n` keeps calldata unchanged and cuts compute gas by **`1,338,015`** (`MCA-128`) and **`2,056,916`** (`Johnson-128`):
- **`MCA-128 B=256`:** `4,441,016` exec + `855,104` calldata (`53,444 B`) = **`5,296,120`** Glamsterdam gas (`20,688`/claim; `<25k` $B^*$ `266 -> 212`, or `213` w/ `forge` overhead).
- **`Johnson-128 B=256`:** `7,294,350` exec + `1,394,752` calldata (`87,172 B`) = **`8,689,102`** (`33,942`/claim; $B^*$ `431 -> 348`).
- **`4n` phase cuts (`MCA-128`):** `foldCoset4` `-568,395`, `wTotal_shifts` `-577,215`, `round_post` `-82,550`, `final_sumcheck` `-47,625`, `ood0` `-45,085`, `round_sumcheck` `-15,240`.
- **Verification:** All 11 `vectors.json` proofs pass, both `tamperCases` revert, and `1,004` differential `(a,b,u,v,yInv,alpha)` tests (including `[p-1]^5`) match Python $\mathbb{F}_{p^5}$.

## 5. Overlap, limits, and sources

- **Overlap:** `pr-2/4/7/14` & `#6/8/11/13` are Lean proofs without EVM gas; `pr-15` covers query budgets; `pr-16` audits `soundness.mjs`; `#17` inspects `squeezeIndices`/memory/bytes statically without EVM runs.
- **Limits:** No Lean equivalence proof yet for Kronecker (`pr-7/14` need updating). Needs proof-size/query cuts to hit `1.5M`; inherits `pr-16`/`#17` soundness caveats; `pyrevm` omits `forge` caller overhead.
- **Sources:** `LeanPcs8288Verifier.sol`, `BENCHMARK-128BIT.md`, `BENCHMARKS.md`, `artifacts/vectors.json`, `artifacts/leanpcs-8288-128bit.evm-artifact.v1.json` (`62577ac81cc2864dd95d7ee2bb7376a2edc1db52`).

## 6. Reproduction

Install `solc@0.8.37` (`SOLC_MOD` if non-global) and `pyrevm==0.3.7`; save block as `repro.py` and run `python3 repro.py LeanPcs8288Verifier.sol leanpcs-8288-128bit.evm-artifact.v1.json vectors.json`:

```python
import json,re,subprocess,sys,pyrevm
SOL,ART,VEC=sys.argv[1:4]
src,art,vec=open(SOL).read(),json.load(open(ART)),json.load(open(VEC))
JS=("const s=require(process.env.SOLC_MOD||'solc'),fs=require('fs'),o=JSON.parse(s.compile(JSON.stringify("
 "{language:'Solidity',sources:{'C.sol':{content:fs.readFileSync(0,'utf8')}},settings:{viaIR:true,"
 "optimizer:{enabled:true,runs:3000},evmVersion:'osaka',outputSelection:{'*':{'*':['evm.bytecode.object','evm.deployedBytecode.object']}}}})));"
 "const e=(o.errors||[]).filter(x=>x.severity==='error');if(e.length)throw e[0].formattedMessage;"
 "const c=Object.values(o.contracts['C.sol'])[0];console.log(JSON.stringify({b:c.evm.bytecode.object,r:c.evm.deployedBytecode.object}));")
comp=lambda code:json.loads(subprocess.run(["node","-e",JS],input=code,capture_output=True,text=True,check=True).stdout)
def cd(d,cc,pid,ph):
 pf=bytes.fromhex(ph[2:]);pad=b"\0"*((-len(pf))%32)
 h=bytes.fromhex("83473f9f"if pid is None else"43ddb216")+bytes.fromhex(d[2:])+cc.to_bytes(32,"big")
 return h+((96).to_bytes(32,"big")if pid is None else pid.to_bytes(32,"big")+(128).to_bytes(32,"big"))+len(pf).to_bytes(32,"big")+pf+pad
def bench(name,code):
 c=comp(code);e=pyrevm.EVM(spec_id="LATEST");d,u="0x"+"1".zfill(40),"0x"+"2".zfill(40);e.set_balance(d,10**20);e.set_balance(u,10**20)
 a=e.deploy(d,bytes.fromhex(c["b"]));out={}
 for g,pid in[("m1Toy",0),("mca128",None),("johnson128",2)]:
  for b,v in vec[g].items():
   x=cd(v["depsHash"],v["claimCount"],pid,v["whirProofHex"]);nz=sum(1 for k in x if k);e.reset_transient_storage()
   r=e.message_call(u,a,calldata=x);assert e.result.is_success and r==(1).to_bytes(32,"big");out[(g,b)]=e.result.gas_used-(21000+16*nz+4*(len(x)-nz))
 m=vec["mca128"]["32"]
 for dh,ph in[(vec["tamperCases"]["tamperedDepsHash"],m["whirProofHex"]),(m["depsHash"],vec["tamperCases"]["brokenSumcheckProofHex"])]:
  e.reset_transient_storage()
  try:e.message_call(u,a,calldata=cd(dh,32,None,ph));assert not e.result.is_success
  except RuntimeError:pass
 print(name,len(c["r"])//2,out[("m1Toy","1")],out[("mca128","256")],out[("johnson128","256")]);return c,out
cb,rb=bench("base",src);assert("0x"+cb["r"])[:-106]==art["runtimeHex"][:-106]and len(cb["r"])//2==9520
i0,i1,i2=src.index("function fp5Mul(a, b)"),src.index("// Direct unpacked butterfly:"),src.index("function sampleFp5(")
om,ob=src[i0:i1],src[i1:i2]
lb=ob.replace("mstore(add(0xb00, sh), mod(sub(add(dk, TWO_P), sk), P))","mstore(add(0xb00, sh), sub(add(dk, TWO_P), sk))").replace("let c8 := mul(a4, t4)","let c8 := mul(a4, t4)\nlet OFF15 := 68098648554413752335").replace("OFF5","OFF15")
_,rh=bench("4h",src.replace(ob,lb));assert rb[("mca128","256")]-rh[("mca128","256")]==51000
def kron(add_s):
 S=lambda i,e:f"add({add_s(i)},{e})"if add_s else e
 return("let L:=add(add(M0,shl(128,M1)),shl(192,M2)) let H:=add(add(shr(192,M1),shr(128,M2)),add(shl(64,M3),shr(64,M4)))"
 " let m6:=0xffffffffffffffff let c5:=and(H,m6) let c6:=and(shr(64,H),m6) let c7:=and(shr(128,H),m6) let c8:=shr(192,H)"
 " let c4:=add(add(and(shr(128,M1),m6),and(shr(64,M2),m6)),and(M4,m6))"
 f" let r0:=mod(sub(add(OFF5,{S(0,'add(and(L,m6),c5)')}),c8),P) let r1:=mod({S(1,'add(and(shr(64,L),m6),c6)')},P)"
 f" let r2:=mod(add(sub(add(OFF5,{S(2,'and(shr(128,L),m6)')}),c5),add(c7,c8)),P)"
 f" let r3:=mod(add(sub(add(OFF5,{S(3,'shr(192,L)')}),c6),c8),P) let r4:=mod(sub(add(OFF5,{S(4,'c4')}),c7),P)"
 " r:=or(r0,or(shl(32,r1),or(shl(64,r2),or(shl(96,r3),shl(128,r4)))))}\n")
N="0xffffffff00000000"
km=(f"function fp5Mul(a,b)->r{{let m:=0xffffffff let a01:=or(and(a,m),shl(32,and(a,{N})))"
 f" let ah:=shr(64,a) let a23:=or(and(ah,m),shl(32,and(ah,{N}))) let a4:=shr(64,ah)"
 f" let a012:=or(a01,shl(128,and(ah,m))) let a34:=or(and(shr(32,ah),m),shl(64,a4)) let bh:=shr(64,b)"
 f" let b012:=or(or(and(b,m),shl(32,and(b,{N}))),shl(128,and(bh,m))) let b34:=or(and(shr(32,bh),m),shl(64,shr(64,bh)))"
 " let M0:=mul(a01,b012) let M1:=mul(a23,b012) let M2:=mul(a012,b34) let M3:=mul(a34,b34) let M4:=mul(a4,b012) "+kron(None))
sh=lambda v,k:f"shr(128,{v})"if k==4 else(f"and({v},m)"if k==0 else f"and(shr({32*k},{v}),m)")
dt="".join(f" let d{k}:=mulmod(sub(add({sh('u',k)},P),{sh('v',k)}),yInv,P) let t{k}:=mod(sub(add(d{k},TWO_P),{sh('s',k)}),P)"for k in range(5))
kb=("function foldButterfly(u,v,yInv)->r{let m:=0xffffffff let s:=add(u,v) let t012:=0 let t34:=0{"+dt+
 " t012:=or(t0,or(shl(64,t1),shl(128,t2))) t34:=or(t3,shl(64,t4))}"
 " let M0:=mul(mload(0x900),t012) let M1:=mul(mload(0x920),t012) let M2:=mul(mload(0x940),t34) let M3:=mul(mload(0x960),t34) let M4:=mul(mload(0x980),t012) "+kron(lambda k:sh("s",k)))
an=f"let a01:=or(and(alpha,0xffffffff),shl(32,and(alpha,{N}))) let ahi:=shr(64,alpha) let a2:=and(ahi,0xffffffff) let a4:=shr(64,ahi) mstore(0x900,a01) mstore(0x920,or(a2,shl(32,and(ahi,{N})))) mstore(0x940,or(a01,shl(128,a2))) mstore(0x960,or(and(shr(32,ahi),0xffffffff),shl(64,a4))) mstore(0x980,a4)"
_,rk=bench("4k",src.replace(om,km));assert rb[("mca128","256")]-rk[("mca128","256")]==769620
_,rn=bench("4n",re.sub(r"mstore\(0x900, and\(alpha.*?shr\(128, alpha\)\)",an,src.replace(om,km).replace(ob,kb),flags=re.S))
assert rb[("mca128","256")]-rn[("mca128","256")]==1338015 and rb[("johnson128","256")]-rn[("johnson128","256")]==2056916
print("PASS")
```
