# Claude Code usage in the macOS menu bar

[AI Usage (ai-usage-display)](../../README_EN.md) shows Claude Code usage, available quota windows and reset times in the macOS menu bar. Install the Claude Code status line integration once and complete a signed-in Claude Code turn to capture a quota sample. Local token history comes from Claude Code session logs, and setup requires no API key in AI Usage.

## What you see

- **Menu bar ring**: the main ring stands for the **5-hour used quota** and fills clockwise from the top. If there is no reliable 5-hour data, the ring is dashed. A weekly quota or a token count is never shown in its place.
- **Detail card**: other quota windows are labeled separately, with reset times when available.
- **Last 7 days**: local token history for Claude Code.
- **Exact percentage**: available in the hover tooltip and VoiceOver.

## Requirements and limits

- macOS 13 or later on Apple Silicon or Intel, with Claude Code installed and signed in.
- You need to install the Claude Code usage integration once, from Settings → Integrations.
- The integration writes a quota sample only after you finish a Claude Code turn. Until then, quota may be missing, while local token statistics can still be shown.
- Clicking refresh for Claude Code rereads the local usage file. It does not request subscription quota from Claude.
- A quota whose reset time has passed is no longer shown as the current value. A sample with an unknown reset time is kept for at most its 5-hour or 7-day window.
- The current macOS build is ad-hoc signed and not notarized by Apple (see step 1).

## Setup

1. Download the DMG from [Releases](https://github.com/YuSec2021/ai-usage-display/releases/latest), drag **AIUsage** into Applications, and open it. If macOS blocks it, right-click the app in Finder and choose **Open**, or go to **System Settings → Privacy & Security** and choose **Open Anyway**.
2. Open AI Usage from the menu bar, go to Settings, and select Claude Code among the models to display.
3. Go to **Settings → Integrations** and install the Claude Code usage integration. The installer backs up your existing `statusLine` configuration, and uninstalling restores it.
4. Finish one Claude Code conversation so the status line can write a new quota sample.
5. Check the menu bar ring and the detail card for the 5-hour quota and reset time.

## Privacy

When the Claude Code integration is enabled, AI Usage stores a local snapshot that contains only usage fields in your Application Support directory. It does not save prompts, responses, source code, or tool-call arguments, and it does not upload usage data to a developer server. See the [privacy notice](../../PRIVACY.md).

## Related

- [Usage guide (Chinese)](../USAGE.md)
- [Monitor Claude Code, Codex, and Antigravity quotas without pasting an API key](local-usage-without-api-key.md)
- [Kimi Code 用量菜单栏](kimi-code-usage-menu-bar.md)
