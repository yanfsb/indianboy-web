---
title: "[Draft] Descriptor metadata"
description: "Solving the descriptor wallets stop-gap loading problems with an metadata approach"
publishedAt: "2026-10-22"
tags: ["bitcoin", "wallets", "encoding"]
author: "Yan Fernandes"
summary: "Solving the descriptor wallets stop-gap loading problems with an metadata approach"
---

## What is the problem?

Output script descriptors tell us how to derive a wallet's scriptPubKeys (SPKs). They're pretty good at that. What they don't tell us is how far the wallet has already progressed through its derivation paths, which addresses have been revealed, or which ones have received bitcoin.

That information belongs to the wallet's state, not to the descriptor itself.

When recovering a wallet from its descriptors alone, we need some way to rediscover the transaction activity associated with those derivation paths. A common approach is to derive SPKs sequentially and search for activity until a certain number of consecutive indexes have no transactions.

That's the _gap limit_.

It works reasonably well when wallet usage follows the assumptions behind it. But there's a catch: **transaction activity isn't necessarily a reliable record of which addresses have already been revealed.**

### The merchant example

Let's imagine a merchant using [BTCPay Server](https://btcpayserver.org/).

Every time a customer creates an invoice, BTCPay Server can generate a new Bitcoin address. But creating an invoice doesn't mean the customer will actually pay it.

Now imagine that merchant has generated thousands of invoices, many of them unpaid. They decide to recover their wallet in another application using the same descriptor.

If that application uses a gap limit of 20 and encounters 20 consecutive addresses without transaction activity, it may stop searching, even though higher indexes have received payments.

This isn't merely hypothetical. The [BTCPay Server documentation](https://docs.btcpayserver.org/FAQ/Wallet/) discusses this exact class of problem when accessing its wallet through external applications.

The bitcoin hasn't disappeared. The recovering wallet simply stopped looking before it got there.

### Why not just increase the gap limit?

Well, we could.

But how much? 100? 1,000? 100,000?

Increasing the gap limit means deriving and checking more scripts, and it still doesn't provide an unconditional guarantee that every relevant index will be reached.

There's another problem, too.

Scanning the blockchain can tell us whether an address has transaction activity. It can't tell us whether an address with no activity was previously shown to someone.

In the merchant example, an unpaid invoice may have an address associated with it. That address is part of the merchant's issuance history, even if it has never received a payment.

Without the previous derivation frontier, the restoring application cannot reconstruct that issuance history from blockchain activity alone. Whether this results in address reuse depends on its address-selection policy, but the missing information is real.

### Full scan vs sync

There's an important distinction here: a full scan and a regular wallet sync aren't the same Pokémon.

In BDK, a full scan provides SPKs to a blockchain data source so that it can discover activity along a derivation path. A regular sync works with a specified set of SPKs, such as those already revealed by a wallet.

In `bdk_chain 0.23.4`, a full scan that knows the wallet's `last_revealed` index covers that previously revealed range before applying the stop-gap to discover activity beyond it.

If that frontier isn't known, stop-gap discovery begins from index zero.

That's important: restoring the frontier can address the problem of terminating discovery too early within the known revealed range. But a full scan may still have to derive and query every script in that range.

Which brings us to the question behind this research:

**If the original wallet already knew its derivation state, why should a restored wallet have to reconstruct that knowledge from transaction activity?**

## What if we didn't have to rediscover it?

Instead of treating the descriptor as the only relevant backup information, what if we could preserve a small amount of metadata describing the wallet's previous derivation state?

I've been exploring three pieces of information for a generic descriptor metadata model:

```text
last_revealed
revealed_spk[]
used_spk[]
```

They represent different concepts:

- `last_revealed`: the highest derivation index logically revealed by the wallet.
- `revealed_spk[]`: the indexes known to have been revealed, if the wallet's issuance model requires representing them individually.
- `used_spk[]`: indexes whose SPKs have outputs in transactions historically observed by the wallet.

It's worth being precise about _used_.

An index remains historically used even when every output received at that index has already been spent. We're not describing the current UTXO set, and we're not describing a temporary address reservation such as BDK's `mark_used()`.

This metadata is a record of what the wallet knew at the time the snapshot was produced.

### A small example

Imagine a wallet with the following state:

```text
last_revealed = 999
revealed_spk  = [0, 1, 2, ..., 999]
used_spk      = [4, 39, 250, 900]
```

The wallet has logically revealed 1,000 indexes, but historical transaction activity is known at only four of them.

Now suppose we restore it using only its descriptor and a gap limit of 20.

The scan finds activity at index 4. It then checks indexes 5 through 24, finds nothing, and stops.

Apparently, the wallet decided history ended at index 24.

Unfortunately, there are still used indexes at 39, 250, and 900.

With the metadata available, we wouldn't need to discover those indexes through the gap-limit heuristic. We would already know the logical frontier and which indexes had historical activity when the snapshot was exported.

We could derive the corresponding SPKs directly and use them to retrieve the relevant historical outputs.

That doesn't mean the metadata contains the transactions themselves, or that it describes every transaction that might exist today.

Suppose index 500 was unused when the snapshot was created but received a payment afterward. That payment isn't represented by `used_spk[]`.

Discovering it requires additional reconciliation with blockchain data.

**Our current research is deliberately limited to restoring a supplied snapshot.** General recovery, including activity unknown at snapshot time, is a separate problem.

### Do we actually need revealed_spk[]?

For BDK, not necessarily.

BDK uses a contiguous logical revelation model. If `last_revealed = 999`, indexes `0..=999` are considered revealed. A separate list containing all those indexes would be redundant.

That's why our current BDK implementation only stores `last_revealed` and `used_indexes`, along with the keychain identifier.

The broader `revealed_spk[]` field is a candidate for a more general metadata model, where a wallet might track non-contiguous revealed indexes. We haven't established that such a field is required for interoperability.

For now, it's an open design question, not a feature demonstrated by our implementation.

## Encoding the metadata

There's another problem with storing derivation indexes: the metadata itself needs to be reasonably compact.

A wallet with thousands of historically used indexes could produce a fairly large list if we encoded every index directly as a 32-bit integer.

Fortunately, our indexes are sorted, unique, non-negative integers.

That's a useful property for compression.

One of the techniques I've been investigating is **Elias–Fano encoding**, which provides a compact representation of sorted integer sequences.

### How does Elias–Fano work?

Let's go back to our four used indexes:

```text
used_spk = [4, 39, 250, 900]
```

Elias–Fano separates each integer into a high part and a low part.

For this example, we can use 7 low bits per value:

```text
high = index / 128
low  = index % 128
```

That gives us:

```text
Index    High    Low
--------------------
4         0       4
39        0      39
250       1     122
900       7       4
```

We store the low values directly, using 7 bits each:

```text
low = [4, 39, 122, 4]
```

That's 28 bits.

The high values are encoded in a bitvector. For each value, we set a bit at position `high[i] + i`:

```text
high      = [0, 0, 1, 7]
positions = [0, 1, 3, 10]

bitvector = 11010000001
```

The high bitvector requires 11 bits.

So the core representation uses:

```text
Low bits:   28
High bits:  11
----------------
Total:      39 bits
```

Storing the same four indexes as four `u32` values would require 128 bits.

Not bad.

But don't rush to put _65% smaller backup!_ on a slide.

Those 39 bits represent only the core encoded sequence. A usable serialization format also needs enough information to decode it, as well as its surrounding metadata structure.

The actual encoded payload may have additional overhead, particularly for small sequences.

### Is Elias–Fano the best option?

We don't know yet.

Depending on the number and distribution of used indexes, other approaches might perform better:

- Raw integer encoding.
- Delta encoding with variable-length integers.
- Bitmaps.
- Elias–Fano encoding.

We could also investigate representing used indexes as positions within a separate revealed-index sequence, if a generic wallet model actually needs one.

These are questions about compression and representation. They're related to restoration, but they're not the same experiment.

Our BDK prototype includes Elias–Fano encoding and Base64/Bech32 transport functions, with round-trip tests.

The implementation serializes a payload containing `last_revealed` and an optional Elias–Fano representation of `used_indexes`, then encodes the resulting bytes.

However, the benchmarks later in this article operate on already constructed `SpkMetadata` values. They do not measure compression ratios, serialization time, encoding, decoding, or transport costs.

So the results shouldn't be interpreted as evidence that Elias–Fano is faster or smaller than the alternatives.

### What about BIP-393?

[BIP-393](https://bips.dev/393/) proposes descriptor annotations, which look interesting for carrying derivation metadata alongside output script descriptors.

There is a limitation, though: its annotation values are non-negative decimal integers, not arbitrary binary strings.

So we couldn't simply append our Base64 or Bech32 payload as an annotation value under the existing syntax.

We would need a suitable representation using the supported values, or a separately defined format or extension.

That remains future work. The experiment here is about the underlying restoration model, not a standardized descriptor metadata transport.

## Implementing it in BDK

It's one thing to propose descriptor metadata. It's another thing to make a wallet actually use it without doing all the work we're trying to avoid.

For the first implementation, I'm using [BDK](https://bitcoindevkit.org/) as the reference environment.

The public v1 research is based on these pinned releases:

| Component    | Upstream baseline | Research implementation                                                                                           |
| ------------ | ----------------- | ----------------------------------------------------------------------------------------------------------------- |
| `bdk_chain`  | `0.23.4`          | [Sparse restoration branch](https://github.com/yanfsb/bdk/tree/research/sparse-keychain-restoration-chain-0.23.4) |
| `bdk_wallet` | `3.2.1`           | [Metadata and benchmark branch](https://github.com/yanfsb/bdk_wallet/tree/research/spk-benchmark-v2-wallet-3.2.1) |

These are experimental changes in my forks, not features merged into upstream BDK.

### KeychainTxOutIndex

BDK's `KeychainTxOutIndex` associates descriptors with derivation state and uses an internal `SpkTxOutIndex` to track concrete scripts and recognize wallet transaction outputs.

One important detail is that it maintains a `last_revealed` index for each descriptor.

When using the conventional `reveal_to_target()` path, advancing to a high target involves materializing the intervening SPKs and maintaining the configured lookahead.

That behavior makes sense for ordinary address revelation and indexing. The indexer needs concrete scripts to recognize outputs belonging to the wallet.

But restoring an explicit snapshot gives us additional information.

Suppose we already know:

```text
last_revealed = 50_000
used_indexes  = [0, 50_000]
lookahead     = 25
```

Do we need to materialize all the intermediate scripts merely to establish that the logical frontier is 50,000?

For the snapshot-restoration operation we're investigating, we can separate the logical frontier from the set of SPKs currently materialized in the indexer.

### Sparse keychain restoration

The experimental indexer tracks sparse restoration state separately from its ordinary derivation frontier:

```rust
last_revealed: HashMap<DescriptorId, u32>,
sparse_restored: BTreeSet<DescriptorId>,
known_used: BTreeMap<DescriptorId, BTreeSet<u32>>,
```

We introduced `restore_keychain_state()` to apply an explicit snapshot after its descriptor has been registered.

For example:

```rust
index.restore_keychain_state(
    TestKeychain::External,
    Some(50_000),
    [0, 50_000],
)?;
```

With a lookahead of 25, the sparse path materializes indexes `0..24` and `50_000`.

That's **26 materialized SPKs**, while the logical frontier remains `50_000`.

The equivalent dense restoration path materializes the contiguous revealed range and its lookahead, producing **50,026 materialized SPKs** in this example.

```mermaid
flowchart TD
    A["Descriptor + metadata snapshot"] --> B["Restore last_revealed = 50,000"]
    B --> C{"Restoration strategy"}

    C --> D["Dense"]
    C --> E["Sparse"]

    D --> F["Materialize revealed range + lookahead"]
    E --> G["Materialize known-used SPKs + initial lookahead"]

    F --> H["50,026 SPKs"]
    G --> I["26 SPKs"]

    H --> J["Logical frontier = 50,000"]
    I --> J
```

Both approaches restore the same logical frontier. They deliberately differ in how much concrete script state is installed in the indexer.

This is the central implementation idea we're testing.

It doesn't mean the scripts between index 25 and 49,999 cease to exist or become impossible to derive. The descriptor still defines them.

It means they aren't all materialized merely because the wallet knows its highest revealed index.

Our [chain tests](https://github.com/yanfsb/bdk/blob/8ce24550f48f3818fa33cc73780c67e730b34f97/crates/chain/tests/test_keychain_txout_index.rs) validate the materialization counts, logical frontier, next derivation index, and known-used indexes.

### Bringing it to bdk_wallet

On the wallet side, the prototype represents the snapshot as:

```rust
pub struct SpkMetadata {
    keychain: KeychainKind,
    last_revealed: Option<u32>,
    used_indexes: Vec<u32>,
}
```

The wallet exposes two metadata application paths.

`apply_spk_metadata()` uses conventional address revelation to restore the provided frontier.

`apply_spk_metadata_sparse()` uses the sparse restoration API:

```rust
let changeset = self.tx_graph.index.restore_keychain_state(
    keychain,
    metadata.last_revealed(),
    metadata.used_indexes().iter().copied(),
)?;

self.stage.indexer.merge(changeset);
```

The resulting changeset becomes part of the wallet's staged state, allowing it to participate in BDK's persistence mechanism.

We also introduced `start_sync_with_spk_metadata_at()`, which constructs a request from the indexes already known to have historical activity in the snapshot.

This is different from requesting every script in the revealed range.

The distinction matters because deriving an SPK on demand isn't the same as inserting it into the internal indexer. For the known-used snapshot path, we materialize the scripts needed to recognize the corresponding outputs before applying them.

A separate discovery operation could encounter activity at an index that wasn't included in the snapshot. Supporting that case correctly requires additional design and testing.

That's outside the contract of this first experiment.

## How are we testing this?

At this point, we have an implementation that can restore a logical derivation frontier without eagerly materializing every intermediate SPK.

But fewer materialized SPKs don't necessarily mean a faster wallet recovery process.

And a faster process isn't necessarily a more complete one.

Benchmarks are surprisingly good at demonstrating whatever you forgot to control for.

So I separated the evaluation into two questions:

1. **Indexer restoration:** how does the cost of restoring the derivation state change with sparse versus dense materialization?
2. **Historical activity recovery:** how does using an explicit metadata snapshot compare with discovering the same synthetic activity through sequential stop-gap scanning?

Both experiments use [Criterion.rs](https://github.com/bheisler/criterion.rs) with deterministic fixtures and structural correctness checks.

### Experimental setup

The v1 benchmark run uses:

| Configuration      | Value             |
| ------------------ | ----------------- |
| `bdk_chain`        | `0.23.4`          |
| `bdk_wallet`       | `3.2.1`           |
| Criterion          | `0.5.1`           |
| Hardware           | Apple M4 Pro      |
| Platform           | macOS ARM64       |
| Rust / Cargo       | `1.96.0`          |
| Build profile      | Optimized `bench` |
| Warm-up            | 5 seconds         |
| Measurement target | 300 seconds       |
| Sample count       | 10                |

The run was executed with the chain research code at [`8ce24550`](https://github.com/yanfsb/bdk/commit/8ce24550f48f3818fa33cc73780c67e730b34f97) and the wallet research code at [`782ece5d`](https://github.com/yanfsb/bdk_wallet/commit/782ece5dbf1e0e314f3760bff5a458ed40d2bf14).

The [v1 benchmark report](https://github.com/yanfsb/bdk_wallet/blob/8d899bef2a3f9763844df0e60107b531c605993e/descriptor_research/BENCHMARK_REPORT.md) contains the invocation and environment details.

The benchmarks do not use a live Bitcoin node, Esplora, Electrum, or a network connection. Historical activity is represented by deterministic synthetic `TxOut`s stored in memory, with one output per used derivation index.

That means we can control exactly where activity exists, while avoiding unrelated variability from blockchain servers and network conditions.

It also means the experiment is limited to that synthetic workload.

### Experiment 1: restore/tail

The first benchmark focuses on `KeychainTxOutIndex`.

We vary the last revealed index while keeping the number of known-used indexes constant:

```text
LR = [100, 500, 1_000, 5_000, 10_000, 50_000]
L  = 20

used_indexes = [0, LR]
```

`LR` represents `last_revealed`, and `L` is the lookahead.

For each fixture:

- The sparse path calls `restore_keychain_state()`.
- The dense path calls `reveal_to_target()` and marks the specified used indexes.

The descriptor and initial indexer are prepared outside the timed operation.

The benchmark measures the restoration call itself. It doesn't measure constructing the indexer, starting a wallet, or querying transaction history.

The existing Criterion harness uses `BatchSize::SmallInput` for sparse restoration and `BatchSize::LargeInput` for dense restoration. These settings are part of the reported methodology, so the comparison should be understood as a measurement of those two concrete benchmark paths, not a perfectly isolated per-SPK derivation cost.

Before timing, structural assertions verify the restored frontier, used state, and number of materialized SPKs.

### Experiment 2: recovery/density

The second benchmark focuses on a different question.

What if the wallet already knows which indexes have historical activity? How much work can it avoid compared with sequential discovery?

We fix the derivation frontier and vary the density of historically used indexes:

```text
LR = 100_000
R  = 100_001
L  = 20
SG = 10

densities = [1%, 5%, 10%, 25%, 50%, 75%, 100%]
```

`R` is the number of logically revealed indexes, and `SG` is the stop-gap threshold.

The benchmark compares two paths.

**Metadata-assisted restoration** starts with a fresh wallet and the explicit snapshot. It restores the sparse state, queries the known-used SPKs against the synthetic history, and applies the matching outputs.

**Descriptor-only discovery** starts with a fresh wallet without a known frontier. It derives scripts sequentially, checks the same synthetic history, and stops after `SG` consecutive scripts without activity.

```mermaid
flowchart TD
    H[("Deterministic synthetic TxOut history")]

    subgraph M["Metadata-assisted path"]
        direction TB
        M1["Fresh wallet + known snapshot"]
        M2["Restore sparse state"]
        M3["Query known-used SPKs"]
        M4["Apply matching TxOuts"]
        M1 --> M2 --> M3 --> M4
    end

    subgraph S["Descriptor-only discovery"]
        direction TB
        S1["Fresh wallet, no known frontier"]
        S2["Derive and query SPKs sequentially"]
        S3["Stop after SG consecutive empty indexes"]
        S4["Apply discovered TxOuts"]
        S1 --> S2 --> S3 --> S4
    end

    H -.-> M3
    H -.-> S2

    M4 --> R["Compare examined SPKs, recovered outputs, and elapsed time"]
    S4 --> R
```

Both paths operate against the same historical fixture.

But their initial knowledge is different: the metadata path knows which indexes had historical activity, while descriptor-only discovery must find them.

This is intentional. We're measuring the operational benefit of having preserved that information.

The benchmark timer includes fresh wallet construction, the respective restoration or discovery path, history lookups, and application of the synthetic outputs.

It excludes preparing the synthetic history.

Importantly, the stop-gap loop is implemented by the benchmark itself. It doesn't exercise the complete network full-scan implementation of `bdk_esplora` or `bdk_electrum`.

### Why distribution matters

A wallet with 10% used indexes doesn't tell us much about how those indexes are distributed.

They could be evenly spread across the derivation range, or concentrated near the beginning with a single payment far away.

Those scenarios can behave very differently under a gap limit.

We therefore use two fixture profiles.

**`gap_bounded`** distributes used indexes approximately evenly so that the configured stop-gap can reach the final used index. This lets us compare strategies that recover the same complete set of synthetic outputs.

With `LR = 100,000` and `SG = 10`, the bounded profile is feasible at densities of 10%, 25%, 50%, 75%, and 100%. The 1% and 5% cases are not applicable under the fixture's constraints.

**`gap_unconstrained`** concentrates used indexes near the beginning and places another at the frontier, creating a potentially large empty gap.

For example:

```text
LR = 30
SG = 10
U  = 4

gap_bounded       = [0, 10, 20, 30]
gap_unconstrained = [0, 1, 2, 30]
```

In the unconstrained case, descriptor-only stop-gap discovery terminates before reaching index 30.

That gives us a useful control: **a faster scan that misses outputs is not a faster way of recovering the same outputs.**

## Results

The v1 Criterion evaluation produced estimates for all 36 benchmark cases.

The figures below are mean point estimates from the pinned-release run. They describe the measured workloads rather than projected performance on real blockchain backends.

### Sparse vs dense indexer restoration

First, let's look at the isolated indexer restoration cost.

| Last revealed |  Sparse |     Dense |
| ------------: | ------: | --------: |
|           100 | 87.9 µs |   8.65 ms |
|           500 | 87.0 µs |  42.94 ms |
|         1,000 | 86.2 µs |  87.44 ms |
|         5,000 | 87.7 µs | 436.03 ms |
|        10,000 | 87.6 µs | 877.46 ms |
|        50,000 | 87.3 µs |   4.443 s |

The behavior is quite clear.

With two known-used indexes and a fixed lookahead, sparse restoration stays around 86–88 microseconds across the tested frontiers, while dense restoration becomes progressively more expensive.

At `LR = 50,000`, the sparse path takes approximately 87 microseconds and the dense path takes about 4.4 seconds.

The structural assertions help explain this difference: the dense path materializes a growing contiguous range, while sparse restoration materializes only the initial lookahead and the explicitly known-used scripts.

This supports our hypothesis about reducing local materialization work.

It doesn't establish how much memory an entire wallet would consume, how much time network synchronization would require, or whether another workload would benefit by the same factor.

### Metadata-assisted recovery vs stop-gap discovery

Now let's look at the second question.

For `gap_bounded`, both strategies recovered the complete synthetic output set.

| Used density | Metadata | Stop-gap | Stop-gap / metadata |
| -----------: | -------: | -------: | ------------------: |
|          10% |  0.894 s | 15.643 s |          **17.50×** |
|          25% |  2.254 s | 16.119 s |           **7.15×** |
|          50% |  4.480 s | 15.674 s |           **3.50×** |
|          75% |  6.647 s | 15.757 s |           **2.37×** |
|         100% |  8.882 s | 16.091 s |           **1.81×** |

The advantage is greatest when used indexes are relatively sparse.

At 10% density, the metadata path examines 10,001 scripts, while the stop-gap path examines 100,011.

At 100% density, the metadata path examines 100,001 scripts, compared with 100,011 for stop-gap.

As the known-used set approaches the full revealed range, the advantage of selectively querying scripts becomes smaller.

Even at 100%, the measured times remain different because these are distinct wallet workflows with different indexer operations, not identical loops whose only difference is the number of history lookups.

So we shouldn't attribute the entire timing difference to one specific function.

In the `gap_unconstrained` profile, descriptor-only discovery terminates before the final historically used index at densities from 1% through 75%.

Those results demonstrate incomplete discovery under the chosen stop-gap, but they are **not valid equivalent-recovery speedup comparisons**.

At 100%, both profiles have the same fixture, so we treat them as the same scenario rather than independent evidence.

The complete estimates and confidence intervals are available in the [v1 benchmark CSV](https://github.com/yanfsb/bdk_wallet/blob/8d899bef2a3f9763844df0e60107b531c605993e/descriptor_research/results/20261126T011956Z/comparison.csv). The CSV also contains additional research-internal comparison columns; the results reported in this article use the pinned-release estimates only.

## What have we learned?

I think the interesting result here isn't simply that one benchmark is faster than another.

It's _why_ the work can be reduced.

A descriptor gives us a way to derive potentially many scripts. It doesn't necessarily preserve the wallet's prior derivation history.

When we restore a wallet without that history, we may need to rediscover relevant indexes through transaction activity.

But if that information has already been preserved in metadata, we can avoid parts of the rediscovery process.

Our implementation demonstrates two things.

First, BDK's logical derivation frontier can be restored from an explicit snapshot without eagerly materializing every intermediate SPK.

Second, if the snapshot includes the historically used indexes, the corresponding synthetic activity can be recovered by checking those scripts directly rather than discovering their indexes sequentially.

In the controlled bounded fixtures, that produces a substantial timing advantage, particularly when historical activity is sparse.

However, those benefits depend on having a suitable metadata snapshot in the first place.

We haven't measured the cost of producing that metadata, and we aren't claiming that a wallet can recover information that was never included in it.

### Limitations

The experiments use a single ranged descriptor and deterministic synthetic `TxOut` history.

They do not measure live Esplora or Electrum synchronization, network latency, full transactions, block confirmation, reorganization behavior, or real-world wallet balances.

They also don't measure metadata serialization, compression, transport, or persistence latency. Persistence has separate implementation tests, but isn't part of the timed recovery workload.

The snapshot contains derivation metadata, not a complete transaction history.

And, crucially, restoring the known-used set doesn't discover payments that arrived at previously unused indexes after the metadata was exported.

That problem is deferred to future work on reconciliation between restored metadata and current blockchain activity.

There's also an open interoperability question: BDK's contiguous revealed-index model allows us to represent its frontier compactly, but we haven't demonstrated that the same metadata representation covers every wallet implementation.

The compression and transport format remain separate research questions as well.

## Conclusion

Can descriptor metadata reduce the work required to restore previously known wallet state?

In the experiment we've built, **yes**.

By preserving the derivation frontier and indexes with historical activity, we can restore BDK's known derivation state without materializing every intermediate SPK.

And, when those indexes are already available, our synthetic recovery workload can avoid substantial sequential discovery work compared with a descriptor-only stop-gap approach.

That's not the same as solving general wallet recovery, nor does it mean that encoding metadata with Elias–Fano automatically makes wallets faster.

What we've established is a more specific result: **preserving previously known derivation information can reduce the work required to reconstruct that information later.**

There are still questions about metadata portability, encoding efficiency, descriptor binding, stale snapshots, and how this information should interact with regular wallet synchronization.

Those are worth investigating. But they don't change the basic observation that motivated this work.

Descriptors tell us how to derive addresses. They don't necessarily tell us where the wallet left off.

And maybe we shouldn't have to rediscover something the wallet already knew.

## Acknowledgements

The original idea behind this research came from [Leonardo Lima](https://github.com/oleonardolima) and [Edil Medeiros](https://github.com/edilmedeiros). I want to thank both of them for bringing up the idea and for the discussions that led me to explore it further.

I also want to thank [Vinteum](https://vinteum.org/) for supporting my work on Bitcoin open source and giving me the opportunity to dedicate time to this research.
