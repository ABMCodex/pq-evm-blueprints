# PqPrivacyPool8288 does not bind the payout recipient: a valid spend can be copied and redirected, even with a sound verifier

Track `pq-evm-blueprints`, objective front (3), EIP-8288 commitment-nullifier privacy pools. Baseline: `MuncleUscles/pq-evm-blueprints@228432a` (`main`), `baselines/evm-leanpcs-verifier/contracts/PqPrivacyPool8288.sol`. PoC: https://github.com/JspIIV/pq-evm-blueprints/tree/788534b099888608ff50537855806452dec0be4d/poc (branch `pool-recipient-poc`).

This is defensive research on the track's own reference baseline. The contract is not deployed in production.

## Result

**Claim.** In `PqPrivacyPool8288.spend2In2Out`, the address that receives the withdrawn `feeValue` is not part of the statement the proof attests to. `encodeSpendDepClaim96` (pool L112-131) hashes `preimageHash = keccak256(merkleRoot, nf0, nf1, cm0, cm1, feeValue)` and then packs `(privacyCircuitVkHash, address(this), MODE_TAG_PRIVACY_SPEND, preimageHash, epoch)`. The payout (L190-193) goes to `feeRecipient`, or to `msg.sender` when `feeRecipient == 0`. Neither value reaches `claim96`, so it does not reach `depsHash` either.

So for a fixed accepted proof, the set of transactions that settle it is the same for every recipient. Anyone who sees a pending spend (a mempool watcher, a relayer, or the block builder) can resend the same verify and spend calldata with `feeRecipient` set to their own address. Their copy is included first and is paid. The honest transaction then reverts with `NullifierAlreadySpent`. The user's notes are consumed, the change commitments `cm0`/`cm1` are inserted, and the public output goes to the copier.

**Executable evidence.** `poc/poc.mjs` compiles the unmodified baseline pool (SHA-256 `d81eaa93e4f7a72d`, identical to `main@228432a`) with solc 0.8.30 (via-IR, `cancun`) and runs it in `@ethereumjs/vm` 8:

| pool | copier (recipient = copier, sent first) | honest user (recipient = user) | settle gas |
| --- | --- | --- | ---: |
| pinned `PqPrivacyPool8288` | succeeds, +1.0 ETH | reverts `NullifierAlreadySpent`, +0 | 184,279 |
| `PqPrivacyPool8288Fixed` (recipient bound) | reverts `ClaimNotApproved`, +0 | succeeds, +1.0 ETH | 184,404 |

The verifier in the harness is deliberately sound. `MockVerifier` accepts only the one proof registered for a given `depsHash` and writes the same transient slots (`0x8288` depsHash, `0x8289` claim count) that `LeanPcs8288Verifier.verify8288BatchProfile` writes (verifier L113-130). So the attack does not use any verifier weakness. It copies a proof that is correct for the claim it attests to.

## Why this is separate from PR #43 and from the open blueprint nodes

- **PR #43 (credited)** shows that the pinned verifier accepts proofs for every `depsHash`, so an attacker can forge any claim. Its fix binds `depsHash` to a constraint system under a verification key. That fix does not address this issue: after it, a valid proof still attests to `claim96`, and `claim96` still omits the recipient. A copier does not forge anything. They reuse the honest proof unchanged.
- **`W3B.MaliciousBuilder8288Sound`** (blueprint `leanpcs-8288-privacy`) says a builder cannot forge, reorder or omit dependency triples. PR #47 (credited) refutes the pinned predicate and proves an aligned repair: an injected claim that is not in the verified set yields a Keccak collision. The attack satisfies the repaired theorem, because the copier's claim is not injected. It is byte-for-byte the user's verified claim, since the recipient is not in it. The builder includes the user's genuine triple and puts its own spend of that same triple first. So neither the original nor the repaired node makes the pool safe against a builder. A pool-level property is missing (below).
- **PR #42 (open, conservation)** models `spend` without a recipient. Its invariants (`bal + fees = dep`, nullifier monotonicity, aligned batch dichotomy) all hold during the attack, because the value leaves the pool exactly once. Conservation cannot tell who was paid.

## Missing property

For the pool to be safe, an accepted spend must pay only the party the prover authorized:

> **RecipientBinding.** If `spend2In2Out(x, r)` settles against a verified `depsHash`, then the claim committed in `depsHash` determines `r`. Equivalently, for `r != r'` the claims `claim96(x, r)` and `claim96(x, r')` differ, so a proof for one is not a proof for the other except through a Keccak collision.

The pinned pool fails this trivially: `claim96(x, r)` does not depend on `r`. This is the standard design of mixer-style pools. Tornado Cash makes `recipient`, `relayer` and `fee` public inputs of the withdrawal SNARK for exactly this reason. The baseline drops it when it moves the statement into a DepClaim96.

## Suggested fix

1. Add the recipient to the preimage: `preimageHash = keccak256(merkleRoot, nf0, nf1, cm0, cm1, feeValue, feeRecipient)`, and pass `feeRecipient` into `encodeSpendDepClaim96`. The circuit behind `privacyCircuitVkHash` must then take the recipient as a public input, so the prover commits to it when proving. If relayers are paid, bind `relayer` and `relayerFee` the same way, as separate fields.
2. Remove the `feeRecipient == 0 ? msg.sender` fallback. Bound to `0`, it would let anyone who sends the transaction collect. Revert instead (`InvalidRecipient` in the PoC).
3. Add a regression test: the same proof and claim inputs with a different recipient must revert `ClaimNotApproved`.

`PqPrivacyPool8288Fixed.sol` in the PoC applies 1 and 2 and changes nothing else in the pool logic. Settling costs 125 more execution gas, from hashing 20 more bytes. The DepClaim96 stays 96 bytes, so the EIP-8288 batch layout, `claimCount` and the aligned prefix/suffix rule are unchanged.

## Reproduce

```sh
git clone -b pool-recipient-poc https://github.com/JspIIV/pq-evm-blueprints poc-repo && cd poc-repo/poc
npm ci && node poc.mjs     # prints the table above, exit code 0
```

SHA-256 prefixes: `src/PqPrivacyPool8288.sol` d81eaa93e4f7a72d (identical to baseline `main@228432a`), `src/PqPrivacyPool8288Fixed.sol` 705cd77589b200ae, `src/Harness.sol` b4fc30a3ece744a3, `poc.mjs` 6628e1e37252e71b.

## Limits

Non-formal: argued from the source and demonstrated by execution, not proved in Lean. The verifier is a sound stand-in, not the WHIR verifier, because PR #43 shows the pinned verifier would accept anything and would hide the point. Gas is execution gas inside `@ethereumjs/vm` (Cancun), not a Glamsterdam revm measurement, and covers only the settle call with the mock verifier. The fix changes the circuit's public inputs, and that circuit is not part of the baseline, so its side is described but not implemented. The `indexApprovedClaims`/`isClaimApproved` path has the same omission, since it approves the same `claim96`, but the PoC exercises only the direct-witness path.
