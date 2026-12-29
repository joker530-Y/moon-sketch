# Mooncakes 发布核对单

## 0.2.0 · 2026-12-29 08:25:23 UTC

[Mooncakes](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [发布提交 fd1318f](https://github.com/joker530-Y/moon-sketch/tree/fd1318fda8b6e6c06c0f1143312c55723a2d0669) · [发布前 CI](https://github.com/joker530-Y/moon-sketch/actions/runs/52481191076) · [发布前 0.1.0 兼容验证](https://github.com/joker530-Y/moon-sketch/actions/runs/52481191096)

已正式发布 `joker530-Y/moon-sketch@0.2.0`，许可证 Apache-2.0。发布前两套工作流共八个任务全部通过。注册表索引、Windows 与 WSL 下载归档、发布前候选包的 SHA-256 一致。

```text
5106a3218206ae11274d714ab57dd2f7b03e84d9ade4c7ed2fadc376011b1f0d
```

### 发布后从公共源复核

- Windows 与 WSL Ubuntu 分别下载 0.2.0，Wasm、Wasm-GC、JS 和 Native 在工作区外通过 `moon add` 安装。逐文件核对归档与安装内容，执行包内和仓库中的双语示例，检查七个公开包接口。对公共源 ZIP 解压后，各后端独立运行 130 项测试，全部通过。
- JS 回环网关收到 200 个请求，20 个 5xx，最热路径 `/catalog` 估计 160 次，访客估计 40.20。回放四条 JSONL，拒绝 0 条，P95 为 301 ms，P99 为 308.2 ms。两种测试使用不同输入。
- 0.1.0 读者会拒绝新压缩摘要 v4。新版本已复核 v3 只读字节及 1024 条事件的旧版回滚路径。[部署与回滚说明](MIGRATION.md)
- 使用当前仓库的 `python3 -B tools/check_consumer.py --registry --target js` 验证公共源。发布后仓库更新了 README 和验证脚本，重新打包不能替代公共归档。若要逐字节对照下载包，请使用发布提交并保持原始换行符。

## 0.2.0 发布前检查

以下保留发布前的验收结果。正式发布时未修改候选包。

| 检查项 | 本地结果 |
|---|---|
| Windows 候选包 | `joker530-Y-moon-sketch-0.2.0.zip`，81,929 字节，72 个文件，SHA-256 为 `5106a3218206ae11274d714ab57dd2f7b03e84d9ade4c7ed2fadc376011b1f0d` |
| 归档范围 | 模块、许可证、双语 README、根包与六个子包。Windows 重复打包摘要相同。WSL Ubuntu 重新打包的 ZIP 摘要不同，解压后 72 个文件的 SHA-256 均相同。注册表实际归档已与 Windows 候选包逐字节比对 |
| 四后端 | Moon 0.1.20261218。Wasm、Wasm-GC、JS 及 WSL Native 均完成源码检查、构建、测试、Demo 和基准。对同一份 Windows ZIP 独立解压，各后端再通过 130 项测试和外部示例 |
| 兼容 | 七包 API 对照已发布接口。JS 与 Native 的 18 个跨版本及后端快照用例符合预期，包括旧版拒绝 v4。用 0.1.0 实际回放 1024 条事件，旧版快照字节及 P99 一致。参见[回滚方案](MIGRATION.md) |
| 外部使用 | 0.2.0 ZIP 与公共源 0.1.0 分开验证。两者均通过四后端消费和 JS 的 200 次 HTTP 请求。候选版 JSONL 回放接受 4 条，P99 为 308.2 ms |
| 注册表 | `moon publish --dry-run` 返回 202，未创建版本。此记录不能作为 0.2.0 公共源安装证明 |

在同一份完整克隆中复核，使用 Bash 和 Python 3.10+。已有 ZIP 时跳过打包，将 archive 指向待验收文件。逐字节对照要求源码工作区的换行符与打包时一致。

```bash
set -e
moon package
archive=_build/publish/joker530-Y-moon-sketch-0.2.0.zip
python3 -B tools/check_consumer.py --api-only
for target in wasm wasm-gc js native; do
  python3 -B tools/check_consumer.py --archive "$archive" --target "$target"
  python3 -B tools/check_consumer.py --registry --target "$target"
done
python3 -B tools/check_migration.py
python3 -B tools/check_consumer.py --archive "$archive" --stdin < examples/gateway/sample.jsonl
```

## 已发布的 0.1.0

[joker530-Y/moon-sketch@0.1.0](https://mooncakes.io/docs/joker530-Y/moon-sketch) 已于 2026-12-28 16:03 UTC 公开发布，采用 Apache-2.0。对应[源码提交 446ff95](https://github.com/joker530-Y/moon-sketch/commit/446ff958e45dcdac2b815098cff049831331852e) 和[发布前 CI](https://github.com/joker530-Y/moon-sketch/actions/runs/52291796547)。该版本无需再次发布。

公共注册表安装后，四个后端均运行了独立消费示例，Native 使用 WSL Ubuntu。JS 网关测试在本地发起 200 次请求，统计到 20 次 5xx 和 160 次 /catalog。另验证了四行 JSONL 样例的回放。下列流程供后续版本复用，届时需替换版本号。

以下步骤由维护者按顺序进行。发布前核对 [MoonBit 命令说明](https://docs.moonbitlang.com/en/latest/toolchain/moon/commands.html) 与 [模块配置](https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html)。

## 预检

1. 核实当前提交对应的 GitHub CI 通过，工作区干净。核对 moon.mod 与 moon_sketch.mbt 的候选版本。发布前同步两个 README 的版本标识、安装命令、示例依赖和发布状态，以及 examples/gateway/moon.mod。检查最终 ZIP 内原文，禁止打包后替换版本。tools/check_consumer.py 的 VERSION 和 SHA256 继续锁定上一公开版，公共源任务同时运行旧包自带示例和仓库示例。只在受信任的开发环境执行登录，令牌不进入仓库或 CI 日志。
2. 执行 `moon whoami`，未登录时使用 `moon login`。核实当前账号有目标命名空间的发布权限。检查 `moon view joker530-Y/moon-sketch --versions` 是否已有相同版本。首次发布时查不到模块是可能的，不能据此认定命名空间可用。
3. 执行 `moon fmt --check`、`moon info` 和 `git diff --exit-code`。在四后端分别运行 `moon check --deny-warn`、构建、测试和消费验证。可按 CI 中的命令逐项执行。
4. 运行 `moon package --list` 和 `python3 tools/check_consumer.py`。ZIP 仅包含六个子包和根包的源码、测试、接口文件、模块及包配置、中英文说明和 LICENSE。任何额外数据、凭据、外部项目资料或缺失的许可文件均需在发布前处理。
5. 运行 `moon publish --dry-run` 检查注册表权限。核实 Apache-2.0 许可声明、版权信息和本次提交涉及的第三方材料来源。如果引入新依赖或第三方代码，另行核对其许可及署名要求。
6. 记录候选提交、版本、包清单和预检结果。取得维护者对正式公开发布的明确确认后，在该提交执行 `moon publish`。本仓库的 CI 和验证脚本不会自动发布。

## 后续版本发布后复核

核对 [来源清单](REFERENCES.md) 和注册表索引的模块、版本、许可及未撤回状态。将下载 ZIP 的 SHA-256 与索引 checksum 比对，保留该值及发布提交。更新 tools/check_consumer.py 的 VERSION 和 SHA256，再运行以下验证。在新归档通过验证前保留历史 API 基线。不要为消除校验失败而直接替换摘要。

0.1.0 公共归档 SHA-256 为 `e6161d6c4c94d12078f509cc0146df26162fe875c91b0fdfd5740a9c34b1f396`。本地重新打包的开发版即使文件名相同也不能作为发布物。

```bash
moon view joker530-Y/moon-sketch@0.2.0
python3 tools/check_consumer.py --registry
python3 tools/check_consumer.py --registry --target wasm
python3 tools/check_consumer.py --registry --target wasm-gc
python3 tools/check_consumer.py --registry --target native
```

确认四后端都成功运行发布归档自带的双语示例和仓库示例，再记录发布地址与实测结果。如果索引尚未更新，先核对服务端结果，避免再次发布同一版本。

## 从 0.1.0 迁移到 0.2.0

升级 t-digest 读取方后再升级写入方。旧版 MTDG v1/v2 读取策略、P2.2.1 的显式插值选项和 0.2.0 的 v4 写入规则见 [README](README.md#更新语义与快照兼容性)。CMS 紧凑计数器沿用完整计数快照，恢复时可再次选择紧凑布局。
