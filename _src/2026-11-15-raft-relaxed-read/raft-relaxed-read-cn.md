---
title: "OpenRaft Relaxed Linearizable Read"
date: 2026-11-15
url: /distributed/raft-relaxed-read-cn/
draft: true
authors:
    - xp
categories:
    - distributed
tags:
    - raft
    - consensus
    - linearizable
mathjax: false
toc: true
toc_label: 本文目录
description: "OpenRaft 0.10.1 将加入 relaxed read：leader 上的 linearizable read 只等当前 leader 的 noop 被 apply，不再等 apply 追上 commit。benchmark 中每批 apply 多花 500 µs 时，读请求的 p50 延迟从 1.2–2.0 ms 降到 0.92–0.96 ms；apply 跟不上 commit 时，从 2.3 s 降到 1.2 ms。"
---

![OpenRaft relaxed read](raft-relaxed-read-banner.png)

[OpenRaft][repo-openraft] 0.10.1 将加入 [relaxed read][docs-openraft-relaxed-read]。relaxed read 让 leader 上的 linearizable read 只等当前 leader 的 [noop log entry][raft-noop] 被 apply，而不再等状态机 apply 到 CommitIndex。因为 noop 是 leader 当选后写入的第一条 log entry，leader 运行一段时间之后，noop 早已 apply，所以 relaxed read 几乎不需要等待 apply，并且读到的结果仍然满足 linearizable。

状态机的 apply 有延迟时，relaxed read 能明显降低读请求的延迟。在 OpenRaft 的 benchmark 中，如果每批 apply 多花 500 µs，那么 leader 上读请求的 p50 延迟从 1.2–2.0 ms 降到 0.92–0.96 ms；如果每批 apply 多花 2 ms，那么 apply 会跟不上 commit，标准读请求的 p50 延迟达到 2.3 s，而 relaxed read 的 p50 延迟仍然只有 1.2 ms。

本文分 3 步推导 relaxed read。第一步只在 leader 上读，并且只等 noop：在 leader 不变时，这样的读满足 linearizable。第二步分析 leader 在读请求中途 step down 的情况：只等 noop 的读会读到回退的值。第三步从第二步的反例推出修复：follower 只 apply leader 已经 apply 的 log entry。最后介绍 [TLA+][tla-plus] 检查，以及 OpenRaft 中的用法、性能和代价。

![The relaxed ReadIndex points at NoopIndex, the standard ReadIndex at CommitIndex, past AppliedIndex](relaxed-read-diagram.png)

## 第一步：只在 leader 上读，等 noop 就够了

如果读请求只在 leader 上执行，并且 leader 在读请求执行期间没有变化，那么读请求只需要等状态机 apply 到当前 leader 的 noop，而不需要等到 CommitIndex。

标准的 [ReadIndex][raft-read-index] 要等到 CommitIndex。leader 收到读请求时，先记下当前的 CommitIndex 作为 ReadIndex，再通过 heartbeat 或 lease 确认自己仍然是 leader，最后等状态机 apply 到 ReadIndex 之后才读取状态机。OpenRaft 取的 ReadIndex 是 `max(noop, CommitIndex)`，原因见 [Openraft 对 ReadIndex 的优化][post-openraft-read]。如果状态机的 apply 有延迟，那么 apply 会落后于 commit，每个读请求都要等 apply 追上 CommitIndex。

但是 linearizable 并不要求读请求等到 CommitIndex。linearizable 要求读请求读到在它发起之前已经应答的 client write，但是并不要求读到还没有应答的 client write，见 [分布式系统中的 Linearizable 事务][post-linearizable]。CommitIndex 之前可能有已经 commit、但是还没有应答的 client write。这些 client write 与读请求在时间上重叠，所以读请求无论是否读到这些 client write，都满足 linearizable。

因此，relaxed read 在 leader 上执行，并且 ReadIndex 取当前 leader 的 noop，而不是 CommitIndex。leader 仍然通过 heartbeat 或 lease 确认自己是 leader；状态机 apply 到 noop 之后，读请求就立即读取状态机。

在 leader 不变时，只等 noop 的读请求满足 linearizable：

1. 之前的 leader commit 的 log entry，都排在当前 leader 的 noop 之前。所以状态机 apply 到 noop 时，这些 log entry 都已经 apply，读请求一定能读到。
2. 当前 leader 已经应答的 client write，在应答之前就已经能从 leader 的状态机读到，所以读请求也一定能读到。
3. 之前的读请求读取的也是同一个 leader 的状态机，而状态机只会向前 apply，所以后发起的读请求不会读到更旧的状态。

上面第 2 点依赖一个前提：client write 在应答之前，结果必须已经能从 leader 的状态机读到。这个前提由应用的状态机保证。例如，如果状态机在 apply 一批 log entry 之后才统一提交事务，那么状态机要等事务提交之后，再应答这批 log entry 对应的 client write。

但是上面的论证假设 leader 不变。读请求在确认 leadership 之后、读取状态机之前，leader 可能已经 step down。

## 第二步：leader 在读请求中途 step down，读到的值回退

只等 noop 还不够。如果 leader 在读请求确认 leadership 之后 step down，那么 leader 切换之后发起的读请求，可能读到比之前的读请求更旧的值。

下面的反例中，`x` 的初始值是 0。node A 是 term `T` 的 leader，A 的 noop 位于 log index 10。图中时间从上往下走，10、21、22 都是 log index：

![Timeline: node A steps down while R_A is paused; R_A reads x = 1 on A, then R_B reads x = 0 on B](images/01-step-down-counterexample.png)

- t1：A 为读请求 `R_A` 确认了 leadership。`R_A` 的 ReadIndex 是 noop 10，noop 10 已经 apply；但是 `R_A` 在读取状态机之前暂停了。
- t2：A step down，B 成为 term `T+1` 的 leader。B commit 并 apply 了自己的 noop 21。
- t3：B commit 了 log entry 22，log entry 22 把 `x` 设为 1。但是 B 的 apply 停在 21，所以 B 的状态机中 `x` 仍然是 0，log entry 22 对应的 client write 也还没有应答。
- t4：B 把 log entry 22 和 CommitIndex 22 发给 A。标准 Raft 并不要求 follower 等 leader 先 apply，所以 A 作为 follower apply 了 log entry 22，A 的状态机中 `x` 变成 1。
- t5：`R_A` 在 A 上恢复执行，读到 `x = 1`，并把 1 返回给客户端。
- t6：客户端收到 `R_A` 的结果之后，才向 B 发起读请求 `R_B`。B 确认了 leadership，`R_B` 的 ReadIndex 是 noop 21，noop 21 已经 apply。
- t7：B 还没有 apply log entry 22，所以 `R_B` 读到 `x = 0`。

`R_A` 的结果在 `R_B` 发起之前就已经返回，所以 linearizable 要求 `R_B` 排在 `R_A` 之后，`R_B` 至少要读到 `R_A` 读到的状态。`R_A` 读到了 `x = 1`，所以 `R_B` 不能返回 0。但是 `R_B` 返回了 0，后发起的读请求读到了更旧的值。

问题的根源是：A 在 step down 之后作为 follower，先于当前 leader B apply 了 log entry 22，而 `R_A` 恰好用 A 的状态机回答了读请求。`R_A` 和 `R_B` 都发给了当时的 leader，所以只在 leader 上读，并不能避免读到的值回退。

标准的 ReadIndex 不会读到回退的值。在标准的 ReadIndex 中，`R_B` 的 ReadIndex 是 CommitIndex 22，`R_B` 要等 B apply 了 log entry 22 之后才读取状态机，所以 `R_B` 会读到 `x = 1`。

## 第三步：follower 只 apply leader 已经 apply 的 log entry

第二步的反例来自 follower 先于当前 leader apply log entry。所以修复的方法是：follower 只 apply leader 已经 apply 的 log entry。

具体的做法是修改 leader 发给 follower 的 apply 上限。标准 Raft 中，leader 在 append entries 和 heartbeat 中把 CommitIndex 发给 follower，follower 可以 apply 到 CommitIndex。修复之后，leader 发给 follower 的是 `min(CommitIndex, leader 的 AppliedIndex)`；并且 leader 每次 apply 新的 log entry 之后，都会立即再发送一次，所以 follower 不需要等下一次 heartbeat。每个 node 在当 leader 时都要这样做。

回到第二步的反例：在 t4，B 只允许 A apply 到 B 已经 apply 的 21，所以 A 不能先于 B apply log entry 22，`R_A` 只能读到 `x = 0`。只有在 B apply 了 log entry 22 之后，B 才会允许 A apply log entry 22。所以如果 A 上的读请求读到了 `x = 1`，那么 B 一定已经 apply 了 log entry 22，之后 B 上的 `R_B` 也一定会读到 `x = 1`。

修复对任意的 leader 切换都有效。修复之后，任何 node apply 的 log entry，都已经被当时的 leader apply 过。因此，之前的读请求无论在哪个 node 上执行，读到的 log entry 要么已经被当前 leader apply，要么属于更早的 term，排在当前 leader 的 noop 之前。所以当前 leader 上只等 noop 的读请求，一定能读到之前的读请求读到的状态，第一步的结论在 leader 切换之后仍然成立。

修复并不影响 Raft 的安全性：commit 仍然按 quorum 判断，follower 只是晚一些 apply。

[consensus-essence 中的原文][ce-relaxed-read]还给出了另一种修复：只由 leader 处理读请求，并且如果读到的最后一条 log entry 的 term 比确认 leadership 时的 term 新，就丢弃结果并重新读取。

## Relaxed read 在发起读请求的 leader 上生效

relaxed read 在发起读请求的 leader 上生效。如果应用让 leader 确认 leadership、再把读请求交给 follower 执行，那么即使应用请求了 relaxed read，follower 也使用标准的 ReadIndex，等自己的状态机 apply 到 `max(noop, CommitIndex)`。原因是 follower 的 apply 落后于 leader：leader 已经应答的 client write，follower 可能还没有 apply。如果 follower 只等 noop，那么 follower 上的读请求可能读不到已经应答的 client write。follower 上读请求的接口见 [OpenRaft 文档][docs-openraft-relaxed-read]。

## 用 TLA+ 检查：3 步的结论在有界范围内都成立

上面 3 步的结论都用 TLA+ 模型 [RelaxedReadApplied.tla][ce-tla] 检查过。检查范围是 3 个 node、最多 3 个 term、最多 4 条 log entry 和 2 个读请求。在这个范围内，TLC 穷举了所有状态，没有找到违反 linearizable 的执行。

对照实验说明下面的每条规则都是必要的：去掉其中任意一条，TLC 都会找到违反 linearizable 的执行。

- 第三步的修复：如果 leader 把 CommitIndex 发给 follower，TLC 找到的正是第二步的反例。
- 所有 node 都做第三步的修复：如果只有部分 node 在当 leader 时做修复，TLC 也找到了违反。
- 第一步的前提：如果 client write 在 commit 之后、状态机能读到结果之前就应答，TLC 也找到了违反。

TLC 的结论覆盖上面的检查范围：这是有界的模型检查，而不是对任意规模集群的证明。全部用例和检查范围见 [TLA+ 验证报告][ce-tla-report]。

## 在 OpenRaft 中使用 relaxed read

启用 relaxed read 时，要先修改所有 node 的配置，再修改应用的读请求。

首先，所有 node 都要把 [`Config::enable_relaxed_read`][code-enable-relaxed-read] 设为 `Some(true)` 并重启。因为第三步的修复要求每个 node 在当 leader 时都限制 follower 的 apply，所以等所有 node 都启用这个配置之后，应用再请求 relaxed read。

然后，应用在读请求中用 [`LinearizerOption::with_relaxed(true)`][code-with-relaxed] 请求 relaxed read：

```rust
// 用 lease 确认 leadership，并请求 relaxed read
let option = LinearizerOption::from(ReadPolicy::LeaseRead).with_relaxed(true);

// 返回之后，本地状态机至少已经 apply 到当前 leader 的 noop
raft.ensure_linearizable(option).await?;

// state_machine 是应用自己的状态机
let value = state_machine.read().await.get("key").cloned();
```

如果 node 没有启用 `enable_relaxed_read`，那么 relaxed read 的请求会自动使用标准的 ReadIndex `max(noop, CommitIndex)`，读请求仍然满足 linearizable。另外，应用的状态机必须满足第一步的前提：client write 在应答之前，结果已经能从状态机读到。

## 性能：apply 有延迟时，收益明显

relaxed read 省掉了等待 apply 追上 CommitIndex 的时间，所以在 apply 有延迟时，relaxed read 能明显降低读请求的延迟。

OpenRaft 的 benchmark 在 1 个进程中运行 3 个 voter，log 和状态机都在内存中。64 个读客户端每秒共发起 90,000 次读请求，32 个写客户端每秒共发起 10,000 次 client write；读请求都在 leader 上执行，并且都用 lease 确认 leadership。为了模拟 apply 的延迟，benchmark 让每批 apply 在读取 log entry 之前多花一段时间，下文称为 apply 延迟。下表中的每个数字都是 3 次运行的中位数：

| apply 延迟 | 标准读 p50 / p99 | relaxed read p50 / p99 |
| --- | ---: | ---: |
| 0 | 1.25 ms / 2.51 ms | 1.25 ms / 2.44 ms |
| 500 µs | 2.01 ms / 6.04 ms | 0.92 ms / 2.06 ms |
| 2 ms | 2.32 s / 3.16 s | 1.21 ms / 3.32 ms |

- apply 延迟 500 µs 时，relaxed read 的 p50 降到标准读的一半以下。relaxed read 的延迟也更稳定：另外 2 组测试中，标准读的 p50 是 1.21 ms 和 1.24 ms，而 relaxed read 的 p50 在 3 组测试中都保持在 0.92–0.96 ms。
- apply 延迟 2 ms 时，apply 跟不上 commit，没有 apply 的 log entry 在整个运行期间不断增加。标准读要等这些 log entry 都 apply，所以 p50 达到 2.32 s；relaxed read 只等 noop，所以 p50 仍然是 1.21 ms。
- apply 延迟也可能发生在状态机持有写锁期间，这时读请求还要等写锁。在这种情况下，relaxed read 同样降低了 p50：apply 延迟 500 µs 时，p50 从 2.11 ms 降到 1.39 ms；apply 延迟 2 ms 时，从 2.55 s 降到 2.08 s。
- apply 延迟为 0 时，两种读请求的延迟相同。读请求的延迟从计划发出的时刻开始计算，包括读请求在客户端排队的时间，所以即使 apply 延迟为 0，p50 也有约 1.2 ms。

全部数据和测试方法见 [relaxed-reads-results.md][bench-results]。

## 代价和限制

relaxed read 的主要代价来自第三步的修复：follower 要等 leader 先 apply，所以 follower 会晚一些 apply。

- follower 上的读请求会变慢。follower 大约比 leader 晚一次 apply 加一次消息传递，所以 follower 上的标准读也要多等这么久。但是 benchmark 中的变慢远远超过一次 apply 加一次消息传递的时间：apply 延迟 500 µs 时，follower 上标准读的 p50 从 1.8 ms 升到 95 ms；如果 apply 延迟发生在状态机持有写锁期间，p50 从 2.0 ms 升到 336 ms。变慢的原因还在调查。在原因查明之前，建议需要在 follower 上读的应用暂不启用 `enable_relaxed_read`。
- leader 上的标准读也会稍慢。启用 `enable_relaxed_read` 之后，即使读请求没有请求 relaxed read，在 apply 延迟 500 µs、并且发生在状态机持有写锁期间的测试中，leader 上标准读的 p50 也最多高 15%。client write 没有可测的额外开销。

## 总结

relaxed read 去掉了 linearizable 并不需要的等待：leader 上的读请求只等当前 leader 的 noop，而不等 apply 追上 CommitIndex。在 leader 不变时，只等 noop 的读请求满足 linearizable。leader 在读请求中途 step down 时，只等 noop 的读请求会读到回退的值；但是只要 follower 只 apply leader 已经 apply 的 log entry，读到的值就不会回退。apply 有延迟时，relaxed read 能明显降低 leader 上读请求的延迟；修复的代价是 follower 晚一些 apply。所以 relaxed read 特别适合 apply 有延迟、并且读请求集中在 leader 上的应用。

## 致谢和参考

relaxed read 的方案由 [neog24][github-neog24] 提出。

- [OpenRaft issue #1267][issue-1267]：方案的提出和讨论。
- [OpenRaft PR #2317][pr-2317]：relaxed read 的实现。
- [ReadIndex: Less Latency through Relaxed Ordering][ce-relaxed-read]：方案的描述和证明。
- [RelaxedReadApplied.tla][ce-tla]、[TLA+ 验证报告][ce-tla-report]：TLA+ 模型和检查结果。
- [Opt-in relaxed leader reads][docs-openraft-relaxed-read]：OpenRaft 文档中 relaxed read 的说明。
- [relaxed-reads-results.md][bench-results]：benchmark 的全部结果。

[github-neog24]: https://github.com/neog24
[pr-2317]: https://github.com/databendlabs/openraft/pull/2317
[issue-1267]: https://github.com/databendlabs/openraft/issues/1267
[raft-noop]: https://raft.github.io/raft.pdf#page=13
[raft-read-index]: https://web.stanford.edu/~ouster/cgi-bin/papers/OngaroPhD.pdf#page=90
[tla-plus]: https://lamport.azurewebsites.net/tla/tla.html
[code-enable-relaxed-read]: https://github.com/databendlabs/openraft/blob/a728203cdc6dd15da28a053e5ae72a5d444bc8d1/openraft/src/config/config.rs#L476-L531
[code-with-relaxed]: https://github.com/databendlabs/openraft/blob/a728203cdc6dd15da28a053e5ae72a5d444bc8d1/openraft/src/raft/linearizable_read/linearizer_option.rs#L120-L135
[ce-relaxed-read]: https://github.com/drmingdrmer/consensus-essence/blob/main/src/list/raft-read-index-relaxed-order/raft-read-index-relaxed-order-cn.md
[ce-tla]: https://github.com/drmingdrmer/consensus-essence/blob/main/src/list/raft-read-index-relaxed-order/tla/RelaxedReadApplied.tla
[ce-tla-report]: https://github.com/drmingdrmer/consensus-essence/blob/main/src/list/raft-read-index-relaxed-order/tla/report.md
[docs-openraft-relaxed-read]: https://github.com/databendlabs/openraft/blob/a728203cdc6dd15da28a053e5ae72a5d444bc8d1/openraft/src/docs/protocol/read.md#opt-in-relaxed-leader-reads
[bench-results]: https://github.com/databendlabs/openraft/blob/a728203cdc6dd15da28a053e5ae72a5d444bc8d1/benchmarks/minimal/relaxed-reads-results.md
