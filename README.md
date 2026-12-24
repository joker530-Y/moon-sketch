# moon-sketch

[![CI](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml/badge.svg)](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml)

**纯 MoonBit 概率数据结构与流式统计算法库**  
*Pure MoonBit Probabilistic Data Structures & Streaming Analytics Library*

`moon-sketch` 是一个零外部依赖、全后端（Native / Wasm / JS）通用的纯 MoonBit 概率数据结构库，旨在补齐 MoonBit 生态在大规模数据去重、频次统计、成员判定与尾部延迟分位数估算领域的空白。

---

## 设计目标与生态价值

在日志分析、实时监控、数据库查询优化、网络流量统计以及 AI 推理延迟监控（如 P95 / P99）等场景中，精确统计往往需要线性增长的内存开销。概率数据结构（Sketch）能够以 **KB 级固定内存**完成大规模数据流的实时估算。

- **零外部依赖**：纯 MoonBit 实现，不绑定特定平台或运行时，支持 Native / Wasm / JS 多后端。
- **确定性哈希基础设施**：内置 `fnv1a64`、`splitmix64`、`hash_bytes` / `hash_string` / `hash_u64` 与 Kirsch-Mitzenmacher 双哈希（`hash_pair`），保证跨平台行为一致。
- **统一分布式合并与序列化**：已实现的核心数据结构均支持 `merge`（过滤/基数/频次）以及带魔数与版本校验的紧凑小端二进制快照（`to_bytes` / `from_bytes`）。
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
| `tdigest` | `TDigest` | 面向延迟监控长尾分布的高精度流式分位数估算（P50 / P90 / P99 / P99.9） | 规划中 |

---

## 快速开始

确保已安装 MoonBit 工具链（测试环境：`moon 0.1.20261218`）：

```bash
# 静态检查（零警告）
moon check --deny-warn

# 运行全部单元测试（33 passed, 0 failed）
moon test

# 运行端到端流式分析 Demo
moon run cmd/demo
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
```

---

## 实测 Demo 输出（20,000 事件 / 2 分片）

以下为 `moon run cmd/demo` 的实际输出：

```text
=== moon-sketch Streaming Analytics Demo ===
Events processed: 20000 (2 shards)

[1] HyperLogLog (p=12, 2-shard merge)
  Exact unique users : 4500 (HashSet overhead >> 4 KB)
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

[5] Binary snapshot sizes (to_bytes)
  HLL snapshot       : 4102 B
  CMS snapshot       : 8213 B
  Bloom snapshot     : 6009 B
  Cuckoo snapshot    : 4109 B
```

---

## 开发路线图

- [x] **阶段 1**：搭建 MoonBit 工程骨架、公共哈希与编解码模块，完成 `BloomFilter` 与 `CuckooFilter` 及测试
- [x] **阶段 2**：完成 `HyperLogLog` 与 `CountMinSketch`（含保守更新、`HeavyHitter` 与 `merge`）及数学误差界测试
- [ ] **阶段 3**：完成 `TDigest` 流式分位数模块及序列化 / 合并联调
- [ ] **阶段 4**：补充完整内存 / 精度 Benchmark、JSON 快照支持与英文文档并整理发布

---

## 开源协议

本项目采用 [Apache License 2.0](./LICENSE) 协议开源。
