# 百万级流式统计实验

[P3.2.2 性能与兼容复测](followup/README.md) · [汇总](followup/tables.md)

[P3.2.1 JS 配对复测](tuning/README.md) · [汇总](tuning/tables.md)

[P3.2 同生态对照](peers/README.md) · [数据汇总](peers/tables.md) · [混合读写复测](peers/results/mixed.csv)

[P3.1 与 Mooncakes 0.1.0 对照及复现方法](robust/results.md)

[P2.2.3 查询结果](queries/results.md) · [60 次独立进程](queries/paired.csv) · [675 条精度记录](queries/accuracy.csv) · [30 条边界记录](queries/stress.csv)

[P2.2.2 精度对照](review/comparison.md) · [十轮配对吞吐量](review/trials.md) · [三档结果](review/results.md) · [配对原始数据](review/paired.csv) · [性能 CSV](review/performance.csv) · [精度 CSV](review/accuracy.csv) · [环境](review/environment.json)

P2.2.1 记录（提交 `7df9020`）如下。

[优化前后对比](optimized/comparison.md) · [优化后三档结果](optimized/results.md) · [交替复测](optimized/paired.csv) · [新版性能 CSV](optimized/performance.csv) · [新版精度 CSV](optimized/accuracy.csv)

以下为固定基线（提交 `da0bf30`）。[三档汇总](results/results.md) · [性能原始数据](results/performance.csv) · [精度原始数据](results/accuracy.csv) · [环境](results/environment.json)

本次测量使用本机 Intel Core i7-14650HX、Windows x64、约 32 GiB 内存、Node.js 26.13.1、MoonBit 0.1.20261218。测量对象是 JS Release 后端。MoonBit 的[导出层](../cmd/study/main.mbt)只调用公开 API，计时器、输入生成和精确基线都在库外。实验不需要第三方包。

## 复现

从仓库根目录运行。建议安装 Node.js 22.7 以上版本和 Python 3.10 以上版本。Windows 上可用 `python` 替换 `python3`。使用新输出目录可以保留已有试验记录。

```bash
moon build cmd/study --target js --release
node experiments/run.mjs _build/study
node experiments/report.mjs _build/study _build/study/report
python3 experiments/verify.py _build/study/report/accuracy.csv
```

加速检查时，在第二条命令末尾加 `--smoke`，仅测 10,000 条、1 轮和种子 17。CI 的 JS 任务采用这个模式。只想复核仓库内的结果时，直接执行 `python3 experiments/verify.py experiments/review/accuracy.csv`。早期 CSV 没有 CDF 原值和热点键，需加 `--legacy` 仅复核分位数。不要将产物目录或本机路径提交到仓库。

## 复现 P2.2.3 查询对照

从仓库根目录运行。使用新的基线副本，避免读取其他提交留下的构建产物。此实验只需构建两版 JS Release 和运行 [query.py](query.py)。

```bash
git clone --local . _build/query-reference
git -C _build/query-reference switch --detach b370468
cd _build/query-reference
moon build cmd/study --target js --release
cd ../..
moon build cmd/study --target js --release
python3 -B experiments/query.py _build/query-reference _build/query-report
```

- **负载**。同一份 [计时脚本](perf.mjs) 分别加载两版产物。按 1 万、10 万、100 万条 Pareto 样本建表并压缩。每个进程先预热，再计时写入、100,000 次循环分位数（0.001 至 0.999）、100,000 次 CDF（以样本值查询），最后做 5,000 次添加一个样本并查询 P99。计时包括首次扫描和创建索引。混合负载包含每次写入后的压缩，不能从中推断单次冷查询延迟。
- **统计**。每档十对独立进程，奇数轮先基线，偶数轮先新版。逐对检查查询校验和、质心载荷和快照长度。使用 [trials.py](trials.py) 的配对中位倍数和 10,000 次重采样区间。此次增加了 CDF 及交替读写预热，直接比较同轮重新测量的两版。短时写入尤其容易受 JIT 和负载波动影响。
- **精度和兼容性**。重新运行三种规模、三个种子和五类分布，将全部 675 条记录按字段对照 [P2.2.2](review/accuracy.csv)，再由 Python 复核分位值、秩及 CDF 误差。边界实验逐行比较快照恢复前后的结果。[回归测试](../tdigest/query_test.mbt)另检查首次和重复查询结果、旧插值选项、序列化字节及失效行为。
- **成本**。对 k 个质心，每种索引的逻辑载荷为 8(k+1) B。分位数使用原始累计权重，CDF 按原顺序累加归一化权重。二分定位后仍按原规则处理跨峰和并列值，连续同值质心可能需要额外扫描。百万级一写一查的配对中位倍数为 0.998，十万级为 0.960。峰值 RSS 包含预热、计时和运行时开销，无法从其差值推出索引占用。

## 复现 P2.2.2 对照

完成上方全量实验后，从仓库根目录执行。配对分配量采集使用支持 `v8.getHeapStatistics().total_allocated_bytes` 的 Node，本次使用 26.13.1。基线为 `7df9020`，只在基线副本中添加同一份 [边界实验程序](../cmd/stress/main.mbt)，不改变任何算法包。以下命令适用于 Bash，Windows PowerShell 7 可将 `cp -R` 换成 `Copy-Item -Recurse`。

```bash
git clone --local . _build/p222-reference
git -C _build/p222-reference switch --detach 7df9020
cp -R cmd/stress _build/p222-reference/cmd/
cd _build/p222-reference
moon build cmd/study --target js --release
moon run cmd/stress --target js --release > ../study/report/stress-base.csv
cd ../..
moon run cmd/stress --target js --release > _build/study/report/stress-current.csv
node experiments/paired.mjs _build/p222-reference _build/study/report/paired.csv --extended
python3 experiments/trials.py _build/study/report
python3 experiments/review.py experiments/optimized _build/study/report
python3 -B experiments/test_verify.py
python3 -B experiments/test_trials.py
```

- **边界实验**覆盖三个规模。控制组中 90.1% 位于低峰，污染组仅把最大值换为 1,000,000。另取恰好 90% 低峰，分别加权 2 或逐个插入两次。步长为 1、3、7919、n−1，均与样本数互质。[脚本](review.py)从分位点两侧的次序统计量独立计算精确值，并核对 30 对测试的恢复结果。[旧版](review/stress-base.csv)和[新版](review/stress-current.csv)均包含序列化前后的 P90、CDF 与快照字节数。
- **独立复核**按种子重建样本，对照 675 条分位数及经验中秩，重新计算 CDF 误差。Python 另用整数哈希和普通数组重放保守更新，检查两种宽度、三种布局的累计高估、最坏高估和载荷。按精确频次计算所报热点键的命中率、并列命中率与召回率，并检查估计顺序。候选键由 MoonBit 导出，独立复核不重现候选淘汰过程。
- **配对实验**使用同一份新版计时脚本加载两版 JS，五种实现各十对，每对各一个新进程，顺序逐轮交替。以成对比值的中位数汇总，固定随机种子 222，有放回重采样十对共 10,000 次，取第 250 和 9750 个有序结果。区间反映本机重复测量波动。未固定 CPU 频率，也未隔离其他系统负载。
- **分配量**取构造前至写入完毕、主动 GC 前的 V8 累计分配字节差，包含输入生成和运行时分配，不含所有外部内存。它不能替代峰值 RSS 或 GC 后留存量。十轮配对使用 Pareto 流测试 t-digest，与双峰边界实验分开。写入配对倍数为 1.007，查询为 0.851。查询点估计下降约 15%，95% 重采样区间为 0.746–1.066，无法据此断言所有负载都会出现相同降幅。两版配对留存差值均为负，不能用来估计摘要大小。
- **复测记录**保留了优化查询循环前的[首次结果](review/initial-trials.md)和[首次配对数据](review/initial-paired.csv)。之后只有 t-digest 实现变化，重新运行了全部十对 t-digest、三档各五轮单独计时以及全量精度实验。其他四个配对对象沿用原十对记录。

## 历史对照 P2.2 → P2.2.1

要重现历史版本，请先在独立副本切换到 `7df9020` 并按该版本说明完成实验。仅做 CSV 对照时直接运行最后一条。基线提交必须在本地可用，`_build/reference` 应是新目录。

```bash
git clone --local . _build/reference
git -C _build/reference switch --detach da0bf30
cd _build/reference
moon build cmd/study --target js --release
cd ../..
node experiments/paired.mjs _build/reference _build/study/report/paired.csv
python3 experiments/compare.py experiments/results _build/study/report
```

[对照脚本](compare.py)按数据规模、输入顺序、种子、分布、分片和分位点配对。它检查 675 个精确分位值一致，并检查相同宽度的普通、紧凑 CMS 和基线的总高估、最坏高估与热点命中率一致。完整试验中各结构的运行时间会受系统负载影响。为减少这个影响，[交替复测](paired.mjs)在同一台机器上按原配置连续运行两版，每次启动新进程，四轮中两轮基线在前、两轮新版在前。速度倍数是四个配对比值的中位数。

### CMS 的两个独立变量

| 配置 | 宽度 × 深度 | 常规计数载荷 | MCMS 快照 |
| --- | ---: | ---: | ---: |
| cms | 16384 × 4 | 512 KiB | 524309 B |
| packed | 16384 × 4 | 128 KiB | 524309 B |
| wide | 65536 × 4 | 512 KiB | 2097173 B |

packed 与 wide 为紧凑存储，单元达到 65535 时使用额外的 UInt64 映射。每个溢出项另计 4 B 索引和 8 B 计数，容器和运行时的成本反映在进程测量中。相同宽度下只改变存储方式。wide 将节省的容量用于增加列数，减少碰撞，代价是完整快照扩大约四倍。Zipf 下 wide 的最大逻辑载荷为 524336 B，超出常规预算 48 B。高频键很多或计数器普遍很大时，紧凑模式可能不再省空间。

### t-digest 的间隙判定

新版先从已排序的质心两端各略去 2.5%（向下取整，最少 1 个、最多 4 个），只用于估计跨度，所有样本仍参与统计。相邻均值之间的距离需同时大于该跨度的 5% 和两侧局部间距的 16 倍，且至少有四个点。压缩时保留间隙两侧的观测点。查询时将间隙内的 CDF 视为累计质量平台，分位数仅在跨越边界的一个样本步长内做线性插值。这是启发式规则，极端离群点、相互重叠的峰和已在旧快照中混合的质心都可能影响效果。压缩时保护两侧锚点，整数频次的边界以未归一化的样本序号处理。

## 如何读百万级基线结果

- **成员判定**。Bloom 每秒写入约 41 万个字符串，回收后留存约 4.58 MiB，JS Set 约 42.89 MiB。但 Bloom 的进程峰值 RSS 达 160.9 MiB，高于 Set 的 146.8 MiB。要在有硬内存限制的服务中使用，仍需分析字符串编码和分配过程。
- **频次与热点**。固定 16,384 × 4 的保守更新 CMS 在 Zipf 数据上的逐键求和高估中位数为 13.57%，在均匀数据上为 154.09%。前者三轮 Top-10 全部命中，后者最低命中 1 项。频次接近时，较小的计数误差也可能改变排序。应通过 `total_count()` 获取流总量。
- **延迟**。t-digest 每秒写入约 848 万条，留存约 25 KiB。JS Float64Array 写入并排序约 967 万条每秒，留存约 7.63 MiB。二者峰值 RSS 仅相差约 0.4 MiB，不能据此断言 t-digest 会显著降低进程峰值。全量数组需要保留所有样本，t-digest 可以持续更新。
- **连续双峰的 P90**。种子 97、四分片时，排序结果为 10.8999，估计为 520.7265。估计落在两个峰之间的空白区，秩误差仅 0.0102 个百分点。与只含两个重复值的 ties 不同，这里每个峰内有连续变化，质心插值会穿过空白区。新版在同一输入上估计为 10.89987，秩误差为 0.0027 个百分点。若业务以 100 ms 为告警线，基线与精确结果会给出相反结论。对阈值敏感的业务建议另行统计超过阈值的请求数。

## 性能和内存

[运行器](run.mjs)依次测 10,000、100,000、1,000,000 条事件。基线每档 8 个配置 × 5 轮，共 120 个进程。新版增加 packed 和 wide，每档 10 个配置 × 5 轮，共 150 条性能记录。每轮轮换顺序、串行启动全新的 Node 子进程。报告给出中位数和写入范围，不从单轮最好值推断性能。没有绑核或固定 CPU 频率。较短的计时容易受 JIT 和系统负载影响。

[每个进程](perf.mjs)用最多 20,000 条样本预热同一实现。两次主动 GC 后记录基线，创建被测对象，计时写入，再执行两次 GC 并测量内存，最后计时查询。写入包含键或样本生成、跨语言调用和最终压缩或排序，不含构造器、快照、基线校验和主动 GC。查询累积校验值防止结果被丢弃。

| 任务 | 数据与参数 | 查询方式 |
| --- | --- | --- |
| Set、Bloom、Cuckoo | 十进制字符串 0 到 n−1。Bloom 目标误判率 1%，Cuckoo 请求 1.25n 容量并按桶数向上取整 | 依次查询 n 个已插入键 |
| HLL | 同一批字符串，p=12 | 512 次全表基数估算，不能与单键查询直接比较 |
| Map、CMS | 轮询 min(n, 100000) 个字符串键，CMS 保守更新，尺寸见上表 | n 次计数查询 |
| sorted、digest | 确定性置换的 Pareto 样本，α=2，最小值 10。digest 压缩参数 100 | 在 0.001 至 0.999 间循环查询 100000 次 |

四分片合并只计将四个已构造的等长分片依次合入新对象的总耗时，不含数据生成、序列化和传输。该阶段在内存测量后运行。每进程只测一次四路合并，亚毫秒结果只作量级参考。

- **留存量**为写入前后 `heapUsed + external` 的差。external 已含 ArrayBuffer。该数值会混入 V8 代码、缓存和回收噪声，不能视作对象精确大小。新版 t-digest 的百万级留存差值为负，表示其他回收量超过新增留存，无法从这次采样可靠推断其对象大小。
- **峰值 RSS** 为建表后读取的 `process.resourceUsage().maxRSS`，从 KiB 换算为字节。覆盖进程启动、预热、写入及主动 GC，不含后续查询和合并。CSV 还保留两个采样点的即时 RSS 和累计峰值。各进程基线不同，不直接用峰值相减推算对象大小。
- **逻辑载荷**来自 `memory_bytes()` 或数组 byteLength，快照大小来自 `to_bytes()`。原始 CSV 的内存列均以字节计，耗时以毫秒计，吞吐量为每秒操作数。

## 精度与独立复核

[精度进程](accuracy.mjs)不参与计时。每个规模分别使用 xorshift32 种子 17、43、97，按确定顺序重新生成输入。原始 CSV 使用比例值，汇总表转换为百分比。三次观测的最大值不构成通用误差上界。

1. **成员和基数**。用 JS Set 精确去重伪随机整数的十进制字符串。检查所有插入成功、所有成员均可查到，再查询 n 个带独立前缀的缺失键。记录误判率、HLL 与精确集合大小的相对误差。
2. **频次**。从 min(100000, n/2) 个键中均匀抽样，或按有限 Zipf 分布（指数 1.1）逆变换抽样。用 Map 逐键验证 CMS 不低估。excessRatio 为各键高估量之和除以 n，worst 为单键最大高估。HeavyHitter 和精确表各取 10 项，真值同频时按键的数值升序。两个集合大小相同，所以 P@10 与 R@10 相等。tieAwareHits 允许所有达到第十名频次的并列键。
3. **分位数**。均匀、Pareto、对数正态（μ=3、σ=1）、连续双峰和两点重复值各用单流和四分片。双峰为 90% 的 [10,10.9) 与 10% 的 [1000.9,1001)；重复值为 99% 的 10 与 1% 的 1000。Pareto 另测 2、8、16 分片以及单流升序和降序。按序号轮询分片，按分片编号依次合并。对 P50、P90、P95、P99、P99.9 共生成 675 行。
4. **误差定义**。精确值在排序后索引 (n−1)q 处线性插值。相对误差为 |估计值 / 精确值 − 1|。估计值 x 的秩区间为 [P(X < x), P(X ≤ x)]，秩误差取 q 到该区间的距离。CDF 误差在精确分位值处对比经验中秩。[Python 复核脚本](verify.py)重新生成原始样本，以 statistics.quantiles 的 inclusive 方法和 bisect 独立核对精确分位值、相对误差及秩误差。

JS 快速检查对固定样本执行断言，包括成员零漏报、CMS 非低估、Zipf 热点命中、分位数单调性和秩误差。速度和 RSS 不设跨机器硬门槛。
