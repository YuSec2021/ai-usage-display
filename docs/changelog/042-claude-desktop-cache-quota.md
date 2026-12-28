# 042：修复 Claude Desktop 停更 plan-usage-history 后额度显示过期/缺失

日期：2026-12-28
关联：[Issue #57](https://github.com/YuSec2021/ai-usage-display/issues/57)

- 新增零依赖纯 Swift RFC 8878 Zstandard 解压器 `ZstdDecoder`（支持 Raw/RLE/Compressed 块、Huffman、FSE、LZ77 与 1 MiB 输出上限边界检查）与 `ChromiumSimpleCache`（支持 Chromium Simple Cache v5 与 `zstd`、`br`、`gzip`、`identity` 解码）。
- 在 `ProviderPaths` 新增 `claudeDesktopCacheDirectory`，在 `ClaudeUsageProvider` 中增量解码 Claude Desktop 本地 HTTP 缓存的官方 `/api/organizations/.../usage` 200 响应，提取 5 小时与 7 天 `utilization`、精确 `resets_at` 与响应观测时间，并与 `claude-snapshot.json`、`plan-usage-history.json` 按窗口独立取最新有效样本。
- 在 `UsageStore` 中将 Claude Desktop 缓存目录加入文件变化监听与刷新检测。
- 新增 `ZstdDecoderTests` 与 `ClaudeDesktopCacheTests` 单元测试，全部使用匿名临时 fixture。
- 同步更新 `PRIVACY.md`、`SettingsView` About 版本说明与变更记录。

验证说明：通过 `make verify`（含 `check-process`、`WorkflowTests`、`xcodebuild test` 与构建产物版本校验）。本次未在真实菜单栏界面执行人工交互截图验收，也未在测试中读取用户真实日志或凭证。版本保持 1.2.12（Build 16），开发分支不手动升版。
