# 修复 Claude Desktop 停更 plan-usage-history 后额度显示过期/缺失

## 基本信息

- Issue：https://github.com/YuSec2021/ai-usage-display/issues/57
- 类型：`type/bug`
- 状态：待验收
- 工作分支：`codex/issue-57-claude-desktop-cache-quota`
- 负责人：YuSec2021
- 设计或产出文档：N/A — 当前类型为 bug 修复，按流程填写四行根因说明即可。

## 背景

用户在 macOS 上主要通过 Claude Desktop（含其内置 Claude Code 会话）使用 Claude 时，AI Usage 的 Claude 卡片持续显示“额度数据已过期”或无 5 小时 / 7 天额度窗口。

原因在于新版 Claude Desktop 将 `plan-usage-history.json` 的轮询改为仅在 24 小时内打开托盘时触发（`[plan-usage] config: poll requires tray open within 86400000ms`），而未在终端运行独立 Claude Code CLI 时 `statusLine` 快照 `claude-snapshot.json` 也不会更新。与此同时，Claude Desktop 在本地 Chromium HTTP 缓存 `~/Library/Application Support/Claude/Cache/Cache_Data` 中持续缓存了官方 `/api/organizations/{org}/usage` 的 200 JSON 响应（含精确的 `five_hour`、`seven_day` 百分比及 `resets_at`，使用 `zstd` 压缩）。

## 目标

- 在不引入外部依赖、不读取 Cookie 或凭证的前提下，支持从 Claude Desktop 本地 Chromium Simple Cache v5 中读取官方 `/api/organizations/.../usage` 200 响应。
- 支持解码 `zstd`、`br`、`gzip` 与无压缩响应体，并解析精确的 `five_hour` / `seven_day` 利用率、重置时间与观测时间。
- 将 Claude Desktop HTTP 缓存作为第三个候选来源接入 `ClaudeUsageProvider`，与 `claude-snapshot.json`、`plan-usage-history.json` 按窗口独立取最新有效样本，并在 `UsageStore` 监听缓存目录变化。
- 补充单元与回归测试，同步更新隐私说明、About 文案与变更记录。

## 非目标

- 不发起网络请求，不读取 Claude Desktop Cookie、Keychain 凭证或对话内容。
- 不修改 Windows 端现有 Claude 逻辑与发布版本号配置。

## 根因说明

- 现象：在仅使用 Claude Desktop 且未在 24 小时内打开 Claude Desktop 托盘、也未在终端触发 Claude Code CLI `statusLine` 时，AI Usage 的 Claude 额度窗口持续显示过期或缺失。
- 根因：`Sources/AIUsage/Providers/ClaudeUsageProvider.swift` 第 40-108 行仅读取 `claude-snapshot.json` 与 `plan-usage-history.json` 两个来源；新版 Claude Desktop 在未打开托盘时不更新 `plan-usage-history.json`，导致两处样本均超窗而被第 88-93 行过滤，未读取 Claude Desktop 本地 HTTP 缓存 `Cache/Cache_Data` 中已更新的官方 `/usage` 响应。
- 影响面：使用 Claude Desktop（尤其是桌面端内置 Claude Code 会话）的 macOS 用户无法看到实时 5 小时 / 7 天额度与重置时间；用户本地数据未受损，无需数据迁移。
- 回归：为纯 Swift `ZstdDecoder`、Chromium Simple Cache v5 解码与 `ClaudeUsageProvider` 桌面缓存读取/优先级合并/过期过滤/非 200 过滤补充单元测试，并通过 `make verify`。

## 验收标准

- [x] 新增零依赖纯 Swift Zstd 解压实现与 Chromium Simple Cache v5 读取能力，支持 `zstd`、`br`、`gzip`、`identity` 响应体与畸形输入边界保护。
- [x] `ClaudeUsageProvider` 可从 `ProviderPaths.claudeDesktopCacheDirectory` 增量解码 `/api/organizations/.../usage` 200 响应，正确提取 5 小时与 7 天 `utilization`、`resets_at` 与观测时间，并与 `claude-snapshot.json`、`plan-usage-history.json` 按窗口选取最新样本。
- [x] `UsageStore` 监听 Claude Desktop 缓存目录变更并参与刷新检测。
- [x] 新增覆盖 Zstd 与 Claude Desktop 缓存的单元测试，全部使用临时 fixture，不读取用户真实日志或凭证。
- [x] 同步更新 `PRIVACY.md`、`Sources/AIUsage/Views/SettingsView.swift` About 文案、`docs/changelog/` 与 `CHANGELOG.md`，并通过 `make verify`。

## 模块拆解

| 模块 / 路径 | 修改内容 | 依赖 | 完成条件 |
|---|---|---|---|
| `Sources/AIUsage/Services/ZstdDecoder.swift` | 实现零依赖纯 Swift RFC 8878 Zstandard 单帧解压器（Raw/RLE/Compressed 块、Huffman、FSE、LZ77 与输出上限保护） | 无 | 单测覆盖 raw/RLE/compressed/多流 Huffman/畸形数据并通过 |
| `Sources/AIUsage/Providers/UsageProvider.swift` | 在 `ProviderPaths` 中增加 `claudeDesktopCacheDirectory`（优先 `Cache/Cache_Data`，回退 `Cache.noindex/Cache_Data`） | 无 | 路径与 Claude Desktop 目录一致 |
| `Sources/AIUsage/Providers/ClaudeUsageProvider.swift` | 增量读取 Claude Desktop Simple Cache v5 `/usage` 响应（支持 `zstd`/`br`/`gzip`/`identity`），并接入窗口候选合并逻辑 | `ZstdDecoder.swift`、`UsageProvider.swift` | 三来源按窗口独立取最新有效值，保留过期过滤 |
| `Sources/AIUsage/App/UsageStore.swift` | 将 Claude Desktop 缓存目录加入 `claudeModificationDate` 与 `sourceMonitors[.claudeCode]` | `UsageProvider.swift` | 缓存更新可触发刷新 |
| `Tests/AIUsageTests/` | 新增 `ZstdDecoderTests.swift` 及 `ClaudeUsageProvider` 桌面缓存回归测试 | 上述实现 | `make test` 全量通过 |
| `PRIVACY.md`、`Sources/AIUsage/Views/SettingsView.swift`、`docs/changelog/`、`CHANGELOG.md` | 同步隐私说明、About 版本说明、编号变更记录与索引 | 上述实现 | `make verify` 通过 |

## 风险、假设与待决策项

- 风险：自研 Zstd 解压器若存在边界漏洞可能导致解压失败或越界；通过在解码前强制校验帧头、窗口上限与 1 MiB 输出上限，并覆盖真实 zstd fixture 单测来控制风险。
- 假设：Claude Desktop 继续使用 Chromium Simple Cache v5 缓存 `https://claude.ai/api/organizations/{org}/usage` 的 JSON 响应。
- 待决策：N/A — 无阻塞项。

## 验证计划

- 自动验证：运行 `make check-prepare`、`make verify`（包含 `check-process`、`WorkflowTests`、`xcodebuild test` 与版本检查）。
- 人工验证：使用临时 fixture 验证解码输出；真机交互 UI 界面检查若未运行将在结果中明确说明。
- 埋点与可观测性：N/A — 本地桌面菜单栏应用，无远端埋点。
- 发布与回滚：遵循受保护 `main` 的 PR 流程，不手动升版；如需回滚，回退本 PR 即可恢复原有两来源读取逻辑。

## 完成定义

- [x] 根因说明与模块拆解和最终实现一致。
- [x] 所有验收标准已完成。
- [x] `make verify` 全部通过。
- [x] 隐私说明、About、变更记录及验证范围说明均已同步。
