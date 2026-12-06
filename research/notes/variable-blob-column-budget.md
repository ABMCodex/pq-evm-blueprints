# Exact commitment-count and column-payload bounds for variable-size PeerDAS

The [pinned EIP-8521 draft](https://github.com/frisitano/EIPs/blob/bed4c36026dabc30fb165b3a6f26be0afd7a5512/EIPS/eip-8521.md#L184-L274) leaves active count limits and complete-schedule serialization capacity open. Under its candidate charge, the exact attainable resource envelope can be computed before settling the activation rules. This note bounds the bytes of cell contents in one full column, an input to the network capacity calculation. SSZ offsets, proofs, commitments, paths and headers have separate costs.

## Exact envelope at an active blob-gas budget

One blob contributes one cell to each of 128 columns. Write its nominal data size as 1,024 times t, where t is one of 1, 2, 4, …, 512. The rate-1/2 codeword is twice that size, so its cell contributes 16t bytes to each column. The candidate gas charge adds a fixed 4,064 per commitment.

For a block with n commitments, write u for the sum of their t values and B for the active gas budget. Its gas charge is 4,064n + 1,024u and its full-column cell payload is 16u. For n > 0, the complete necessary and sufficient arithmetic test is

```text
n <= u
floor(u / 512) + popcount(u mod 512) <= n
4,064n + 1,024u <= B
```

Here popcount counts the ones in the binary representation. To prove the second inequality, repeatedly combine two equal powers below 512 into the next power. At termination the lower powers occur at most once. They encode the binary remainder, and the rest of the sum consists of 512s. Every merge reduced the term count, so the resulting term count is the minimum. Conversely, start with that minimum decomposition. Replacing any term larger than one with two halves increases the term count by exactly one and preserves the sum and size restrictions. The process can continue until all u terms are ones. Thus every count from the minimum through u is achievable. Zero commitments have zero gas and zero cell payload.

For a bound at a specified n, start at the smaller of 512n and floor((B − 4,064n)/1,024) and take the greatest u satisfying the test. The count is infeasible if B < 5,088n. As an inexpensive first check, the maximum count under gas alone is floor(B/5,088), attained with minimum-size blobs. Taking independent maxima for count and payload can describe a pair that no block can attain. The joint test also detects denomination gaps that a byte-division bound misses.

## Resource vectors

Use the draft's 135,136-gas reference unit. Multipliers below are arithmetic fixtures for candidate schedule budgets.

| Budget units | Commitments | Largest column cell payload | Unused blob gas |
| ---: | ---: | ---: | ---: |
| 1 | 2 | 1,536 B | 28,704 |
| 6 | 12 | 11,904 B | 192 |
| 9 | 239 | 3,824 B | 192 |
| 14 | 371 | 6,000 B | 160 |

For the first row, the raw capacity limit is 124 nominal KiB. Its binary expansion needs five blobs. The largest sum of at most two allowed powers below that cap is 96 KiB, realized by 64 + 32. This is a concrete case where rounding to nominal KiB still overstates the attainable column payload.

For a complete schedule, take the maximum over all active variable-profile budgets that the implementation must support. The calculation includes the budget for any variable-profile interval before the first scheduled entry, if the activation design allows such an interval. An empty sequence then reduces to the applicable fallback budget. With a fixed price rule and size set, the feasible pairs are nested as the budget grows, so the largest budget can be used once to compute the complete-schedule envelope. Implementations with additional execution, proof, transport or explicit count limits must intersect those constraints with the envelope.

## Independent check

The bitset recurrence below enumerates all reachable sums using exactly n blobs, truncated to the active gas budget. Its transitions add a legal size directly and use neither carries nor the closed-form count test. It checks every candidate sum for every feasible count at four budgets.

```python
def min_count(units):
    large, remainder = divmod(units, 512)
    return large + remainder.bit_count()

vectors = {
    (1, 2): (1536, 28704),
    (6, 12): (11904, 192),
    (9, 239): (3824, 192),
    (14, 371): (6000, 160),
}
sizes = [1 << exponent for exponent in range(10)]
for multiplier in (1, 6, 9, 14):
    budget = multiplier * 135136
    reachable = 1  # bit zero, with zero blobs
    for count in range(1, budget // 5088 + 1):
        ceiling = (budget - 4064 * count) // 1024
        next_reachable = 0
        for size in sizes:
            next_reachable |= reachable << size
        reachable = next_reachable & ((1 << (ceiling + 1)) - 1)
        expected = sum(
            1 << units for units in range(count, ceiling + 1)
            if min_count(units) <= count
        )
        assert reachable == expected, (multiplier, count)
        key = (multiplier, count)
        if key in vectors:
            maximum = reachable.bit_length() - 1
            assert (16 * maximum, budget - 4064 * count -
                    1024 * maximum) == vectors[key]
print("All four schedules match the exact envelope for every feasible count")
```

## Scope

The [EIP-8479 predecessor](https://github.com/frisitano/EIPs/blob/6884a13b7afebc2fab68d6354964f06df53b80f4/EIPS/eip-8479.md) fixes the geometry and pricing for the fixed profile. This result concerns the variable profile's proposed gas rule, including mixed blob sizes across transactions. It is an arithmetic resource bound for defensively sizing implementations. It does not settle fee transitions, proof throughput, activation, or end-to-end serialized sidecar length.
