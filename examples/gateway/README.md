# HTTP 网关窗口统计

这个独立模块通过公开 API 使用 moon-sketch。Node.js 负责本地 HTTP 和逐行 JSON 输入，[MoonBit](main.mbt) 维护一段时间内的访问人数、热门路由、延迟分位数与错误计数。示例无需外部服务，也不读取系统访问日志。

## 运行

从仓库根目录运行。需要 MoonBit、Python 3.10+ 和 Node.js 22.7+。Windows 可以将 python3 换成 python。

```bash
python3 tools/check_consumer.py
python3 tools/check_consumer.py --stdin < examples/gateway/sample.jsonl
```

PowerShell 回放示例文件：

```powershell
Get-Content examples/gateway/sample.jsonl | python tools/check_consumer.py --stdin
```

网关模块依赖 0.2.0。上架前使用默认命令即可验证本地 ZIP，无需先从公共源下载候选包。加上 `--registry` 会从公共源安装固定版本，校验归档和安装文件后运行相同测试。也可与 `--stdin` 组合。

默认模式从本地 ZIP 构建消费项目，在 127.0.0.1 的临时端口启动服务，发起 200 次真实 HTTP 请求，然后关闭服务。请求内容与响应状态由示例生成，延迟取自服务端收到请求至响应 finish 事件的实测时间，不包含客户端完整往返时间。预期 20 次 5xx、约 40 名访客，/catalog 约 160 次。测试也覆盖空窗口、无效输入及恰好 250 毫秒的边界。

## 接入业务日志

每行一个 JSON 对象，输入结束时输出一个窗口的汇总 JSON。持续运行的服务可以按分钟调用 new_window() 创建不同窗口，对每个已完成请求调用 observe，窗口结束后调用 report 并释放旧窗口。不要把不同窗口的 P99 直接平均。

| 字段 | 输入约定 |
|---|---|
| route | 预先归一化的路由模板，例如 /orders/:id。以 / 开头，后接 1–80 个英文字母、下划线、冒号、斜杠或连字符 |
| visitor | 同一窗口内稳定的匿名代号，长度为 1–128 个 UTF-16 代码单元 |
| status | 100–599 之间的整数 |
| ms | 非负有限毫秒数 |

请在日志源去掉身份信息、原始 URL、查询参数和请求头。输入校验不负责匿名化。输出包含路由标签，不包含 visitor。将不可信输入接入服务前，应在上游限制单行大小和路由取值。

- requests、serverErrors、over250ms 分别精确累计有效请求、5xx 和严格超过 250 ms 的请求。建议每个窗口小于 2^53 个事件以保证 JSON 数值的整数精度。
- rejected 单独记录格式错误或字段无效的行。空窗口只输出 requests 和 rejected。
- estimatedVisitors 使用 HLL，topRoutes 使用紧凑 CMS 和三个热点候选，p95Ms、p99Ms 使用 t-digest。估计值存在误差，接近阈值时优先用直接统计的超时数进行告警。
- [样例数据](sample.jsonl)包含 4 个请求，1 个 5xx，1 个超过 250 ms。标准输出只写汇总，构建信息写入标准错误。

## 使用已发布的 0.1.0

以下命令在独立临时项目里运行 `moon add joker530-Y/moon-sketch@0.1.0`，不创建本地工作区。每次运行都会访问 Mooncakes 刷新索引，已缓存的发布包可以复用。

```bash
python3 tools/check_consumer.py --registry
python3 tools/check_consumer.py --registry --stdin < examples/gateway/sample.jsonl
```

```powershell
Get-Content examples/gateway/sample.jsonl | python tools/check_consumer.py --registry --stdin
```

实测样例回放得到 4 个有效请求、1 个 5xx、1 个超过 250 ms、0 个拒绝，P95 为 301 ms，P99 为 308.2 ms。本地 HTTP 测试的响应时间随环境变化。
