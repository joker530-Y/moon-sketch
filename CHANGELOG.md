# 变更记录

## 0.2.0 · 2026-12-29 UTC

[Mooncakes](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [发布源码](https://github.com/joker530-Y/moon-sketch/tree/fd1318fda8b6e6c06c0f1143312c55723a2d0669) · [发布验证](RELEASE.md) · [自 0.1.0 以来的提交](https://github.com/joker530-Y/moon-sketch/compare/446ff95...fd1318f)

- 修复接近 Double 上限的权重在排序后累加溢出导致快照无法恢复的问题，保留原始格式。新增[混合版本切换与回滚演练](MIGRATION.md)。
- 发布 ZIP 核验模块、运行时和双语示例版本。公共源验证分别执行归档与仓库示例，增加七包接口兼容检查和[独立进程复测](experiments/isolated/README.md)。

- t-digest 修正极小权重下溢、双峰远端跳变、离散高频值和降序流问题。压缩摘要新写入 MTDG v4。0.1.0 无法读取 v4，先升级所有读取方。历史 v1/v2 的插值选择和 v3 兼容方式见 [README](README.md#更新语义与快照兼容性)。
- JS 优化 ASCII 哈希、CMS 和 HLL 写入。t-digest 改进增量排序、质心存储与混合读写。参见[配对实测与限制](experiments/followup/README.md)。
- 增加[同生态比较](experiments/peers/README.md)、[贡献指南](CONTRIBUTING.md)、[许可来源](REFERENCES.md)和独立的公共源消费工作流。新增 `@hash.hash_string_words`，依次返回低位和高位 UInt32。复现实验时请记录 Git 提交。

## 0.1.0 · 2026-12-28 UTC

[Mooncakes](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [发布源码](https://github.com/joker530-Y/moon-sketch/tree/446ff958e45dcdac2b815098cff049831331852e) · [发布记录](RELEASE.md)

- 首次发布 Bloom、Cuckoo、HyperLogLog、Count-Min Sketch、t-digest 与公共哈希包，提供二进制和 JSON 快照。压缩 t-digest 使用 MTDG v3。
- 仓库提供四后端示例、基准和独立 HTTP 网关。
