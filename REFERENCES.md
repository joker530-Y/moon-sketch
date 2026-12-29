# 许可与来源

本项目采用 [Apache-2.0](LICENSE)。[moon.mod](moon.mod) 声明模块名、仓库和许可证。库只依赖 MoonBit 标准库。[打包规则](.moonignore) 和[逐文件检查](tools/check_consumer.py) 限定分发内容，包含项目许可证、双语说明、根包和六个子包。检查会按 LF 归一化后核对许可证摘要，不能替代来源审查。

## 算法背景与本库实现

下表用于追溯算法思想。论文、标准与第三方实现各自保留原有权利。引用文献不授予复制代码、图表或测试向量的许可。

| 实现 | 参考资料 | 本库实现与边界 |
|---|---|---|
| [hash](hash/) | [FNV-1a](https://www.rfc-editor.org/rfc/rfc9923.html)、[Steele 等的可拆分伪随机数生成器](https://gee.cs.oswego.edu/dl/papers/oopsla14.pdf) | 确定性混合，JS 分字运算对照字节路径。仅用于统计 |
| [bloom](bloom/) | [Bloom](https://doi.org/10.1145/362686.362692)、[Kirsch 与 Mitzenmacher](https://doi.org/10.1002/rsa.20208) | 双哈希生成探测位置，小容量误报率另行实测 |
| [cuckoo](cuckoo/) | [Fan 等的 Cuckoo Filter](https://www.usenix.org/publications/login/august-2013-volume-38-number-4/cuckoo-filter-better-bloom) | 指纹桶和满表回滚，只删除已知插入的项 |
| [hll](hll/) | [Flajolet 等的 HyperLogLog](https://algo.inria.fr/flajolet/Publications/FlFuGaMe07.pdf) | 寄存器逐位取最大值合并，小基数使用空桶修正 |
| [cms](cms/) | [Cormode 与 Muthukrishnan 的 Count-Min Sketch](https://www.researchwithrutgers.org/en/publications/an-improved-data-stream-summary-the-count-min-sketch-and-its-appl-2/) | 有版本的行哈希，紧凑计数器另存溢出项 |
| [tdigest](tdigest/) | [Dunning 与 Ertl 的 t-digest](https://arxiv.org/abs/1902.04023) | 离散频次、点质量标记和间隙插值属于本库策略，快照为本库格式 |

## 仓库与分发边界

- [横向评测](experiments/peers/README.md) 使用 moon-frequency-sketch 0.2.0、moon-distinct-sketch 0.2.1、moon-sketch-kit 0.1.0。三者发布元数据均声明 Apache-2.0。[构建脚本](experiments/peers/build.py) 固定版本和归档校验值。仅用于实验，库不依赖这些包。请勿提交缓存或解压后的副本。
- Python、Node.js、GitHub Actions 和系统编译器用于验证。实验脚本、测量数据、网关与演示不随库 ZIP 分发。网关样例使用模拟数据，请勿提交生产日志。
- 引入外部材料时在本页登记来源链接、版本或提交、涉及文件、许可、修改范围和保留声明。核实再分发权限，按适用条款保留版权、许可证和 NOTICE，标明修改。若分发清单变化，同步更新打包规则及校验脚本并实际检查 ZIP。来源或权限未明确时先暂停合入该材料。
