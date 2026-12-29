# 技术演进与历史试验 / Development measurements

各阶段的基线、输入与进程隔离方式不同。当前结论见[发布记录](../RELEASE.md)和[隔离复测](isolated/README.md)。

[开发版 P3.2.2 配对复测](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/followup/README.md) 相对 P3.2.1，JS 每 8 条写入查一次 P99 的吞吐量提高约 20%，每 64 条查询提高约 10%。新增的 `@hash.hash_string_words` 按低位、高位返回两个 UInt32，哈希值与已有协议一致。以下记录各自使用当时的实现。

[开发版 P3.2.1 配对复测](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/tuning/README.md) 相对 P3.2，JS 百万条 ASCII 键流的 CMS 和 HLL 写入吞吐量分别为 1.507× 和 1.481×。万条输入的分位数摘要留存中位数从 9677 B 降至 8715 B。Windows JS 一写一查改善，但每 8 次写入查询一次仍慢于 0.1.0。以下为历史实验。

[P3.2 同生态对照](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/peers/README.md) 在 Native 和 JS 上比较四个项目。百万个不同字符串、4096 个寄存器时，开发版 HLL 的绝对相对误差中位数为 0.5171%。相同表尺寸下四个 CMS 的平均计数误差相近，开发版 Native 写入更快，JS 写入低于 Kit 和 Frequency。报告列出配置、实际内存、快照迁移和未覆盖的负载。

[开发版与 Mooncakes 0.1.0 的实测对照](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/robust/results.md) 覆盖极小权重、连续双峰、重复值和小容量 Bloom。开发版在 36 组双峰输入中的最大 P90 绝对误差为 0.000216 以内。下列历史实验使用各自标注的基线。

[复现命令](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/README.md) · [P2.2.2 与 P2.2.1 对照](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/comparison.md) · [十轮配对性能](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/trials.md) · [三档结果](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/results.md) · [此前版本对照](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/optimized/comparison.md)

在百万条连续双峰数据中，仅把最高值换成 1,000,000，P90 估计从旧版的 386.410 降至 10.89978，精确值为 10.90000。低峰恰占 90% 时，四种输入顺序下，整数加权组的最大绝对误差从 891 降至 0.00000666。算法使用去掉少数两端质心后的跨度识别间隙，多个极端离群值或相互重叠的峰仍可能影响结果。

独立 Python 脚本复核 45 组数据的 675 条分位数与 CDF 误差，以及 54 条 CMS 和 Top-K 记录。百万级 Pareto 的 P99.9 最大相对误差从 1.68% 降至 0.65%。这些观测仅适用于本次测试条件。

### t-digest 重复查询

[查询性能对照](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/queries/results.md) · [配对记录](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/queries/paired.csv) · [精度复核](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/queries/accuracy.csv)

以 P2.2.2 为基线，百万级 Pareto 流的 JS Release 十轮配对复测中，分位数查询吞吐量中位数从每秒 361 万次升至 1000 万次，CDF 从 479 万次升至 838 万次。逐轮配对倍数的中位数分别为 2.61× 和 1.73×。百万级一写一查约为 1.00×，十万级约为 0.96×。收益主要来自对同一摘要的重复查询。

## 开发路线图

- [x] **阶段 1**：搭建 MoonBit 工程骨架、公共哈希与编解码模块，完成 `BloomFilter` 与 `CuckooFilter` 及测试
- [x] **阶段 2**：完成 `HyperLogLog` 与 `CountMinSketch`（含保守更新、`HeavyHitter` 与 `merge`）及数学误差界测试
- [x] **阶段 3**：完成 `TDigest` 流式分位数模块及序列化 / 合并联调
- [x] **阶段 4**：补充精度与载荷基准、四后端 CI 和双分片延迟演示
- [x] **阶段 5**：补齐五种 JSON 快照、中英文使用说明与 API 速查
- [x] **阶段 6**：百万级多分布实验、独立分位数复核、吞吐量与进程内存测量
- [x] **阶段 7**：候选包独立消费验证、HTTP 网关集成和日志回放
- [x] **阶段 8**：发布 Mooncakes 0.1.0，验证公共源安装、四后端消费示例与 HTTP 网关
- [x] **阶段 9**：发布 0.2.0，复核历史快照、接口兼容性、归档内容和四后端消费，演练旧版回滚


## Historical comparisons

[Development follow-up vs P3.2.1](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/followup/README.md) measures JS mixed workloads, CMS and HLL. The 0.2.0 API `@hash.hash_string_words` returns the low and high UInt32 words of the existing string hash, in that order.

[Development measurements vs P3.2](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/tuning/README.md) show 1.507× CMS and 1.481× HLL paired JS write throughput on ASCII keys. Retained heap per digest fell about 10% at 10,000 observations. Querying after each write improved, but querying every eighth write was slower than 0.1.0 on Windows JS.

[Four MoonBit projects compared](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/peers/README.md) covers CMS, HLL and quantiles on Native and JS. With equal CMS dimensions the four implementations showed similar mean count errors. This development build had the highest Native CMS write throughput, while Kit and Frequency wrote faster on JS. See the report for workload limits, memory measurements and snapshot compatibility.

[Development build versus Mooncakes 0.1.0](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/robust/results.md) covers tiny weights, contaminated bimodal streams, dominant ties, Bloom false positives and throughput. These fixes are absent from 0.1.0.

## Million-event study

The [P2.2.2 comparison](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/comparison.md), [ten paired trials](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/trials.md) and [results](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/results.md) cover accuracy and JS performance. See the [method](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/README.md), [raw measurements](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/performance.csv) and [accuracy data](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/accuracy.csv). Run from the repository root with Node.js 22.7+ and Python 3.10+.

```bash
moon build cmd/study --target js --release
node experiments/run.mjs _build/study
node experiments/report.mjs _build/study _build/study/report
python3 experiments/verify.py _build/study/report/accuracy.csv
```

With a single extreme outlier in a million-event bimodal stream, P90 changed from 386.410 to 10.89978 against an exact 10.90000. When the low mode contained exactly 90% of the data, the maximum absolute error with integer weights fell from 891 to 0.00000666 across four orders. The gap heuristic can still miss overlapping modes or multiple extreme outliers.

Python independently verifies 675 quantile and CDF error rows and 54 CMS and Top-K rows. The largest observed million-event Pareto P99.9 relative error fell from 1.68% to 0.65%. See the [earlier study](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/optimized/comparison.md) for the previous storage and hashing optimizations.

### Repeated t-digest queries

[Ten matched JS Release trials](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/queries/results.md) against P2.2.2 measured median throughput ratios of 2.61× for quantiles and 1.73× for CDF on a million-event Pareto stream. Alternating one write with one P99 query measured 1.00× at one million and 0.96× at 100k.
