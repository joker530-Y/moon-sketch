# moon-sketch

**[在线体验 moon-sketch](https://joker530-y.github.io/moon-sketch/)**　·　[逐条回放网关请求](https://joker530-y.github.io/moon-sketch/#gateway)　·　[实算两版百万条 P90](https://joker530-y.github.io/moon-sketch/#p90)

无需安装，直接在浏览器中运行。用左右方向键或页面底部按钮翻页。

[季度验收](https://github.com/joker530-Y/moon-sketch/blob/main/QUARTERLY.md) · [贡献指南](https://github.com/joker530-Y/moon-sketch/blob/main/CONTRIBUTING.md) · [变更记录](https://github.com/joker530-Y/moon-sketch/blob/main/CHANGELOG.md) · [许可与来源](https://github.com/joker530-Y/moon-sketch/blob/main/REFERENCES.md) · [公共源验证](https://github.com/joker530-Y/moon-sketch/blob/main/.github/workflows/registry.yml)

[Mooncakes 0.2.0](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [English](./README.en.md) · [API 速查](#api-速查) · [精度与存储基准](#精度与存储基准) · [Apache-2.0](./LICENSE)

[![CI](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml/badge.svg)](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml)

**纯 MoonBit 概率数据结构与流式统计算法库**  
*Pure MoonBit Probabilistic Data Structures & Streaming Analytics Library*

`moon-sketch` 是一个零外部依赖、四后端（Native / Wasm / Wasm-GC / JS）通用的纯 MoonBit 概率数据结构库，提供成员判定、基数、频次和尾延迟估计，统一二进制与 JSON 快照接口。

---

## 安装

**0.2.0 已发布到 Mooncakes。** 可直接安装，无需克隆仓库。若要修改库或复现实验，请参阅[本地源码接入](#从本地源码接入)。[发布记录与归档校验](https://github.com/joker530-Y/moon-sketch/blob/main/RELEASE.md)

**升级提示**　0.2.0 新写入的压缩 t-digest 快照为 v4，0.1.0 无法读取。请先升级所有读取方。同时读写的服务请按[切换与回滚指南](https://github.com/joker530-Y/moon-sketch/blob/main/MIGRATION.md)保留旧快照与事件偏移。

在已有 MoonBit 模块中执行以下命令，保留用户名末尾的大写 `Y`。

```bash
moon add joker530-Y/moon-sketch@0.2.0
```

在使用方的 `moon.pkg` 中按需导入子包，例如 `"joker530-Y/moon-sketch/tdigest"`。安装命令在 `moon.mod` 中登记依赖，子包路径不带版本号。见[完整消费示例](#在自己的项目中使用)。

## 设计目标与生态价值

在日志分析、实时监控、数据库查询优化、网络流量统计以及 AI 推理延迟监控（如 P95 / P99）等场景中，精确统计往往需要线性增长的内存开销。这些结构用位图、计数器、寄存器或压缩后的质心代替原始数据，空间开销取决于参数和数据分布。

- **零外部依赖**：纯 MoonBit 实现，不绑定特定平台或运行时，支持 Native / Wasm / JS 多后端。
- **确定性哈希基础设施**：内置 `fnv1a64`、`splitmix64`、`hash_bytes` / `hash_string` / `hash_u64` 与 Kirsch-Mitzenmacher 双哈希（`hash_pair`），保证跨平台行为一致。
- **统一分布式合并与序列化**：Bloom、HLL、CMS 和 t-digest 支持 `merge`。五种结构均支持带魔数与版本校验的紧凑小端二进制快照（`to_bytes` / `from_bytes`）和 JSON 快照（`to_json` / `from_json`）。
- **严谨的工程验证**：所有代码通过 `moon check --deny-warn`（0 警告），并配套数学不变量、误差界、分布式合并等价性与序列化往返测试。

---

## 模块状态

| 包 | 数据结构 | 核心特性 | 状态 |
| :--- | :--- | :--- | :--- |
| `hash` | 哈希与编解码 | `fnv1a64`、`splitmix64`、seeded hash、`hash_pair`、小端 `u32`/`u64`/`f64` 与魔数头校验 | **已完成** |
| `bloom` | `BloomFilter` | 按 `(n, p)` 自动计算最优 `m`/`k`、零漏报、`merge`、二进制序列化与误差界估算 | **已完成** |
| `cuckoo` | `CuckooFilter` | 4-slot 桶、非零 16-bit 指纹、kick-out 重定位（满表回滚不丢数据）、`delete`、二进制序列化 | **已完成** |
| `hll` | `HyperLogLog` | `p ∈ [4, 16]`、小基数 Linear Counting 修正、多节点 `merge`、二进制序列化 | **已完成** |
| `cms` | `CountMinSketch` / `HeavyHitter` | `(ε, δ)` 参数化、标准更新与保守更新（Conservative Update）、`merge`、序列化与 Top-K 热点追踪 | **已完成** |
| `tdigest` | `TDigest` | 面向延迟监控长尾分布的高精度流式分位数估算（P50 / P90 / P99 / P99.9） | **已完成** |

---

## 快速开始

以下命令在 MoonBit `0.1.20261218` 上验证过。从源码运行不需要 Mooncakes 账号。

```bash
git clone https://github.com/joker530-Y/moon-sketch.git
cd moon-sketch

# 静态检查（零警告）
moon check --deny-warn

# 运行全部单元测试
moon test

# 运行端到端流式分析 Demo
moon run cmd/demo

# 生成可复现的精度与存储对比表（CSV）
moon run cmd/bench --target wasm --release
```

---

## 在自己的项目中使用

### 从本地源码接入

在空目录中并排放置仓库 `moon-sketch/` 和示例目录 `app/`。已克隆仓库时，直接在它的上一级目录创建 `app/`。下面三个文件组成一个可独立运行的消费方项目。

**`app/moon.mod`**

```moonbit
name = "example/analytics"
import {
  "joker530-Y/moon-sketch@0.2.0",
}
```

**`app/moon.pkg`**

```moonbit
import {
  "joker530-Y/moon-sketch/bloom",
  "joker530-Y/moon-sketch/cms",
  "joker530-Y/moon-sketch/cuckoo",
  "joker530-Y/moon-sketch/hll",
  "joker530-Y/moon-sketch/tdigest",
  "moonbitlang/core/json",
}

pkgtype(kind: "executable")
```

**`app/main.mbt`**

```moonbit
fn analyze() -> Unit raise {
  let seen = @bloom.BloomFilter::new(10000, 0.01)
  seen.add_string("user:42")
  assert_true(seen.contains_string("user:42"))
  let sessions = @cuckoo.CuckooFilter::new(1024)
  assert_true(sessions.insert_string("session:7"))
  assert_true(sessions.delete_string("session:7"))
  let a = @hll.HyperLogLog::new(12)
  let b = @hll.HyperLogLog::new(12)
  a.add_string("user:1")
  b.add_string("user:2")
  a.merge(b)
  println(a.count())
  let hot = @cms.HeavyHitter::new(5, 256, 4)
  hot.observe("/chat", count=3UL)
  let (key, count) = hot.top_k()[0]
  println("\{key} \{count}")
  let latency = @tdigest.TDigest::new()
  for ms in [12.0, 16.0, 35.0, 120.0] {
    latency.add(ms)
  }
  let text = latency.to_json().stringify()
  let restored = @tdigest.TDigest::from_json(@json.parse(text))
  println(restored.quantile(0.99))
}

fn main {
  analyze() catch { e => abort(e.to_string()) }
}
```

从包含这两个目录的父目录执行以下命令。已有 `moon.work` 时，用 `moon work use app moon-sketch` 添加成员。

```bash
moon work init app moon-sketch
cd app
moon check --deny-warn
moon run .
```

输出依次是去重人数估计、最热门路径及其访问量、JSON 往返后的 P99 延迟（毫秒）。

```text
2.0004884402538363
/chat 3
117.44999999999997
```

### 从 Mooncakes 安装

新建项目从模块目录执行以下命令，按上例配置 `moon.pkg` 和 `main.mbt` 即可使用，无需克隆库或创建 `moon.work`。已按文首命令安装时可跳过 `moon add`。

```bash
moon view joker530-Y/moon-sketch@0.2.0
moon add joker530-Y/moon-sketch@0.2.0
moon check --deny-warn
```

### HTTP 网关与独立消费验证

从 GitHub 仓库根目录执行。验证脚本需要 Git、Python 3.10+ 和 Node.js 22.7+，Windows 可用 `python` 替代 `python3`。这些工具用于示例和验证，库本身仅使用 MoonBit 标准库。

```bash
python3 tools/check_consumer.py
python3 tools/check_consumer.py --target wasm
# 在临时项目中通过公共注册表安装，不使用本地库覆盖
python3 tools/check_consumer.py --registry
```

公共源模式分别运行已安装归档自带的示例和当前仓库的示例，核验七个包的接口。0.2.0 已通过四后端公共源安装、JS 网关和日志回放验证。脚本独立锁定公开版本及 SHA-256，具体版本见日志。默认目标为 JS，可将 `--registry` 与 `--target wasm`、`--target wasm-gc` 或 `--target native` 组合使用。

默认模式用 `moon package` 创建 ZIP，在独立临时工作区解压并运行中英文 README 的完整示例。JS 验证还会启动仅监听本机的 HTTP 服务，发送 200 个请求，实测 5xx、慢请求、访客数、热门路由、P95 和 P99。使用 `--stdin` 可回放匿名化的 JSONL 日志。详见[网关输入格式与使用说明](https://github.com/joker530-Y/moon-sketch/blob/main/examples/gateway/README.md)。仓库中的开发命令、实验数据、脚本和业务示例不随库 ZIP 分发。

## API 速查

表中 `*` 代表 `bytes` 或 `string`，如 `add_bytes` 和 `add_string`。点击包名可查看生成的完整类型签名。根包提供 `version`。

| 包 | 创建与写入 | 查询与管理 |
| --- | --- | --- |
| [bloom](./bloom/pkg.generated.mbti) | `BloomFilter::new(n, p)`、`with_params(m, k)`、`add_*` | `contains_*`、`estimated_count`、`estimated_fp_rate`、`set_bits`、`bit_count`、`hash_count`、`clear`、`merge` |
| [cuckoo](./cuckoo/pkg.generated.mbti) | `CuckooFilter::new(capacity)`、`insert_*`、`delete_*` | `contains_*`、`len`、`capacity`、`load_factor` |
| [hll](./hll/pkg.generated.mbti) | `HyperLogLog::new(p)`、`add_*`、`add_u64` | `count`、`relative_error`、`precision`、`register_count`、`clear`、`merge` |
| [cms](./cms/pkg.generated.mbti) | `CountMinSketch::new(width, depth)`、`with_error_bounds(epsilon, delta)`、`add_*`、`add_conservative_*`、`add_checked_*` | `estimate_*`、`total_count`、`width`、`depth`、`clear`、`merge` |
| [cms](./cms/pkg.generated.mbti) | `HeavyHitter::new(k, width, depth)`、`observe(key, count=1UL)` | `top_k` 返回按估计频次降序排列的候选项，`sketch()` 返回独立副本，`clear()` 同时清空候选集和计数表 |
| [tdigest](./tdigest/pkg.generated.mbti) | `TDigest::new(compression=100.0)`、`add(value, weight=1.0)`、`compress` | `quantile`、`cdf`、`min`、`max`、`total_weight`、`centroid_count`、`clear`、`merge` |
| [hash](./hash/pkg.generated.mbti) | `encode_string`、`fnv1a64`、`splitmix64`、`hash_*`、`hash_u64`、`hash_pair`、`hash_pair_string` | 小端 u32/u64/f64 读写、`write_header`、`check_header`、`snapshot_json`、`snapshot_bytes` |

Bloom 的 `optimal_bit_count(n, p)` 和 `optimal_hash_count(m, n)` 可用于预估参数。五种结构均有 `memory_bytes()`、`to_bytes()`、`Type::from_bytes(data)`、`to_json()` 和 `Type::from_json(value)`。HeavyHitter 仅能通过 `sketch()` 保存底层计数表，候选项不在快照中。

### 参数、合并与错误处理

- Bloom 的 n 为正数，目标误判率 p 在 (0, 1) 内。超过设计容量时误判率可能升高。Cuckoo 的插入失败返回 `false`，原有记录会保留。仅删除确认插入且尚未删除的键，避免指纹碰撞误删其他记录。
- HLL 的精度 p 取 4 到 16，寄存器占 2^p 字节。Bloom 合并要求位数和哈希次数相同，HLL 要求精度相同。两者重复合并同一快照不改变结果。
- CMS 的 ε 和 δ 均在 (0, 1) 内。合并要求宽度、深度和哈希版本相同。CMS 与 t-digest 重复合并会重复计入权重。保守更新后的 CMS 合并结果可能与单流有差异。
- t-digest 的 compression 至少为 10，样本必须有限且权重为正。分位点 q 在 [0, 1] 内。空摘要查询抛出 `EmptyDigest`。合并采用接收方压缩参数，合并顺序可能影响结果。
- `merge` 原地更新接收方。参数和维度错误通过 `raise` 报告。示例为便于运行使用 `abort`，服务端可按包的错误类型分别处理。
- JSON 对象的 `base64` 字段保存完整的二进制快照，包含四字节魔数和版本号。格式保留 UInt64 精度，体积大于原始字节。先用 `@json.parse` 解析文本，再调用目标类型的 `from_json`。非法快照抛出 `SerializationError`。格式检查不能检测所有内容损坏。

### 更新语义与快照兼容性

升级时先更新读取方。二进制和 JSON 共用同一版本字段，只支持 v1 的读取方会拒绝 v2，P2.2.1 及更早的读取方无法读取 MTDG v3。Bloom、Cuckoo 和 HLL 继续使用 v1。

- **CMS** 默认写入 MCMS v2，每行单独选用确定性种子。ε、δ 用于估算尺寸，不能据此保证哈希行统计独立。读取 v1 时沿用原双哈希布局，继续更新、合并同版本或导出仍为 v1。不同版本无法直接合并，迁移时需要将原始事件重放到新的 v2 实例。
- **计数溢出**。普通和保守更新将各计数器与总数分别限制在 UInt64 最大值。需要精确检查时使用 `s.add_checked_string("x", count=3UL, conservative=true)` 或 `add_checked_bytes`。检查式更新与合并遇到总数溢出会在写入前抛出 `InvalidParameter`。HeavyHitter 忽略零权重，估计相同时保留已有候选项。
- **t-digest**。整数权重代表重复次数。在不同取值数不超过 compression 且尚未有损压缩时，分位数按展开样本的 (n−1)q 插值，CDF 对相同值计半权。出现小数权重、超过容量或合并压缩摘要后使用质心近似。保留的整数重复点占据相应秩区间。若总权重溢出或浮点加法会完全丢掉某一方的正权重，添加或合并会在写入前抛出 `InvalidParameter`。
- **历史快照**。MTDG v1/v2 无法区分 P2.2 和 P2.2.1 的插值策略。默认按 P2.2 中秩语义恢复压缩质心。已知来源为 P2.2.1 时，使用 `@tdigest.TDigest::from_bytes(raw, p221_gaps=true)` 或给 `from_json` 传入同一参数。查询后再导出保持原字节，选项需要在每次读取时传入。成功添加、合并非空摘要或清空后采用新版策略。精确频次仍写 v2，0.2.0 新压缩摘要写 v4，沿用 v2 的标记布局。0.1.0 写入的 v3 仍按旧间隙规则读取，极小权重下的数值下溢已修正。**0.1.0 无法读取 v4，请先升级所有读取方。同时读写的服务请按[切换与回滚指南](https://github.com/joker530-Y/moon-sketch/blob/main/MIGRATION.md)保留旧快照与事件偏移。**升级不能恢复旧质心已丢失的样本。
- **空间口径**。每个质心的逻辑载荷为两个 Double 和一个标志字节，共 17 B。v1 快照省略标志，因此可能小于逻辑载荷。实际分配还受运行时对齐和容器容量影响。

## 实测 Demo 输出（20,000 事件 / 2 分片）

以下为 `moon run cmd/demo` 的实际输出：

```text
=== moon-sketch Streaming Analytics Demo ===
Events processed: 20000 (2 shards)

[1] HyperLogLog (p=12, 2-shard merge)
  Exact unique users : 4500
  HLL estimate       : 4379.7
  Relative error     : 2.67%
  Register memory    : 4096 bytes

[2] CountMinSketch + HeavyHitter (Top-5 endpoints, 256x4)
  #1 /api/v1/chat => exact=4600, est=4600
  #2 /api/v1/completions => exact=3200, est=3200
  #3 /api/v1/embeddings => exact=2100, est=2100
  #4 /api/v1/models => exact=1500, est=1500
  #5 /api/v1/health => exact=1100, est=1100
  Table memory       : 8192 bytes

[3] BloomFilter (n=5000, target FPR=1.0%)
  False positives    : 23/5000
  Empirical FPR      : 0.46%
  Bitset memory      : 5992 bytes

[4] CuckooFilter (active sessions + revocation)
  Before revoke      : 1000 (load=36.62% after revoke)
  Revoked            : 250 -> remaining=750
  Bucket memory      : 4096 bytes

[5] TDigest latency (ms, 2-shard merge)
  P50 exact=14.14, est=14.16
  P90 exact=31.62, est=31.76
  P95 exact=44.71, est=44.8
  P99 exact=99.88, est=99.99
  P99.9 exact=312.36, est=317.34
  Centroids: 106, payload: 1802 bytes

[6] Binary snapshot sizes (to_bytes)
  HLL snapshot       : 4102 B
  CMS snapshot       : 8213 B
  Bloom snapshot     : 6009 B
  Cuckoo snapshot    : 4109 B
  TDigest snapshot   : 1844 B
```

---

## 精度与存储基准

使用 MoonBit 0.1.20261218 在 Wasm 上运行 [cmd/bench](https://github.com/joker530-Y/moon-sketch/blob/main/cmd/bench/main.mbt)，下表保留最多四位小数。输入由整数序列生成，无需下载数据。将命令中的 `wasm` 换成 `wasm-gc`、`js` 或 `native` 可在其他后端复现。

| 结构 | 指标 | 精确值 | 估计值 | 误差或误判率 | 精确载荷 B | Sketch 载荷 B | 快照 B |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Bloom | false_positives | 0 | 1015 | 1.015% | 80000 | 11984 | 12001 |
| Cuckoo | false_positives | 0 | 11 | 0.011% | 80000 | 32768 | 32781 |
| HLL | distinct | 10000 | 10005.8539 | 0.0585% | 80000 | 4096 | 4102 |
| CMS-1024x4 | hottest_key | 10000 | 10000 | 0% | 80000 | 32768 | 32789 |
| CMS-1024x4 | sum_estimates | 93668 | 199355 | 112.8315% | 80000 | 32768 | 32789 |
| CMS-4096x4 | hottest_key | 10000 | 10000 | 0% | 80000 | 131072 | 131093 |
| CMS-4096x4 | sum_estimates | 93668 | 101436 | 8.2931% | 80000 | 131072 | 131093 |
| TDigest | P50 | 14.1421 | 14.1559 | 0.097% | 800000 | 1887 | 1929 |
| TDigest | P90 | 31.6221 | 31.7172 | 0.3005% | 800000 | 1887 | 1929 |
| TDigest | P95 | 44.7193 | 44.8665 | 0.3291% | 800000 | 1887 | 1929 |
| TDigest | P99 | 99.9755 | 100.0601 | 0.0846% | 800000 | 1887 | 1929 |
| TDigest | P99.9 | 315.4417 | 314.683 | 0.2405% | 800000 | 1887 | 1929 |

- **成员与基数**。精确集合存入 10,000 个 UInt64 键。Bloom 目标误判率 1%，Cuckoo 按 10,000 个键初始化。两者都检查所有已插入键，另用 100,000 个未插入键测量误判率。HLL 使用 p=12，以集合大小计算相对误差。
- **频次**。对键 i（0 到 9,999）做一次权重为 ⌊10000/(i+1)⌋ 的保守更新，精确基线为 UInt64 数组。两个宽度都准确估出了最热键。逐键求和（sum_estimates）会重复计算碰撞，表宽从 1,024 增至 4,096 后，高估从 112.83% 降至 8.29%，但载荷已超过稠密数组。需要事件总量时应读取 `total_count()`，两组结果均为 93,668。
- **延迟**。将 100,000 个 Pareto（α=2）样本按轮询分到四个节点。每个节点以 compression=100 压缩并序列化，接收端恢复后合并。精确基线对所有 Double 排序，在 (n−1)q 处线性插值。这里报告的相对误差只适用于这组输入和合并顺序。
- **统计口径**。载荷仅计键、数组元素、位图、指纹、寄存器、计数器或合并后的质心，不含容器开销、空闲容量和排序工作区。快照大小取 `to_bytes().length()`，含格式头。表中未测量进程峰值内存或吞吐量。

## 百万级独立实验

[P3.4.1 隔离进程复测](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/isolated/README.md) 在 Windows JS 上用 324 个进程分开测量三种查询频率。相对 0.1.0，每 1、8、64 条写入查询一次 P99 的配对中位倍数为 1.943、1.279、1.055。最后一组仍受启动次序影响。下面的历史共享进程结果使用不同测量方法。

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

至少有 16 个质心的压缩摘要在第二次同类查询时建立前缀和索引。分位数索引用于新版插值，CDF 索引也适用于旧版压缩摘要。精确频次摘要不建索引。成功写入、合并非空摘要或清空时丢弃索引。索引不进入快照，`memory_bytes()` 仍只统计质心，另用 `query_index_bytes()` 读取索引逻辑载荷。百万级样本单索引 920 B，两个合计 1840 B。

### 为高基数频次统计配置 CMS

用 `@cms.CountMinSketch::new(65536, 4, compact=true)` 将 512 KiB 常规计数载荷分给四倍列数。百万条均匀和 Zipf 输入的逐键求和高估中位数分别从 154.09% 降到 7.93%、从 13.57% 降到 0.45%。同宽压缩只节约空间，增加宽度才减少碰撞。

使用 `memory_bytes64()` 读取 CMS 的完整逻辑载荷。`memory_bytes()` 保留 Int32 返回值，超过上限时返回 2147483647。默认仍用 UInt64 计数。紧凑模式在单元达到 65535 时另存完整计数，溢出项会额外占用内存。快照保留完整计数，四倍宽度会使快照增至约四倍。恢复时在 `from_bytes` 或 `from_json` 上重新指定 `compact=true` 即可使用紧凑布局。

## 跨后端验证

[CI](https://github.com/joker530-Y/moon-sketch/blob/main/.github/workflows/ci.yml) 在 Ubuntu 上分别对 Wasm、Wasm-GC、JS、Native 执行零警告检查、构建、测试、Demo 和基准。Wasm 任务还检查格式和生成的接口文件。Native 需要兼容的系统 C 编译器。本地 Windows MinGW 环境若在 MoonBit 运行时编译阶段失败，可先用 Wasm 运行示例。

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

---

## 开源协议

本项目采用 [Apache License 2.0](./LICENSE) 协议开源。
