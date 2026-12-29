# 参与 moon-sketch

欢迎提交可复现的问题、测试、算法改进和使用示例。请先搜索已有 issue。涉及公共 API、快照格式或新增依赖时，先说明使用场景和兼容方案。小修复可直接提交 PR。

## 从源码验证

使用 Git 克隆完整仓库。已验证的工具包括 MoonBit 0.1.20261218、Python 3.10+ 和 Node.js 22.7+。Native 需要系统 C 编译器，Windows 可在 WSL Ubuntu 中运行。公共包消费无需发布账号。下列命令在仓库根目录用 Bash 执行。

```bash
moon version --all
moon fmt --check
moon info
git diff -- '*.mbti'
python3 -B tools/test_consumer.py
python3 -B tools/check_consumer.py --api-only
for target in wasm wasm-gc js native; do
  moon check --deny-warn --target "$target" || exit 1
  moon build --target "$target" || exit 1
  moon test --target "$target" || exit 1
  python3 -B tools/check_consumer.py --target "$target" || exit 1
done
```

用 `moon fmt` 修正格式。检查 `moon info` 生成的所有接口变化并提交相关 `pkg.generated.mbti`，不要手改生成文件。ZIP 校验用 Git 跟踪清单，新增库文件先用 `git add` 暂存。完整步骤见 [CI](.github/workflows/ci.yml)，包括 Demo、基准和 JS 独立复核。

## 两种消费检查

- 默认从源码打包，在临时工作区验证 README 和 ZIP 字节。失败时先核对接口、打包清单和双语示例。
- [公共源任务](.github/workflows/registry.yml) 在 main 推送、每周一 03:17 UTC 或手动触发。用 `python3 -B tools/check_consumer.py --registry --target js` 复现，可更换后端。它刷新公共索引，在工作区外安装固定版本，按 `MOON_HOME`（默认 `$HOME/.moon`）下的缓存归档核验摘要和安装内容。JS 还运行 [HTTP 网关](examples/gateway/README.md)。该任务只读，无发布步骤。
- 公共源失败时记录工具版本、后端及失败步骤。区分网络或索引失败、工具链缓存路径变化、校验值异常和示例输出差异。不要用工作区替换公共依赖来消除报错。

## 接口与迁移复核

完整克隆中先运行 `moon info`。离线 `--api-only` 对照 0.1.0 发布提交，公共源任务对照已校验的归档接口。允许新增声明，删除或更改已有签名、派生或错误变体会失败。当前按生成的声明文本检查，工具链更改排版时需人工复核，无法证明行为兼容。JS 另运行 `python3 -B tools/check_migration.py`，见[回滚演练](MIGRATION.md)。用 `python3 -B experiments/isolated/report.py` 复核混合读写实验。

## 提交前

1. 修复缺陷先给出能失败的最小测试，记录输入、种子、参数、期望与实际结果。使用匿名或合成数据，去除账号、令牌和本机路径。
2. 涉及快照时覆盖二进制与 JSON、历史读取、只读往返、继续写入、非法输入和旧读者行为。策略变化需说明迁移次序。涉及性能时提供基线提交、运行环境、样本分布、配对结果和误差复核，区分逻辑载荷、留存内存和峰值 RSS。
3. 同步中英文说明及[变更记录](CHANGELOG.md)。按[来源清单](REFERENCES.md)说明外部材料，确认贡献可按 Apache-2.0 分发。说明 AI 辅助范围及验证方式。
4. 按目的拆分提交，例如 `test(tdigest): cover legacy weighted snapshots`。PR 写清动机、改动、复现命令、实测结果、未验证项与兼容风险。发布由维护者按[核对单](RELEASE.md)单独确认。
