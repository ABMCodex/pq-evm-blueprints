# Exact residual coverage over authenticated PeerDAS column openings

## Scope and input boundary

For one observation window, fix each blob root from a trusted source and
assign transports to vetted failure domains before counting. Union observations
within each common domain. Count a column only after verifying its opening
for the commitment, blob position and column index. Keep empty domains, and
deduplicate repeated indices within each domain. Do not mix roots or windows.
The count is a prerequisite for decoding, not a network-availability claim.

## Exact result

For a column c let O(c) be the set of domains with an accepted opening.
Let D be the number of columns with nonempty O(c), u_i the number with
O(c)={i}, and p_ij the number with O(c)={i,j}. For a fixed collection of
observations, the exact minimum remaining distinct coverage after up to
one domain loss is D - max_i u_i, and after up to two domain losses is
D - max_{i<j}(u_i + u_j + p_ij).

Proof: for a removal set F, an initially covered column vanishes exactly
when its entire nonempty support is in F. For a singleton F, only that
singleton bucket vanishes. For a pair F, exactly its two singleton buckets
and the matching pair bucket vanish; they are disjoint. Subtracting the
largest such loss gives the minimum, attained by a maximizing pair.
Monotonicity under removal makes the same result apply to "up to" two.
The formula does not assume probabilistic independence. Counting costs one
pass over the column-domain incidences and a scan over pairs of domains.
Because verified sets are subsets of reported sets, the worst-case verified
coverage cannot exceed the reported coverage.

## Multiple blobs under the same domain loss

For separate authenticated blob roots using the same failure-domain
universe, let R_b(r) be each blob's worst remaining count after up to r
losses. Every blob meets its threshold K_b under every allowed common
loss set exactly when min_b (R_b(r) - K_b) >= 0: the minimum over blobs
and the minimum over common loss sets commute. This does not require
independent loss events per blob.

## Novelty and evidence

[PR #13](https://github.com/MuncleUscles/pq-evm-blueprints/pull/13)
establishes opening properties for a seven-sibling single-blob model.
[PR #64](https://github.com/MuncleUscles/pq-evm-blueprints/pull/64)
proves the reconstruction threshold and independent sampling counts.
[PR #33](https://github.com/MuncleUscles/pq-evm-blueprints/pull/33) models
overlap under uniform relabeling, while [verified-ethereum #40](https://github.com/MuncleUscles/verified-ethereum/pull/40)
composes partial coverage. This note measures the exact worst residual
verified count under common domain removals and compares it to actual decoding.

The integration uses unmodified `BlobMatrix::build`, `merkle_path_for_cell`
and `verify_cell` at [leanVM d3228718](https://github.com/leanEthereum/leanVM/tree/d3228718029c792de015f75f469624ba2ac8f080/crates/lean_da).
That implementation uses twelve siblings and a count-mixed root, distinct
from PR #13's artifact. The harness decodes a complete parity coset using
the upstream field and additive NTT twiddles, or reads a complete systematic
coset. It does not implement arbitrary erasure decoding.

On two nonconstant blobs with four controlled domains, the verifier accepts
all 256 genuine openings and rejects a wrong count, row, column or sibling.
Predictions match the observed minima in all 12 pair-removal scenarios:
honest [64,64], corrupted-response [63,64]. Eleven scenarios reconstruct both
inputs byte-for-byte and regenerate the original commitment, despite zero
common column indices. In the remaining scenario the first blob has only 63
authenticated parity columns and the harness declines to decode it; the
other blob still reconstructs. The six upstream library tests pass.
This is not mainnet telemetry, a zkVM proof, or EIP-8479 conformance.

## Reproduce

Check out leanEthereum/leanVM at
`d3228718029c792de015f75f469624ba2ac8f080` (tested Rust 1.100.1).
Save the block below as `crates/lean_da/tests/coverage_reconstruction.rs`.
Run `cargo test --locked --release -p lean_da --test coverage_reconstruction -- --nocapture`
and `cargo test --locked --release -p lean_da --lib` from the leanVM root.

```rust
use lean_da::{BLOB_SYMBOLS, Blob, BlobMatrix, CELL_SYMBOLS, CELLS_PER_ROW, Hash, LOG_BLOB_SYMBOLS, LOG_CODEWORD_SYMBOLS, MERKLE_PATH_LEN, verify_cell};
use pcs::ntt::AdditiveNttF64;
use primitives::field::F64;
use std::collections::{BTreeMap, BTreeSet};

type Cell = [u128; CELL_SYMBOLS];
type Panel = [BTreeMap<usize, Cell>; 4];
const REQUIRED: usize = BLOB_SYMBOLS / CELL_SYMBOLS;

struct Observation {
    column: usize,
    cell: Cell,
    path: [Hash; MERKLE_PATH_LEN],
}

fn open(matrix: &BlobMatrix, blob: usize, column: usize) -> Observation {
    Observation {
        column,
        cell: *matrix.cell(blob, column).unwrap(),
        path: matrix.merkle_path_for_cell(blob, column).unwrap(),
    }
}

fn verify_domain(root: &Hash, count: usize, blob: usize, obs: Vec<Observation>) -> BTreeMap<usize, Cell> {
    obs.into_iter()
        .filter(|o| verify_cell(root, count, blob, o.column, &o.cell, &o.path))
        .map(|o| (o.column, o.cell))
        .collect()
}

fn predicted_two_loss_min(panel: &Panel) -> usize {
    let mut by_mask = [0; 16];
    for column in 0..CELLS_PER_ROW {
        let mask = (0..4).filter(|&i| panel[i].contains_key(&column)).map(|i| 1 << i).sum::<usize>();
        by_mask[mask] += 1;
    }
    let total = by_mask[1..].iter().sum::<usize>();
    let max_loss = (0..4).flat_map(|a| (a+1..4).map(move |b| (a,b)))
        .map(|(a,b)| by_mask[1<<a] + by_mask[1<<b] + by_mask[(1<<a)|(1<<b)]).max().unwrap();
    total - max_loss
}

fn surviving(panel: &Panel, a: usize, b: usize) -> BTreeMap<usize, Cell> {
    panel.iter().enumerate().filter(|(i,_)| *i!=a && *i!=b)
        .flat_map(|(_,columns)| columns.iter().map(|(c,v)| (*c,*v))).collect()
}

// Decode a complete parity coset using the official NTT's exact twiddles.
// Inverse butterflies are applied to coset block 1 (not the systematic block).
// Forward evaluation on block 0 gives the original systematic symbols.
fn decode_parity(w: &[u128]) -> Vec<u128> {
    assert_eq!(w.len(), BLOB_SYMBOLS);
    let mut lanes: Vec<F64> = w.iter().flat_map(|&v| [F64(v as u64),F64((v>>64) as u64)]).collect();
    let ntt = AdditiveNttF64::standard(LOG_CODEWORD_SYMBOLS);
    for layer in (1..=LOG_BLOB_SYMBOLS).rev() {
        let half = 2 << (LOG_BLOB_SYMBOLS-layer);
        let block_start = 1 << (layer-1);
        for (b,block) in lanes.chunks_exact_mut(2*half).enumerate() {
            let tw = ntt.twiddle(layer,block_start+b);
            let (top,bot) = block.split_at_mut(half);
            for (u,v) in top.iter_mut().zip(bot) {
                *v = *v + *u;
                *u = *u + *v * tw;
            }
        }
    }
    let mut eval = vec![F64::ZERO; 4*BLOB_SYMBOLS];
    eval[..2*BLOB_SYMBOLS].copy_from_slice(&lanes);
    ntt.encode_interleaved_in_place(&mut eval,2,1);
    eval[..2*BLOB_SYMBOLS].chunks_exact(2).map(|v| v[0].0 as u128 | ((v[1].0 as u128)<<64)).collect()
}

fn flatten_coset(cells: &BTreeMap<usize, Cell>, start: usize) -> Option<Vec<u128>> {
    let mut words = Vec::with_capacity(BLOB_SYMBOLS);
    for i in start..start+REQUIRED {
        words.extend_from_slice(cells.get(&i)?);
    }
    Some(words)
}

fn decode(cells: &BTreeMap<usize, Cell>) -> Option<Vec<u128>> {
    flatten_coset(cells, 0).or_else(|| flatten_coset(cells, REQUIRED).map(|x| decode_parity(&x)))
}

fn payload(blob: usize) -> Blob {
    std::array::from_fn(|i| {
        let word = (i as u128 + 1) ^ ((blob as u128 + 3) << 87);
        word.wrapping_mul(0x9e3779b97f4a7c15f39cc0605cedc835u128).rotate_left((i % 128) as u32)
    })
}

#[test]
fn authenticated_openings_then_recover_after_each_pair() {
    assert_eq!(REQUIRED,64);
    assert_eq!(CELLS_PER_ROW,128);
    assert_eq!(MERKLE_PATH_LEN,12);
    let original = [payload(0),payload(1)];
    let matrix = BlobMatrix::build(&original).unwrap();
    let root = matrix.commitment();
    println!("commitment={}", root.iter().map(|x| format!("{x:02x}")).collect::<String>());
    for blob in 0..2 {
        for c in 0..CELLS_PER_ROW {
            let o=open(&matrix,blob,c);
            assert!(verify_cell(&root,2,blob,c,&o.cell,&o.path));
        }
    }
    let example=open(&matrix,0,127);
    assert!(!verify_cell(&root,1,0,127,&example.cell,&example.path));
    assert!(!verify_cell(&root,2,1,127,&example.cell,&example.path));
    assert!(!verify_cell(&root,2,0,126,&example.cell,&example.path));
    let mut bad_path=example.path;
    bad_path[0][0] ^= 1;
    assert!(!verify_cell(&root,2,0,127,&example.cell,&bad_path));

    for compromised_fixture in [false,true] {
        let panels: [Panel;2] = std::array::from_fn(|blob| {
            std::array::from_fn(|domain| {
                let start = if blob==0 { REQUIRED } else { 0 };
                let mut observations: Vec<_> = (start..start+REQUIRED).map(|c| open(&matrix,blob,c)).collect();
                if compromised_fixture && blob==0 && domain>=2 {
                    observations.last_mut().unwrap().cell[0] ^= 1;
                }
                // Duplicate an already authenticated response; it must not increase coverage.
                observations.push(open(&matrix,blob,start));
                let raw: BTreeSet<_> = observations.iter().map(|o| o.column).collect();
                assert_eq!(raw.len(),64);
                verify_domain(&root,2,blob,observations)
            })
        });
        let predictions=panels.each_ref().map(predicted_two_loss_min);
        let mut measured=[128,128];
        for a in 0..4 {
            for b in a+1..4 {
                let combined=panels.each_ref().map(|p| surviving(p,a,b));
                let counts=combined.each_ref().map(BTreeMap::len);
                let mut recovered=[false;2];
                for blob in 0..2 {
                    measured[blob]=measured[blob].min(counts[blob]);
                    assert_eq!(combined[blob].len(),counts[blob]);
                    match decode(&combined[blob]) {
                        Some(words) => {
                            assert_eq!(words, original[blob]);
                            recovered[blob]=true;
                        }
                        None => {
                            assert!(compromised_fixture && blob==0 && (a,b)==(0,1));
                            assert_eq!(counts[blob],63);
                        }
                    }
                    assert_eq!(recovered[blob],counts[blob]>=REQUIRED);
                }
                if recovered==[true,true] {
                    let recombined: [Blob;2]=std::array::from_fn(|i| decode(&combined[i]).unwrap().try_into().unwrap());
                    assert_eq!(BlobMatrix::build(&recombined).unwrap().commitment(),root);
                }
                let intersection=combined[0].keys().filter(|i| combined[1].contains_key(i)).count();
                assert_eq!(intersection,0);
                println!("variant={} loss={a},{b} verified={counts:?} recovered={recovered:?} common={intersection}",
                         if compromised_fixture {"corrupt-last-cell"} else {"honest"});
            }
        }
        assert_eq!(predictions,measured);
        println!("predicted={predictions:?} observed={measured:?}");
    }
}
```
