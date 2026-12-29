# moon-sketch 在线演示

[六页演示](https://joker530-y.github.io/moon-sketch/) · [网关窗口](https://joker530-y.github.io/moon-sketch/#gateway) · [百万条 P90 对照](https://joker530-y.github.io/moon-sketch/#p90)

使用 Python 3.10+、Node.js 22+ 和 MoonBit 工具链，从仓库根目录执行以下命令。

```bash
python3 -B site/build.py
python3 site/preview.py
```

打开 http://127.0.0.1:8000/ 。预览脚本显式设置模块 MIME 类型，避免 Windows 将 .mjs 当作纯文本。网关从首条请求开始，双峰图展示历史位置，实算卡片在收到 Worker 结果后更新。精确值按 Type 7 在第一峰内插值得到 10 + 0.9 × 999999 / 1000000。耗时含模块加载，仅供本次交互参考。构建脚本使用独立的临时模块和固定 SHA-256 的 Mooncakes 0.1.0、0.2.0，编译已有网关和实验驱动。浏览器在本机处理模拟输入，百万条复测用 Web Worker 执行。第 5 页展示历史实验统计，不在浏览器里重新计时。

[部署工作流](../.github/workflows/pages.yml)在 main 的相关文件变化时构建并验证输出，只向 Pages 上传 `_build/pages`。站点附带项目和 MoonBit 标准库的许可证与声明。修改站点不影响 Mooncakes 发布包。
