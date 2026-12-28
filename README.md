# moon-sketch

[![CI](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml/badge.svg)](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml)

**纯 MoonBit 概率数据结构与流式统计算法库**  
*Pure MoonBit Probabilistic Data Structures & Streaming Analytics Library*

`moon-sketch` 是一个零外部依赖、全后端（Native / Wasm / JS）通用的纯 MoonBit 概率数据结构库，旨在补齐 MoonBit 生态在大规模数据去重、频次统计、成员判定与尾部延迟分位数估算领域的空白。

---

## 设计目标与生态价值

在日志分析、实时监控、数据库查询优化、网络流量统计以及 AI 推理延迟监控（如 P95 / P99）等场景中，精确统计往往需要线性增长的内存开销。这些结构用位图、计数器、寄存器或压缩后的质心代替原始数据，空间开销取决于参数和数据分布。

- **零外部依赖**：纯 MoonBit 实现，不绑定特定平台或运行时，支持 Native / Wasm / JS 多后端。
- **确定性哈希基础设施**：内置 `fnv1a64`、`splitmix64`、`hash_bytes` / `hash_string` / `hash_u64` 与 Kirsch-Mitzenmacher 双哈希（`hash_pair`），保证跨平台行为一致。
- **统一分布式合并与序列化**：Bloom、HLL、CMS 和 t-digest 支持 `merge`。五种结构均支持带魔数与版本校验的紧凑小端二进制快照（`to_bytes` / `from_bytes`）。
- **严谨的工程验证**：所有代码通过 `moon check --deny-warn`（0 警告），并配套数学不变量、误差界、分布式合并等价性与序列化往返测试。

---

## 模块状态

| 包 | 数据结构 | 核心特性 | 状态 |
| :--- | :--- | :--- | :--- |
| `hash` | 哈希与编解码 | `fnv1a64`、`splitmix64`、seeded hash、`hash_pair`、小端 `u32`/`u64`/`f64` 与魔数头校验 | **已完成** |
| `bloom` | `BloomFilter` | 按 `(n, p)` 自动计算最优 `m`/`k`、零漏报、`merge`、二进制序列化与误差界估算 | **已完成** |
| `cuckoo` | `CuckooFilter` | 4-slot 桶、非零 16-bit 指纹、kick-out 重定位（满表回滚不丢数据）、`delete`、二进制序列化 | **已完成** |
| `hll` | `HyperLogLog` | `p ∈ [4, 16]`、小基数 Linear Counting 修正、多节点 `merge`、二进制序列化 | **已完成** |
| `cms` | `CountMinSketch` / `HeavyHitter` | `(ε, δ)` 参数化、标准更新与保守更新（Conservative Update）、`merge`、序列化与 Top-K 热点追踪 | **已完成** |
| `tdigest` | `TDigest` | 面向延迟监控长尾分布的高精度流式分位数估算（P50 / P90 / P99 / P99.9） | **已完成** |

---

## 快速开始

确保已安装 MoonBit 工具链（测试环境：`moon 0.1.20261218`）：

```bash
# 静态检查（零警告）
moon check --deny-warn

# 运行全部单元测试（74 passed, 0 failed）
moon test

# 运行端到端流式分析 Demo
moon run cmd/demo

# 生成可复现的精度与存储对比表（CSV）
moon run cmd/bench --target wasm --release
```

---

## 使用示例

```moonbit
// BloomFilter：按预期元素数与目标误判率初始化
let bf = @bloom.BloomFilter::new(10000, 0.01)
bf.add_string("user:42")
assert_true(bf.contains_string("user:42"))

// CuckooFilter：支持删除的成员过滤器
let cf = @cuckoo.CuckooFilter::new(1024)
ignore(cf.insert_string("sess:abc"))
ignore(cf.delete_string("sess:abc"))

// HyperLogLog：固定 4 KB (p=12) 基数估计与分布式合并
let a = @hll.HyperLogLog::new(12)
let b = @hll.HyperLogLog::new(12)
a.add_string("user:1")
b.add_string("user:2")
a.merge(b)
let est_uv = a.count()

// CountMinSketch + HeavyHitter：保守更新频次统计与 Top-K 热点追踪
let hh = @cms.HeavyHitter::new(5, 256, 4)
hh.observe("/api/v1/chat")
let top5 = hh.top_k()

// TDigest 以请求延迟为输入，查询分位点时自动压缩
let latency = @tdigest.TDigest::new(compression=100.0)
for ms in [12.0, 16.0, 35.0, 120.0] { latency.add(ms) }
let p99 = latency.quantile(0.99)
```

---

## 实测 Demo 输出（20,000 事件 / 2 分片）

以下为 `moon run cmd/demo` 的实际输出：

```text
=== moon-sketch Streaming Analytics Demo ===
Events processed: 20000 (2 shards)

[1] HyperLogLog (p=12, 2-shard merge)
  Exact unique users : 4500
  HLL estimate       : 4379.7
  Relative error     : 2.67%
  Register memory    : 4096 bytes

[2] CountMinSketch + HeavyHitter (Top-5 endpoints, 256x4)
  #1 /api/v1/chat => exact=4600, est=4600
  #2 /api/v1/completions => exact=3200, est=3200
  #3 /api/v1/embeddings => exact=2100, est=2100
  #4 /api/v1/models => exact=1500, est=1500
  #5 /api/v1/health => exact=1100, est=1100
  Table memory       : 8192 bytes

[3] BloomFilter (n=5000, target FPR=1.0%)
  False positives    : 23/5000
  Empirical FPR      : 0.46%
  Bitset memory      : 5992 bytes

[4] CuckooFilter (active sessions + revocation)
  Before revoke      : 1000 (load=36.62% after revoke)
  Revoked            : 250 -> remaining=750
  Bucket memory      : 4096 bytes

[5] TDigest latency (ms, 2-shard merge)
  P50 exact=14.14, est=14.16
  P90 exact=31.62, est=31.76
  P95 exact=44.71, est=44.8
  P99 exact=99.88, est=99.99
  P99.9 exact=312.36, est=317.34
  Centroids: 106, payload: 1696 bytes

[6] Binary snapshot sizes (to_bytes)
  HLL snapshot       : 4102 B
  CMS snapshot       : 8213 B
  Bloom snapshot     : 6009 B
  Cuckoo snapshot    : 4109 B
  TDigest snapshot   : 1737 B
```

---

## 精度与存储基准

使用 MoonBit 0.1.20261218 在 Wasm 上运行 [cmd/bench](./cmd/bench/main.mbt)，下表保留最多四位小数。输入由整数序列生成，无需下载数据。将命令中的 `wasm` 换成 `wasm-gc`、`js` 或 `native` 可在其他后端复现。

| 结构 | 指标 | 精确值 | 估计值 | 误差或误判率 | 精确载荷 B | Sketch 载荷 B | 快照 B |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bloom | false_positives | 0 | 1015 | 1.015% | 80000 | 11984 | 12001 |
| Cuckoo | false_positives | 0 | 11 | 0.011% | 80000 | 32768 | 32781 |
| HLL | distinct | 10000 | 10005.8539 | 0.0585% | 80000 | 4096 | 4102 |
| CMS-1024x4 | hottest_key | 10000 | 10000 | 0% | 80000 | 32768 | 32789 |
| CMS-1024x4 | sum_estimates | 93668 | 201672 | 115.3051% | 80000 | 32768 | 32789 |
| CMS-4096x4 | hottest_key | 10000 | 10000 | 0% | 80000 | 131072 | 131093 |
| CMS-4096x4 | sum_estimates | 93668 | 101558 | 8.4234% | 80000 | 131072 | 131093 |
| TDigest | P50 | 14.1421 | 14.1559 | 0.097% | 800000 | 1776 | 1817 |
| TDigest | P90 | 31.6221 | 31.7172 | 0.3005% | 800000 | 1776 | 1817 |
| TDigest | P95 | 44.7193 | 44.8665 | 0.3291% | 800000 | 1776 | 1817 |
| TDigest | P99 | 99.9755 | 100.0601 | 0.0846% | 800000 | 1776 | 1817 |
| TDigest | P99.9 | 315.4417 | 314.683 | 0.2405% | 800000 | 1776 | 1817 |

- **成员与基数**。精确集合存入 10,000 个 UInt64 键。Bloom 目标误判率 1%，Cuckoo 按 10,000 个键初始化。两者都检查所有已插入键，另用 100,000 个未插入键测量误判率。HLL 使用 p=12，以集合大小计算相对误差。
- **频次**。对键 i（0 到 9,999）做一次权重为 ⌊10000/(i+1)⌋ 的保守更新，精确基线为 UInt64 数组。两个宽度都准确估出了最热键。逐键求和（sum_estimates）会重复计算碰撞，表宽从 1,024 增至 4,096 后，高估从 115.31% 降至 8.42%，但载荷已超过稠密数组。需要事件总量时应读取 `total_count()`，两组结果均为 93,668。
- **延迟**。将 100,000 个 Pareto（α=2）样本按轮询分到四个节点。每个节点以 compression=100 压缩并序列化，接收端恢复后合并。精确基线对所有 Double 排序，在 (n−1)q 处线性插值。这里报告的相对误差只适用于这组输入和合并顺序。
- **统计口径**。载荷仅计键、数组元素、位图、指纹、寄存器、计数器或合并后的质心，不含容器开销、空闲容量和排序工作区。快照大小取 `to_bytes().length()`，含格式头。表中未测量进程峰值内存或吞吐量。

## 跨后端验证

[CI](./.github/workflows/ci.yml) 在 Ubuntu 上分别对 Wasm、Wasm-GC、JS、Native 执行零警告检查、构建、测试、Demo 和基准。Wasm 任务还检查格式和生成的接口文件。Native 需要兼容的系统 C 编译器。本地 Windows MinGW 环境若在 MoonBit 运行时编译阶段失败，可先用 Wasm 运行示例。

## 开发路线图

- [x] **阶段 1**：搭建 MoonBit 工程骨架、公共哈希与编解码模块，完成 `BloomFilter` 与 `CuckooFilter` 及测试
- [x] **阶段 2**：完成 `HyperLogLog` 与 `CountMinSketch`（含保守更新、`HeavyHitter` 与 `merge`）及数学误差界测试
- [x] **阶段 3**：完成 `TDigest` 流式分位数模块及序列化 / 合并联调
- [x] **阶段 4**：补充精度与载荷基准、四后端 CI 和双分片延迟演示
- [ ] **阶段 5**：完善 API 和安装文档，准备 Mooncakes 发布

---

## 开源协议

本项目采用 [Apache License 2.0](./LICENSE) 协议开源。
