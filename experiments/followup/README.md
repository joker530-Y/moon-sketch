# P3.2.2 性能与兼容性复核

[配对区间及同轮横向结果](tables.md) · [百万条](runs.csv) · [留存](memory.csv) · [混合读写](release.csv) · [四项目复测](keys.csv)

从 Git 取 P3.2.1 的 `77e88aa`，在同一台 i7-14650HX 上用 Moon 0.1.20261218 JS Release 重编基线和开发版。每个负载的输入、精度参考及进程测量方法沿用 [P3.2](../peers/README.md) 和 [P3.2.1](../tuning/README.md)。不混用历史计时。

## 读写与内存

- Windows Node 26.13.1，按六种进程次序各跑两轮，每轮从百万 Pareto 摘要开始，追加 32768 条。每 1、8、64 条查询一次 P99 的配对吞吐量相对 P3.2.1 为 1.680、1.203、1.095 倍。相对 Mooncakes 0.1.0 为 1.860、1.079、1.024 倍。最后一组重采样区间覆盖 1，不能确认相对发布版有稳定优势。每个版本的吞吐量中位数与逐轮配对倍数使用不同的汇总顺序。
- WSL Ubuntu、Node 22.23.5，百万条 ASCII 键，两种分布各三个种子各两次。CMS 和 HLL 写入配对中位数分别为上一版的 1.225 和 1.891 倍。另起进程轮换复测四个项目，使用相同 2048 × 4 CMS 和 4096 桶，三种子两分布共 48 个进程。本库 HLL 写入在此轮最快，CMS 仍低于 Frequency 和 Kit。不能从这些数据推断 Unicode 和其他后端的速度。
- 6 对留存进程每次保留 64 个各含一万条输入的分位数摘要。单摘要留存中位数 8715 → 8749 B，区间覆盖持平。分位数单独读写和峰值 RSS 也没有明显变化。

## 实现复核

1. 排序与压缩。仅当新增数量不超过旧前缀一半时尝试增量排序，存在相同均值时仍用原排序。成功归并意味着没有重复均值，可省去重复值扫描。候选跨过尾部质量上限时直接拒绝，只有可能通过时才计算 K1 的三角函数。两个上限的数值公式保持原样。
2. 哈希。新增 `hash_string_words` 返回低、高两个 UInt32，JS 避免先拼成 BigInt 再拆开。CMS 仅对新版二次幂宽度使用掩码，旧版双哈希和其他宽度仍走完整取模。HLL 取高字的前 p 位作下标，剩余高字全零时继续数低字的前导零，低字也为零时秩为 65−p。测试对照 UTF-8 字节路径，涵盖 4096 个种子、全部 13 种精度及 1、31、32、2048 四种宽度。
3. 质心和快照。点质量仍只在内存中以正权重的符号表示，序列化分别写正权重与标志。没有变更协议。JS 与 Native 的 18 个方向用例保持预期，0.1.0 仍拒绝 v4。加权流 6567 个节点核对序列化字节、跨版本恢复、P99、CDF。675 行分位数和 CDF 记录与历史参考一致，压力测试输出与 P3.2.1 相同。每对百万级运行还比较查询输出、序列化字节与同版恢复结果。

## 复现

在仓库根目录使用包含基线的完整 Git 历史，按 [P3.2](../peers/README.md) 准备注册表缓存及 Linux 工具链，设置 MOON_HOME。命令会覆盖本目录的对应 CSV。Linux 依次执行以下命令。

```bash
work=$(mktemp -d)
python3 -B experiments/peers/tune.py "$work" peers --followup
python3 -B experiments/peers/tune.py "$work" wire --followup
python3 -B experiments/peers/tune.py "$work" keys --followup
```

Windows PowerShell 使用独立工作目录，最后一行可单独复核已有数据。

```powershell
python -B experiments/peers/tune.py _build/p322 release --followup
python -B experiments/peers/tune.py _build/p322 accuracy --followup
python -B experiments/tuning/report.py --followup
```
