# MoonBit 流式统计库选型 / Choosing a MoonBit sketch library

下面比较指定版本的公开接口。功能依据为 Mooncakes 归档中的 pkg.generated.mbti，快照列只列已完成的跨后端复测。未测不等于缺少实现。四个库的快照没有互通约定。

| 版本 | 成员判定 | 基数、频次、分位数 | Native ↔ JS 快照实测 | 优先考虑的需求 |
|---|---|---|---|---|
| [moon-frequency-sketch 0.2.0](https://mooncakes.io/docs/Hhsqoo/moon-frequency-sketch) | Bloom、CountingBloom | HLL、CMS、CountSketch、TDigest | CMS | 滑动窗口、衰减计数、频次监控 |
| [moon-distinct-sketch 0.2.1](https://mooncakes.io/docs/yhsrtty/moon-distinct-sketch) | Bloom、CountingBloomFilter | HLL、HLLPlus、CMS、QuantileSummary | HLL、分位数，含 0.2.0 → 0.2.1 | 多租户、集合相似度、分区统计 |
| [moon-sketch-kit 0.1.0](https://mooncakes.io/docs/cauchyQ/moon-sketch-kit) | Bloom | HyperLogLogLite、CMS、QuantileSummary | 未测 | 预算规划、质量策略、窗口报告 |
| [moon-sketch 0.2.0](https://mooncakes.io/docs/joker530-Y/moon-sketch) | Bloom、Cuckoo | HLL、CMS、TDigest | P3.2 开发版测过三项，发布版迁移见下 | 可删除集合、网关统计、跨版本恢复 |

**选择边界**　需要撤销已知插入的成员、按窗口合并统计并保留历史快照时，本库提供一套四后端接口。Cuckoo 不支持合并，删除前须确认该键已插入。五种结构都可读写二进制和 JSON。旧版 0.1.0 拒绝压缩摘要 v4，先升级读取方。单独追求 JS 写入速度可先测 Frequency 和 Kit，强一致计费应使用精确表。

**Evidence and scope.** Choose Frequency for decaying counts, Distinct for set similarity, Kit for budget planning, or moon-sketch for Cuckoo deletion and a documented snapshot upgrade path. Only delete confirmed insertions. The snapshot column describes tested Native/JS exchanges within each project. It does not establish interoperability between projects. The historical comparison predates our 0.2.0 release.

- [历史横向实验与参数](README.md) · [双向读写记录](results/compat.csv) · [0.2.0 迁移与回滚](../../MIGRATION.md)
- [后续写入实测](../followup/keys.csv)中，本库开发版 JS 百万 ASCII 键 CMS 为 2.222 M/s，Frequency 为 4.130，Kit 为 5.686。不能把不同版本、负载或内存口径拼成当前排名。
- [真实行程回放](../taxi/README.md)只测试本库发布包，未对其他库重新排名。
