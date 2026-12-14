# Kimi Code 用量菜单栏：在 Mac 查看 Token、额度和重置时间

可以用 [AI Usage (ai-usage-display)](../../README.md) 在 macOS 菜单栏查看 Kimi Code 用量。**本地 Token 和最近 7 天历史无需 API Key；5 小时和每周套餐额度及重置时间需配置 Kimi Code API Key。** 先在这台 Mac 上运行一次 Kimi Code 并产生本地会话，再在 AI Usage 的设置中启用 Kimi Code。

## 能看到什么

- **本地 Token**：无需安装额外集成，自动读取。
- **最近 7 天用量**：Kimi Code 的本地 Token 历史。
- **5 小时与每周额度**：配置 Kimi Code API Key 后显示。菜单栏主圆环表示 5 小时已用额度；没有可靠的 5 小时数据时显示虚线圆环，不会用周额度或 Token 数量代替。
- **Kimi Desktop 订阅额度**：Kimi Desktop 写入用量日志后，可从该日志读取订阅总额度百分比和刷新日期。

## 适用条件与限制

- macOS 13 及以上，支持 Apple Silicon 与 Intel。
- 只想看本地 Token 和 7 天历史：不需要 API Key。
- 想看 5 小时与每周额度：需要 Kimi Code API Key。
- Windows 预览版也支持 Kimi Code，但尚未接入 Kimi Desktop 日志；详见 [Windows 指南](../windows/README.md)。
- 当前 macOS 安装包采用临时签名，尚未经过 Apple 公证（见下方第 1 步）。

## 设置步骤

1. 从 [Releases](https://github.com/YuSec2021/ai-usage-display/releases/latest) 下载 DMG，将 **AIUsage** 拖入“应用程序”并打开。首次打开若被阻止，可在 Finder 中右键选择“打开”，或前往“系统设置 → 隐私与安全性”选择“仍要打开”。
2. 在菜单栏打开 AI Usage，进入“设置”，选择显示 Kimi Code。
3. 在本机运行 Kimi Code 并完成一次会话。应用会自动读取已生成的本地 Token 样本。应用读取 `$KIMI_CODE_HOME/sessions`（默认 `~/.kimi-code/sessions`）中的 `usage.record` 用量事件，并兼容旧版 `~/.kimi/sessions` 的状态事件。
4. 如需 5 小时与每周额度：从 Kimi Code 控制台获取 API Key，在“设置 → 集成 → Kimi Code”中填写。

## 数据来源与隐私

- Kimi Code 用量直接从本地会话目录读取，不修改 Kimi 的配置与会话文件。
- Kimi Desktop 额度从 `~/Library/Logs/kimi-desktop/main.log` 增量读取；应用不读取 Kimi Desktop 的 Cookie、访问令牌、IndexedDB 或对话上下文缓存。
- Kimi Code API Key 只保存在 macOS 钥匙串中，可随时从设置移除，不写入 `UserDefaults`、日志、项目文件或用量历史。
- 配置 Key 后，应用把 Key 仅发送至 Kimi 官方的 `https://api.kimi.com/coding/v1/usages`，用于读取 5 小时与每周额度，不会发送到开发者服务器。

详见[隐私说明](../../PRIVACY.md)和[使用指南](../USAGE.md)。

## Kimi Code usage in the macOS menu bar

[AI Usage (ai-usage-display)](../../README_EN.md) tracks Kimi Code token usage from your local CLI sessions and displays seven days of token history without an API key. Enable Kimi Code in Settings after using the CLI on this Mac. For 5-hour and weekly subscription limits and reset times, enter a Kimi Code API key in Settings → Integrations → Kimi Code. If the menu bar ring is dashed, the app has no usable 5-hour quota sample yet. Check the History view for local token usage.

## 相关页面

- [Claude Code usage in the macOS menu bar](claude-code-usage-menu-bar.md)
- [Monitor Claude Code, Codex, and Antigravity quotas without pasting an API key](local-usage-without-api-key.md)
