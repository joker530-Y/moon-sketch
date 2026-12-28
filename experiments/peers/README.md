# P3.2 · 四个 MoonBit 流式统计库的实测对照

[汇总表](tables.md) · [主实验](results/runs.csv) · [补充实验](results/alt_runs.csv) · [留存内存](results/memory.csv) · [补充内存](results/alt_memory.csv) · [快照](results/compat.csv) · [混合负载](results/mixed.csv)

## 可以从结果中读出什么

- **去重**。相同 4096 个寄存器，百万个不同十进制后缀的字符串下，moon-sketch HLL 的绝对相对误差中位数为 0.5171%。一万个不同键重复到百万条时升至 2.3976%。改变键格式后，后一组 Kit 为 1.8404%，本库为 2.8319%。在各含一万条输入的实例上，本库 HLL 的 Native 和 JS 留存估计分别为 5162 和 4602 B，均为这组最小。
- **频次**。相同 2048 × 4 表，均匀键流中四个 CMS 每键平均绝对计数差均在 252–253。8192 个键挤入每行 2048 列，适合观察碰撞，不适合要求精确计数的业务。本库 Native 写入 14.61 M/s，JS 仅 1.175 M/s，后者低于 Kit 的 5.332 和 Frequency 的 3.988。
- **相同基础计数器预算**。64 KiB 下本库紧凑模式把宽度扩为 8192，每键误差降至 19.824；Kit 扩为 4096 后为 84.746。Native 留存约 80 KiB/实例，JS 实际空间差异很大。紧凑模式的大计数使用额外映射，不能假定实际内存固定。
- **分位数**。百万条均匀整数下，本库四个分位点的平均相对误差中位数为 0.0338%，Frequency 为 0.3251%。本库 Native 写入和查询分别为 13.459 和 31.924 M/s。万条输入时 Kit 保留全部值，排序后查询最快，均匀误差 0.0029%，同时需要更高的留存内存。JS 万条留存中 Frequency 为 8827 B，本库为 9677 B。
- **异常值复查**。Frequency 在百万不同字符串上估出 429457 至 438640，换成另一种键格式后误差中位数从 56.25% 降到 20.42%。Distinct 在此处的 200 条目限制下，百万均匀输入、种子 17 的 P50 为 8049，精确值为 499999.5。换序后四点平均相对误差仍很大。以上仅描述给定发布版本和参数。没有据此判定其他配置失效或推断具体原因。

## 对象与方法

| 简称 | 来源 | CMS 宽 × 深 | 基数 | 分位数 |
|---|---|---|---|---|
| ours | [moon-sketch 37387e6](https://github.com/joker530-Y/moon-sketch/tree/37387e6338d858a7c383e81615789b093e211cc3) | 2048 × 4 | HLL p=12 | t-digest compression=100 |
| frequency | [moon-frequency-sketch 0.2.0](https://github.com/Hhsqoo/moon-frequency-sketch) | 2048 × 4 | HLL p=12 | t-digest compression=100 |
| distinct | [moon-distinct-sketch 0.2.1](https://github.com/yhsrtty/moon-distinct-sketch) | 2048 × 4 | HLL p=12 | QuantileSummary ε=0.01，最多 200 条 |
| kit | [moon-sketch-kit 0.1.0](https://github.com/cauchyQ/moon-sketch-kit) | 2048 × 4 | HLL-lite 4096 桶 | 整数全量排序，最近秩索引 |

本库作者自行评测，精确参考由独立 Python 代码计算。三个外部项目使用 Mooncakes 发布包，注册表均声明 Apache-2.0。[版本及 SHA-256](build.py) 固定到归档内容，不依赖各仓库主分支，也没有将对方源码放进本仓库。比较四者共有的三类操作。HLL-lite、两个 t-digest、有限条目摘要及全量排序各有不同的语义，参数相似不能推导相同误差保证。

- 每组用 17、43、97 三个种子。j = (7919i + seed) mod n。种子改变起点和字符串前缀，三次结果相关。每一行误差先在同一输入内计算，再取三个种子的中位数。两个后端的汇总误差和附加字段经过数值一致性检查。
- CMS 的 A 为 j mod 8192，B 把 j 不能被 5 整除的项映射到 j mod 16，其他保持不变。以完整计数数组为基线，检查全部 8192 个键，无低估。补充实验按每个基础槽位分别计 2、8、8、4 B，宽度分别为 8192、2048、2048、4096，深度均为 4。此处计入逻辑计数器，不包含容器和溢出表。
- HLL 的 A 为百万个不同键，B 为一万个键重复一百次。补充实验对键编号乘 104729 再模 1000000007，并加入 event 字段，唯一数保持不变。
- 分位数 A 使用 0 到 n−1 的整数，B 有 90.1% 的值落在低峰、其余位于高峰。补充实验将 j 置换为 (j+10j²) mod n。P50、P90、P95、P99 对照 Type 7，求四点平均绝对相对误差。另用 Native 重新运行并排序完整样本复核 [168 个主实验点](results/quantiles.csv) 和 [72 个补充点](results/alt_quantiles.csv)。Kit 的 quantile_sorted 使用二重循环，四方共同规模选一万，百万规模仅比较三个流式实现。Kit 取整索引和 Type 7 的定义差异也计入误差。
- 计时包含创建、公共 API 写入和键生成。显式压缩及 Kit 的一次排序计入写入。查询阶段固定读取 CMS 10 万次、HLL 512 次、分位数 5 万次，包括首次读取。每组单独进程，预热 2000 个样本，轮换启动顺序。表中吞吐量取 A、B 各三次共六次的中位数。JS 短任务会受到 JIT 影响，微小差异不作排名依据。
- 进程峰值使用 GNU time 的最大 RSS，包含启动、运行时、结果输出和可用的快照操作。独立留存实验用 A 输入，每个进程同时保留 64 个装入一万条数据的实例，取前后差除以 64，再取三轮中位数。Native 通过 [mimalloc 访问器](alloc.c) 统计当前线程存活块，JS 强制 GC 后用 heapUsed + external。测量在批量查询前完成，包含少量引用和分配器粒度误差，没有覆盖热点查询索引。留存列不能外推为百万条或相同 RSS。
- CSV 中 mean、worst 对 CMS 为平均和最大绝对计数差，对分位数为平均和最大相对误差，对 HLL 为单点绝对相对误差。extra 依次为低估键数、P90 相对误差和基数估计。peak_kib 为 KiB，wire_bytes 为编码前的二进制字节数。

## 快照迁移

使用一万条 B 输入、种子 17。通过 Base64 原样传输二进制，在 JS 写 Native 读和反向两种情况下比较恢复后的全部探针。另在主实验和补充实验中对所有可用格式做同进程往返。不同项目之间没有共同的线格式，不尝试相互解码。

| 写入方 → 读取方 | CMS | HLL | 分位数 |
|---|---|---|---|
| 本库 P3.1 → P3.1 | 相同 | 相同 | 相同 |
| 本库 0.1.0 → P3.1 | 相同 | 相同 | 相同 |
| 本库 P3.1 → 0.1.0 | 相同 | 相同 | 拒绝 v4 |
| Frequency 0.2.0 → 同版 | 相同 | — | — |
| Distinct 0.2.1 → 同版 | — | 相同 | 相同 |
| Distinct 0.2.0 → 0.2.1 | — | 相同 | 相同 |
| Distinct 0.2.1 → 0.2.0 | — | 相同 | 拒绝 |
| Kit 0.1.0 | — | — | — |

相同表示查询结果最大绝对差为零。横线表示本次在发布包公开接口中没有找到对应的完整二进制写入及恢复组合。统计报告导出没有算作可恢复快照。此次 32 个方向性用例中有 28 个一致、4 个读取器返回错误。未覆盖所有版本、损坏数据和恢复后的任意新写入。

## 混合读写回退

[独立脚本](mixed.py) 在 Windows x64、Node.js 26.13.1 下比较注册表 0.1.0、P3.1 和临时插入原型。百万 Pareto 样本预构建，每次用快照恢复相同的起始状态，计时仅含 32768 次追加与每 1、8、64 次写入后的 P99 查询。三种构建的六种启动次序各跑两次，批量顺序也轮换。检查查询累加和与最终质心载荷一致。表中为配对倍数的中位数及一万次重采样的 95% 区间。

一写一查为 0.910×，与 [P3.1 初测](../robust/results.md) 方向一致。每次 add 都使查询索引失效，下一次分位数查询触发压缩。原型仅在单个新增值时尝试二分插入，遇到相等值退回排序。单写吞吐量相对 P3.1 达 1.084×，但每 8 和 64 次写入才查询时分别为 0.932× 与 0.891×。后两组没有进入单写分支，说明代码布局、JIT 或系统噪声仍需分离。这组实验无法将全部回退归因于排序。保留原型用于复测，生产代码未采用。下一步应对排序、重复值扫描和 K1 合并分别计时，再决定优化方案。

## 复现

主实验使用 Intel Core i7-14650HX、WSL2 Ubuntu 24.04.5 x86-64、GCC 13.3、Moon 0.1.20261218、Node.js 22.23.5、Python 3.12.3、GNU time。Native Release 需导出 mi_heap_visit_blocks 和 mi_heap_get_default。请在本次提交的干净工作树执行，后续版本需要先核对库代码与 37387e6 一致。所有脚本只使用标准库。不要使用 python -O，验证依赖断言。

```bash
# 仓库根目录。缓存已存在时可以跳过下载。
work=$(mktemp -d)
for dep in joker530-Y/moon-sketch@0.1.0 Hhsqoo/moon-frequency-sketch@0.2.0 \
  yhsrtty/moon-distinct-sketch@0.2.0 yhsrtty/moon-distinct-sketch@0.2.1 \
  cauchyQ/moon-sketch-kit@0.1.0; do
  (cd "$(mktemp -d)" && echo 'name = "study/cache"' > moon.mod && moon add "$dep") || exit 1
done
cd experiments/peers
python3 -B build.py "$work/main"
python3 -B run.py "$work/main" compare compatibility memory replay
python3 -B build.py "$work/alt" --alternate ours frequency distinct kit
python3 -B run.py "$work/alt" --alternate compare memory replay
```

可指定 ARCHIVES 指向已有 registry/cache。两套实验使用不同的新目录，重跑会覆盖对应 CSV。混合负载在仓库根目录执行 `python -B experiments/peers/mixed.py`，需要包含 37387e6 的 Git 历史、设置好 MOON_HOME 并缓存 0.1.0。最后执行 `python -B experiments/peers/report.py` 校验记录并重新生成汇总表。仅复核仓库中现有结果时只需运行最后一条命令。
