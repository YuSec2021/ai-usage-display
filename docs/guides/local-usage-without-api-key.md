# 无需 API Key 查看本地 AI 用量 · Local usage without an API key

可以用 [AI Usage (ai-usage-display)](../../README.md) 在本地查看用量，无需向 AI Usage 输入 API Key。Codex 复用已登录的 CLI，Claude Code 需要安装 status line 集成并产出用量样本，Antigravity 需要运行客户端。Kimi Code 的本地 Token 也无需 Key，5 小时与每周套餐额度需要 Kimi Code API Key。

[AI Usage (ai-usage-display)](../../README_EN.md) shows Claude Code, Codex and Antigravity usage without asking you to enter an API key in the app. Each tool still needs its own sign-in, integration, or local data source.

## What each tool needs

| Tool | How AI Usage gets the quota | Do you paste a key into AI Usage? |
| --- | --- | --- |
| Codex | Reads current quotas through the official read-only interface of the locally signed-in `codex app-server`. If the CLI is missing, not signed in, the interface is unsupported, or the request takes longer than 8 seconds, it falls back to local session logs. | No. The CLI manages its own sign-in; AI Usage does not read credential files and does not create conversations or generation requests. |
| Claude Code | The status line integration writes quota samples locally after a conversation. | No API key. You install the integration once from Settings → Integrations. |
| Antigravity | Counts tokens from local trajectories, and reads model quotas from the local language service once Antigravity is running. | No. |
| MiniMax | Reads the latest complete official subscription-quota response from the MiniMax Desktop local HTTP cache. | No. |
| Grok | Reads the shared weekly subscription quota from the local cache of a signed-in Grok Bot. | No. |
| Kimi Code | Local tokens are read automatically. The 5-hour and weekly quotas require a Kimi Code API key. | Only if you want Kimi Code's 5-hour and weekly quotas. |

## Limits

- macOS 13 or later, Apple Silicon and Intel.
- **Codex**. Quotas update in the background or when you select Refresh. After a reset, a signed-in CLI can return the new quota without a new conversation. An expired fallback window shows a waiting state.
- **Claude Code**: a quota sample appears only after you finish a Claude Code conversation. Refreshing rereads the local usage file and does not request subscription quota from Claude.
- **Antigravity**: available on macOS. The Windows preview does not include Antigravity.
- The current macOS build is ad-hoc signed and not notarized by Apple.

## Setup

1. Download the DMG from [Releases](https://github.com/YuSec2021/ai-usage-display/releases/latest), drag **AIUsage** into Applications, and open it. If macOS blocks it, right-click the app in Finder and choose **Open**, or go to **System Settings → Privacy & Security** and choose **Open Anyway**.
2. Open AI Usage from the menu bar, go to Settings, and select the models you use.
3. **Codex**: install and sign in to the Codex CLI. Nothing else is needed in AI Usage.
4. **Claude Code**: sign in to Claude Code, install the usage integration under Settings → Integrations, then finish one turn. The installer backs up your existing `statusLine` configuration and restores it when you uninstall.
5. **Antigravity**: run Antigravity so the app can read model quotas from the local language service.

## What stays on your Mac

AI Usage reads only usage, quota-window, reset-time, and token-count fields. It does not read or store login passwords, browser cookies, or access tokens and API keys you did not configure yourself. It does not save prompts, response text, source code, or tool-call arguments, and it does not upload keys, usage data, session information, or device information to a developer server. See the [privacy notice](../../PRIVACY.md).

## Related

- [Claude Code usage in the macOS menu bar](claude-code-usage-menu-bar.md)
- [Kimi Code 用量菜单栏](kimi-code-usage-menu-bar.md)
- [Usage guide (Chinese)](../USAGE.md)
