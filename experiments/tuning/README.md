# P3.2.1 · JS 性能与内存复测

[汇总和区间](tables.md) · [百万级原始结果](runs.csv) · [留存](memory.csv) · [混合负载](mixed.csv) · [含发布版的独立复测](release.csv)

对照组取自 P3.2 的 [6365336](https://github.com/joker530-Y/moon-sketch/commit/6365336fc6205bb225b7182bf0d49669dbbd4dd5)。用同一台 i7-14650HX、Moon 0.1.20261218、JS Release 重新编译两版，交替启动独立进程。采用[上一轮](../peers/README.md)的生成器、参数和计时口径。没有将之前单独测得的竞品数据与本轮速度相除。

## 解释结果

- **字符串写入**。JS 将 FNV 和 SplitMix64 的中间值拆成两个 32 位整数，缓存常用种子初值，非 ASCII 回退到原 UTF-8 字节流程。CMS 和 HLL 配对写入分别为 1.507× 和 1.481×，CMS 查询为 1.537×。输入是十进制 ASCII 键，结果不能外推到 Unicode、二进制键或 Native。
- **摘要留存**。正权重的内部符号位记录点质量标志。压缩后缩减大批次的空闲空间。万条均匀输入每实例的留存中位数为 9676.5 → 8714.5 B，减少 9.94%。逻辑载荷 API 仍按每个质心 17 B 统计，快照保持单独的标志字段。百万条分位数实验全进程峰值 RSS 中位数为 62056 → 62160 KiB，没有观察到明显下降。
- **混合读写**。单个新增值用二分定位，较小批次只排序新增部分再归并。相同均值可能对应不同权重，发现相同值时回到原排序以保持顺序。每写一个样本查询 P99，双版本复测为 P3.2 的 1.145×，三版本复测为 P3.2 的 1.157×、0.1.0 的 1.102×。独立重复查询的配对倍数 0.974×，区间覆盖 1。每 8 次写入查询的三版本结果为 P3.2 的 0.934×、0.1.0 的 0.864×，后者的区间不含 1。每 64 次写入查询的区间较宽。后续应单独测量小批次归并、复制和重复值回退成本。
- **校验**。每种结构 12 对百万级输入，逐对核对全部输出、二进制快照与同版恢复结果，对照 P3.2 历史精度字段。另用独立 Python 校验 45 组数据的 675 行分位数和 CDF 误差，复核 P3.2 的压力测试输出。对加权流按 1、2、8、64、800 条刷新，检查 6567 个节点的 P99、CDF、字节及两版互读。18 项 JS 与 Native 方向性检查包含 0.1.0 和当前构建。旧读取器仍拒绝 MTDG v4，升级时先升级读取方。

## 复现

在本次提交的干净仓库根目录运行。需要本地 Git 历史包含 6365336，设置 MOON_HOME，并使用已缓存的 Mooncakes 0.1.0 原始 ZIP。脚本核验 SHA-256。工作目录请放在仓库外或被忽略的 _build 目录下，重跑会覆盖当前目录 CSV。

WSL2 Ubuntu 24.04.5、Node 22.23.5、Python 3.12.3 和 GNU time。与 P3.2 相同，Native 需要 mimalloc。可用 ARCHIVES 指向 registry/cache。

```sh
work=$(mktemp -d)
python3 -B experiments/peers/tune.py "$work" peers
python3 -B experiments/peers/tune.py "$work" wire
```

Windows x64、Node 26.13.1。此处使用 MOON_HOME/registry/cache。

```powershell
python -B experiments/peers/tune.py _build/tune mixed
python -B experiments/peers/tune.py _build/tune release
python -B experiments/peers/tune.py _build/tune accuracy
python -B experiments/tuning/report.py
```

仅复核已提交结果时运行最后一行。Python 不要使用 -O。百万级测量使用两个分布、三个种子、每组两轮。留存为 6 对进程，每次在显式 GC 前后观察 64 个实例存活时的 heapUsed + external 增量，再除以 64。混合测量从百万条 Pareto 的快照恢复，预热后追加 32768 条，三个查询间隔轮换。表中混合速率按写入条数计，包含查询耗时。双版本交替 12 轮，三版本每种次序两次，检查每轮累积查询结果和逻辑载荷。吞吐量列为各版本中位数，倍数列为逐轮新版/基线的中位数。区间用固定种子对配对比值重采样一万次，反映本机运行波动，重复输入不能视作独立数据集。
