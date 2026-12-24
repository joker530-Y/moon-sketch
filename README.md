# moon-sketch

**纯 MoonBit 概率数据结构与流式统计算法库**  
*Pure MoonBit Probabilistic Data Structures & Streaming Analytics Library*

`moon-sketch` 是一个零外部依赖、全后端（Native / Wasm / JS）通用的纯 MoonBit 概率数据结构库，旨在补齐 MoonBit 生态在大规模数据去重、频次统计、成员判定与尾部延迟分位数估算领域的空白。

---

## 设计目标与生态价值

在日志分析、实时监控、数据库查询优化、网络流量统计以及 AI 推理延迟监控（如 P95 / P99）等场景中，精确统计往往需要线性增长的内存开销。概率数据结构（Sketch）能够以 **KB 级固定内存**完成百万级数据流的实时估算。

本项目追求以下核心特性：

- **零外部依赖**：纯 MoonBit 实现，不绑定特定平台或运行时，支持 Native / Wasm / JS 多后端。
- **确定性哈希基础设施**：内置高质量 64-bit 哈希函数（SplitMix64 / Murmur/XXHash 风格），保证跨平台行为一致。
- **统一分布式合并与序列化**：规划所有核心数据结构统一支持 `merge` 合并操作以及字节 / JSON 序列化与反序列化，便于多节点聚合与快照持久化。
- **严谨的工程验证**：除单元测试外，配套数学性质与误差界自动化验证测试。

---

## 规划模块

| 模块 | 解决的问题 | 核心特性 | 状态 |
| :--- | :--- | :--- | :--- |
| **`BloomFilter`** | 成员判定（Membership） | 支持按预期元素数与目标误判率自动计算位数组大小与哈希次数 | 规划中 |
| **`CuckooFilter`** | 可删除成员判定 | 支持元素删除的高空间利用率过滤器 | 规划中 |
| **`HyperLogLog`** | 基数估计（Cardinality） | 固定小内存估算超大规模独立元素数，支持小基数线性计数修正与 `merge` | 规划中 |
| **`CountMinSketch`** | 频次与热点统计（Frequency） | 支持标准更新与保守更新（Conservative Update），降低过估误差，附带轻量 Heavy Hitter / Top-K 追踪 | 规划中 |
| **`TDigest`** | 流式分位数估计（Quantiles） | 面向延迟监控等长尾分布的高精度估算（P50 / P90 / P99 / P99.9），支持 `merge` 与快照保存 | 规划中 |

---

## 验证与基准测试计划

- **数学不变量与误差界测试**：
  - 过滤器零漏报（False Negative Rate = 0）验证
  - `CountMinSketch` 无低估性质验证
  - `HyperLogLog` 与 `TDigest` 在不同分布下的标准误差上界验证
- **一致性测试**：
  - 分布式 `merge` 与单机全量插入等价性验证
  - 序列化 / 反序列化往返（round-trip）一致性测试
- **端到端示例与 Benchmark**：
  - 提供流式日志 / 延迟分析可运行 Demo
  - 输出与精确统计（`HashSet` / 全量排序）的内存占用与精度对比报告

---

## 开发路线图

- [ ] **阶段 1**：搭建 MoonBit 工程骨架、公共哈希与序列化模块，完成 `BloomFilter` 与 `CuckooFilter` 及单元测试
- [ ] **阶段 2**：完成 `HyperLogLog` 与 `CountMinSketch`（含保守更新与 `merge`），补充数学误差界测试
- [ ] **阶段 3**：完成 `TDigest` 流式分位数模块，完成所有结构的序列化与合并联调
- [ ] **阶段 4**：完善流式分析 Demo、内存 / 精度 Benchmark、中英文文档并整理发布

---

## 开源协议

本项目采用 [Apache License 2.0](./LICENSE) 协议开源。
