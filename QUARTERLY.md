# moon-sketch · 十二月新项目验收与季度评审索引

[赛事官网](https://moonbitlang.github.io/Hackathon2026/) · [赛事章程](https://bxup9uklfcb.feishu.cn/wiki/Dx4Bwd6D1i3GfHkajQCcF7SznEd) · [公开版本](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [开发记录](CHANGELOG.md)

2026-12-29 按章程 §5.1 整理自查。§4.3 标有“8，9，10”，下文借用其四个维度整理证据，十二月评选办法以赛事方更新为准。本页不代表验收结论。

**应用问题**　一个网关窗口内要统计访客、热门路由和延迟尾部。保存每条请求再排序会随流量增长。示例逐条更新 HLL、CMS 和 t-digest，保留精确请求数和错误数作为对照。成员过滤可单独用于去重预筛和可删除集合，涉及精确判断时仍要向权威数据源核实。

## 三分钟复核

| 时间 | 复核动作 | 可以判断什么 |
|---|---|---|
| 0–45 秒 | [逐条加入请求](https://joker530-y.github.io/moon-sketch/#gateway)，再回放全部 | 窗口同时更新访客、频次和延迟，四条只是交互样例 |
| 45–90 秒 | [现场重算 P90](https://joker530-y.github.io/moon-sketch/#p90)，对照两峰位置 | 旧估计落在无样本区间。耗时含加载，不能当作性能基准 |
| 90–135 秒 | 查看[公开行程回放](experiments/taxi/README.md)与[原始汇总](experiments/taxi/result.json) | 2,932,959 条有效行程，合并 P99 低 2.67 秒。有限路线域下精确计数表也有优势 |
| 135–180 秒 | 对照[四库选型](experiments/peers/selection.md)、[隔离复测](experiments/isolated/README.md)和[迁移表](MIGRATION.md) | 选择依据、测量条件和升级风险 |

[本地演示构建](site/README.md)会校验两个公开包。在线页面跟随 Pages 部署进度，复现当前检出版本请在本地运行。文档更新后的本地 ZIP 和已发布归档的 README 会不同，历史归档校验值以发布记录为准。

## 十二月交付结果

[0.2.0 发布源码](https://github.com/joker530-Y/moon-sketch/tree/fd1318fda8b6e6c06c0f1143312c55723a2d0669) 已于 2026-12-29 在 Mooncakes 公开发布。可在已有模块运行 `moon add joker530-Y/moon-sketch@0.2.0`。下载包与候选包逐字节一致，解压后四后端各通过 130 项测试。独立使用方通过公开 API 运行示例及网关。[发布证据与校验值](RELEASE.md) · [版本变化](CHANGELOG.md) · [迁移限制](MIGRATION.md)

## [在线体验 · 无需安装](https://joker530-y.github.io/moon-sketch/)

1. [网关回放](https://joker530-y.github.io/moon-sketch/#gateway)　从第一条开始点击「加入下一条」，也可清空后从头回放。观察耗时恰好 250 ms 的请求不计入慢请求，最终 P99 为 308.2 ms。
2. [百万条双峰对照](https://joker530-y.github.io/moon-sketch/#p90)　点击「现场重算两版 P90」，两个发布版本分别处理同一百万条样本。该压力样本的精确 P90 为 10.8999991，0.1.0 估计为 465.26987，0.2.0 估计为 10.89978。
3. [性能与限制](https://joker530-y.github.io/moon-sketch/#performance)　查看 324 个独立进程的历史测量结果，区分浏览器实算与已归档的吞吐量实验。

## 最短复核路径

在克隆的仓库根目录运行，环境见[贡献指南](CONTRIBUTING.md)。先验证公开包，再验证当前源码。请使用更新后的 main 运行公共源验证。发布提交中的验证脚本保留发布前的 0.1.0 基线。

```bash
git rev-parse HEAD
moon version --all
moon view joker530-Y/moon-sketch@0.2.0
python3 -B tools/check_consumer.py --registry --target js
python3 -B tools/check_consumer.py --registry --stdin < examples/gateway/sample.jsonl
moon run cmd/demo --target wasm
moon test --target wasm
python3 -B tools/check_consumer.py --target js
```

消费检查应匹配双语 README 的确定性输出。JSONL 回放的四条记录中有一次 5xx 和一次超过 250 ms。默认网关测试另发 200 个回环 HTTP 请求，预期 20 个 5xx、约 40 名访客、约 160 次 /catalog。延迟随运行环境变化。[回放格式与样例](examples/gateway/README.md) 可用于接入脱敏事件。这里验证的是模拟流量和集成路径，尚无第三方生产采用证据。

## 申报目标与可核对结果

- 六个子包已实现。四后端各 130 项测试，超过原定 60 项目标。过滤器核心用例覆盖 Bloom 已插入项、Cuckoo 删除和满表回滚，CMS 验证无低估条件，四类可合并结构各有分片测试。
- Wasm Demo 处理双分片共 20,000 条事件。精确用户数 4500，HLL 估计 4379.7。最热路径实际与估计次数均为 4600。Bloom 对 5000 个未插入项误报 23 次，Cuckoo 撤销 250 个会话后剩余 750 个。延迟 P99 精确值 99.88，估计 99.99。
- 运行 `moon run cmd/bench --target wasm --release` 获取精度与逻辑存储对照。运行时留存与峰值的口径见[实验方法](experiments/peers/README.md)。演示值依赖固定输入，不能当作其他分布的保证。

## §5.1 新项目逐项核对

| 核对项 | 可检查的证据 |
|---|---|
| MoonBit 主体 | [模块清单](moon.mod)、[根包](moon.pkg)、[子包 API](README.md#api-速查)。Node.js 承担示例 HTTP I/O，Python 负责实验复核与消费检查 |
| 公开仓库及提交 | [main 历史](https://github.com/joker530-Y/moon-sketch/commits/main/) 和[首发后增量](https://github.com/joker530-Y/moon-sketch/compare/446ff95...fd1318f) |
| 结构及功能 | [哈希](hash/)、[Bloom](bloom/)、[Cuckoo](cuckoo/)、[HLL](hll/)、[CMS](cms/)、[分位数](tdigest/) 各有接口与实现。除 Cuckoo 外四种结构可合并 |
| 安装与使用 | [中文示例](README.md#在自己的项目中使用)和[英文示例](README.en.md)提取到新模块编译执行 |
| 持续集成 | [fd1318f 的远端记录](https://github.com/joker530-Y/moon-sketch/actions/runs/52481191076) 覆盖四后端检查、构建、测试、演示、基准及 ZIP 消费。[发布前兼容验证](https://github.com/joker530-Y/moon-sketch/actions/runs/52481191096)覆盖 0.1.0 和 JS 回滚演练。[公共源工作流](https://github.com/joker530-Y/moon-sketch/actions/workflows/registry.yml)已切换到 0.2.0 |
| 可运行示例 | [双分片 Demo](cmd/demo/) 与 [HTTP 网关](examples/gateway/) |
| 核心测试 | 上述提交每后端 130 项通过。见[参数边界](bounds_test.mbt)、[二进制](snapshot_test.mbt)、[JSON](json_test.mbt)和各子包测试 |
| Mooncakes | [0.2.0 发布记录与归档摘要](RELEASE.md)，保留首发 0.1.0 的来源与回滚说明 |
| 开源合规 | [Apache-2.0](LICENSE)、[算法与外部材料来源](REFERENCES.md)、[归档校验](tools/check_consumer.py) |

## 季度评审证据与局限

**工程深度**　五种结构统一提供二进制与 JSON 往返。MCMS v1 沿用原行哈希，不能与 v2 合并。历史 MTDG v1/v2 依赖来源选择插值方式。0.2.0 读取 v3，新压缩摘要写 v4，0.1.0 会拒绝 v4。应先升级读取方。[迁移说明](README.md#更新语义与快照兼容性)和[兼容复核](experiments/followup/README.md)覆盖读写方向及加权流。

**技术攻关**　[极小权重、双峰与重复值](experiments/robust/results.md)解释插值策略变化。[配对实测](experiments/followup/tables.md)中，Windows JS 百万条 Pareto 初始摘要一写一查相对 0.1.0 的中位倍数为 1.860×。64 写一查为 1.024×，95% 重采样区间 0.982–1.435，未证明有稳定提升。单摘要留存也未证实较 P3.2.1 改善。

**生态增量与 §4.1**　[三个现有项目](experiments/peers/README.md)在去重、频次和分位数上均有重叠。单项需求可以直接采用已有实现。本库将两类成员过滤、可合并统计和历史快照恢复放在同一套四后端 API 下，网关只需一个库依赖。跨包协议与历史迁移需要一起验证，这是独立维护这组接口的理由。通用测试输入和评测方法可供其他项目复用。未将对照实验算作上游贡献。

同轮百万 ASCII 键 JS 写入中，本库 HLL 为 8.617 百万次/秒，CMS 为 2.222，后者低于 Frequency 的 4.130 与 Kit 的 5.686。[原始数据](experiments/followup/keys.csv)仅支持对应参数和平台的比较。后续优先复核非 ASCII 键及 CMS 写入瓶颈。

**隔离复核**　[隔离实验](experiments/isolated/README.md)把三种频率拆到独立进程，324 个进程的查询和与逻辑载荷均匹配历史数据。相对 0.1.0 的一写一查 36 轮均胜，配对中位数为 1.943×。性能结论优先采用这组结果，上述共享进程数据仅作开发记录。另有[真实 0.1.0 回滚演练](MIGRATION.md)及[接口检查](CONTRIBUTING.md#接口与迁移复核)。

**可复查的回归案例**　权重接近 Double 上限时，按值排序后重新求和可能把有限总量舍入为无穷大，导致合法快照无法恢复。[先提交反例](https://github.com/joker530-Y/moon-sketch/commit/58672b5)，再[修复校验](https://github.com/joker530-Y/moon-sketch/commit/6c3c680)。校验时对接近上限的总量和各项同时减半，不改变写入值。[回归测试](tdigest/large_weight_test.mbt)覆盖六种排列、直接写入与合并、二进制与 JSON 恢复。可在仓库根目录运行 `moon test tdigest --target js --filter "*sorted weights*"`。

**开发与验证**　项目使用 AI 辅助代码、测试、文档和结果整理。复核依据包括[独立 Python 参考计算](experiments/verify.py)、[同生态方法与参数](experiments/peers/README.md)、[复测命令](experiments/followup/README.md)与原始 CSV。评测由项目方执行，独立性指参考实现和隔离进程。复跑完整实验会改写结果文件，建议使用独立克隆。
