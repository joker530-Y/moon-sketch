# 百万级流式统计实验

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

加速检查时，在第二条命令末尾加 `--smoke`，仅测 10,000 条、1 轮和种子 17。CI 的 JS 任务采用这个模式。只想复核仓库内的结果时，直接执行 `python3 experiments/verify.py experiments/results/accuracy.csv`。不要将产物目录或本机路径提交到仓库。

## 比较版本

完整实验结束后，可从仓库根目录运行以下命令。仅做 CSV 对照时直接运行最后一条。基线提交必须在本地可用，`_build/reference` 应是新目录。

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

相邻均值之间的距离需同时大于全局跨度的 5% 和两侧局部间距的 16 倍，且至少有四个点。压缩时保留间隙两侧的观测点。查询时将间隙内的 CDF 视为累计质量平台，分位数仅在跨越边界的一个样本步长内做线性插值。这是启发式规则，极端离群点、相互重叠的峰和已在旧快照中混合的质心都可能影响效果。改进边界处理后，已重新测量全部 digest 性能与精度行，其他结构沿用同一轮未受影响的实测行。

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
