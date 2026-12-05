# Two arithmetic specializations in the hardened WHIR opening verifier

On all five published MCA vectors, the combined changes save **138,541 gas per opening**. On all five Johnson vectors, they save **209,341 gas**. At batch size 64, the pure verification call drops from 6,645,331 to 6,506,790 gas (2.08%) for MCA and from 10,730,181 to 10,520,840 (1.95%) for Johnson. The deployed runtime grows by 2,431 bytes. The measurements use main commit `4f856d4fbe2f9e253cac58a9ac6476ecbe6caa82`, the merge of PR #63. [Verifier and official vectors](https://github.com/MuncleUscles/pq-evm-blueprints/tree/4f856d4fbe2f9e253cac58a9ac6476ecbe6caa82/baselines/evm-leanpcs-verifier)

| Build | Runtime bytes | Toy gas saved | MCA gas saved | Johnson gas saved |
| --- | ---: | ---: | ---: | ---: |
| Upstream | 10,134 | 0 | 0 | 0 |
| Seven-step Horner | 11,161 | 0 | 103,840 | 174,640 |
| Dedicated extension-field square | 11,538 | 20,175 | 34,701 | 34,701 |
| Both | 12,565 | 20,175 | 138,541 | 209,341 |

Every build returned true on the 11 published positive vectors: one toy vector, and batch sizes 1, 32, 64, 128, 256 for each production profile. Each saving in the table held at every tested batch size in its profile. The counter is Anvil 1.7.1 Osaka revm's root callTracer gasUsed on verifyWhirOpeningPure, with identical calldata in each comparison. Repeated deployment incurs extra cost from the larger runtime. The measurements describe pure opening verification only and establish no gas ladder or cryptographic security claim.

## Seven-step Horner

The 64 packed coefficients have five canonical KoalaBear limbs each. Since the evaluation point is in the base field, each output limb can stay in its own EVM word across seven multiply-adds, followed by one modular reduction. The 63 steps split into nine such blocks. The specialization retains the upstream fallback for other coefficient counts.

Let p = 2,130,706,433. At a block boundary each accumulator u < p. If u < pᵏ and z,c < p, then uz+c ≤ (pᵏ−1)(p−1)+(p−1) < pᵏ⁺¹. Thus seven steps give u < p⁸ < 2²⁴⁸. Integer arithmetic is exact in each step; reducing once at the boundary gives the required residue. Eight steps can exceed 256 bits with all three inputs p−1. The full verifier saves 4,720 gas per final query, with 22 or 37 queries. A previous audit found that four-way unrolling of the original loop increased gas. PR #55 studies deferred reduction in foldButterfly. [Horner comparison](https://github.com/MuncleUscles/pq-evm-blueprints/pull/20) · [Butterfly audit](https://github.com/MuncleUscles/pq-evm-blueprints/pull/55)

## Extension-field square

The four syntactic calls fp5Mul(x,x) use the same five-limb operand twice. For A(X) = Σ aᵢXⁱ, compute each of the five diagonal and ten unordered off-diagonal products once; double the off-diagonal terms with shifts. The nine ordinary convolution coefficients c₀,…,c₈ are identical to the upstream self-product. Reduction by X⁵+X²−1 gives successive coefficients c₀+c₅−c₈, c₁+c₆, c₂−c₅+c₇+c₈, c₃−c₆+c₈, c₄−c₇. The upstream offset 5p² prevents unsigned underflow: every cᵢ < 5p² and each expression has at most one subtracted coefficient. All intermediate positive sums are below 25p² < 2⁶⁷. The implementation retains the original reduction modulo p and canonical packing. This specializes standard polynomial squaring for an existing multiplier. [Upstream multiplication formula](https://github.com/MuncleUscles/pq-evm-blueprints/pull/7)

## Reproduce

Check out the pinned commit. Save the JavaScript block below as `check.mjs` in a disposable directory, install `solc@0.8.37` with npm in that directory, and start a disposable `anvil --port 18548 --hardfork osaka --silent` using Anvil 1.7.1. Use Node 24. From the checkout, set `b=baselines/evm-leanpcs-verifier` and run `node /path/to/check.mjs "$b/contracts/LeanPcs8288Verifier.sol" "$b/artifacts/vectors.json"`. The runner checks source digests, compiles the four variants with identical settings, installs their runtimes in local Anvil, and prints bytes, gas and savings for every input.

```javascript
import assert from "node:assert/strict";
import {readFile} from "node:fs/promises";
import {createHash} from "node:crypto";
import solc from "solc";

async function pinned(path,sha) {
  const bytes=await readFile(path);
  assert.equal(createHash("sha256").update(bytes).digest("hex"),sha);
  return bytes.toString();
}
const base=await pinned(process.argv[2],"0596879fc75712e40fcd53dd96b9697117ac2f37bd236080dcccecc4d3757037");
const vectors=JSON.parse(await pinned(process.argv[3],"44ff9554334367a8b1cc3258506f2356ee49de616b3ce9f4dc1461dd33eb204b"));
const address="0x0000000000000000000000000000000000100000";
async function rpc(method,params) {
  const r=await fetch("http://127.0.0.1:18548",{method:"POST",headers:{"Content-Type":"application/json"},
    body:JSON.stringify({jsonrpc:"2.0",id:1,method,params})});
  const body=await r.json(); assert(!body.error,JSON.stringify(body.error)); return body.result;
}
assert((await rpc("web3_clientVersion",[])).includes("anvil"));
const word=n=>BigInt(n).toString(16).padStart(64,"0");
const limbs=["a","b","c","d","e"];
const extract=(j,w)=>j===0?`and(${w},0xffffffff)`:j===4?`shr(128,${w})`:`and(shr(${32*j},${w}),0xffffffff)`;
function horner(source) {
  const re=/            function evalFinalPolyBase\b[\s\S]*?\n            }/;
  const existing=source.match(re)[0].replace("evalFinalPolyBase","evalFinalPolyFallback");
  const step="ptr := sub(ptr,32) word := mload(ptr) "+
    limbs.map((a,j)=>`${a} := add(mul(${a},z),${extract(j,"word")})`).join(" ");
  const kernel=`function evalFinalPolyBase(coeffsMem,count,zBase) -> acc {
    if iszero(eq(count,64)) { acc := evalFinalPolyFallback(coeffsMem,count,zBase) leave }
    let p := 2130706433 let z := mod(zBase,p)
    let ptr := add(coeffsMem,shl(5,sub(count,1))) let word := mload(ptr)
    ${limbs.map((a,j)=>`let ${a} := ${extract(j,"word")}`).join(" ")}
    for {} gt(ptr,coeffsMem) {} {
      ${Array(7).fill(step).join("\n")}
      ${limbs.map(a=>`${a} := mod(${a},p)`).join(" ")}
    }
    acc := or(a,or(shl(32,b),or(shl(64,c),or(shl(96,d),shl(128,e)))))
  }`;
  return source.replace(re,existing+"\n"+kernel);
}
function square(source) {
  const kernel=`function fp5Square(a) -> r {
    ${limbs.map((_,j)=>`let a${j} := ${extract(j,"a")}`).join(" ")}
    let c5 := shl(1,add(mul(a1,a4),mul(a2,a3)))
    let c6 := add(shl(1,mul(a2,a4)),mul(a3,a3))
    let c7 := shl(1,mul(a3,a4)) let c8 := mul(a4,a4)
    let r0 := mod(sub(add(add(OFF5,mul(a0,a0)),c5),c8),P)
    let r1 := mod(add(shl(1,mul(a0,a1)),c6),P)
    let r2 := mod(add(sub(add(OFF5,add(shl(1,mul(a0,a2)),mul(a1,a1))),c5),add(c7,c8)),P)
    let r3 := mod(add(sub(add(OFF5,shl(1,add(mul(a0,a3),mul(a1,a2)))),c6),c8),P)
    let r4 := mod(sub(add(OFF5,add(shl(1,add(mul(a0,a4),mul(a1,a3))),mul(a2,a2))),c7),P)
    r := or(r0,or(shl(32,r1),or(shl(64,r2),or(shl(96,r3),shl(128,r4)))))
  }`;
  const re=/fp5Mul\((\w+), \1\)/g;
  assert.equal([...source.matchAll(re)].length,4);
  return source.replace("            function fp5Mul",kernel+"\n            function fp5Mul")
               .replace(re,"fp5Square($1)");
}
const saved=new Map();
for(const [label,source] of [["upstream",base],["Horner",horner(base)],["square",square(base)],["both",horner(square(base))]]) {
  const input={language:"Solidity",sources:{"LeanPcs8288Verifier.sol":{content:source}},settings:{
    viaIR:true,optimizer:{enabled:true,runs:3000},evmVersion:"osaka",
    outputSelection:{"*":{"*":["evm.deployedBytecode.object","evm.methodIdentifiers"]}}}};
  const out=JSON.parse(solc.compile(JSON.stringify(input)));
  assert(!out.errors?.some(e=>e.severity==="error"),JSON.stringify(out.errors));
  const evm=out.contracts["LeanPcs8288Verifier.sol"].LeanPcs8288Verifier.evm;
  const selector=evm.methodIdentifiers["verifyWhirOpeningPure(bytes32,uint32,uint8,bytes)"];
  const runtime=evm.deployedBytecode.object;
  await rpc("anvil_setCode",[address,"0x"+runtime]); console.log(label,"bytes",runtime.length/2);
  for(const [pid,profile] of ["m1Toy","mca128","johnson128"].entries()) {
    for(const [n,v] of Object.entries(vectors[profile])) {
      const hex=v.whirProofHex.slice(2), len=hex.length/2;
      const data="0x"+selector+v.depsHash.slice(2)+word(n)+word(pid)+word(128)+word(len)
          +hex.padEnd(64*Math.ceil(len/32),"0");
      const call={to:address,data,gas:"0xe4e1c0"};
      assert.equal(await rpc("eth_call",[call,"latest"]),"0x"+word(1));
      const tr=await rpc("debug_traceCall",[call,"latest",{tracer:"callTracer"}]); assert(!tr.error);
      const key=profile+"/"+n, gas=Number(BigInt(tr.gasUsed));
      if(label==="upstream") saved.set(key,gas);
      console.log(key,gas,saved.get(key)-gas);
    }
  }
}
```
