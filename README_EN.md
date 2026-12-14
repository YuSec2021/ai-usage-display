# AI Usage — macOS menu bar app for Codex, Claude Code, Kimi Code & more

**AI Usage (ai-usage-display)** is a local-first, open-source macOS menu bar usage tracker for Codex, Claude Code, Kimi Code, MiniMax, Antigravity and Grok, with a Windows taskbar preview for Codex, Claude Code and Kimi Code. On macOS it shows available usage limits, reset times, and seven days of local token history for supported tools.

[简体中文](README.md) · **English**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshots/menu-bar-dark.png">
  <img src="assets/screenshots/menu-bar-light.png" alt="Native macOS menu bar usage cards with quota rings, reset times and token counts" width="390">
</picture>

*Native macOS menu bar components rendered with sample data.*

[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](project.yml)
[![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-007AFF)](Sources/AIUsage/Views)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](project.yml)
[![Xcode 26+](https://img.shields.io/badge/Xcode-26%2B-147EFB?logo=xcode&logoColor=white)](docs/DEVELOPMENT.md#1-技术选择)
[![XcodeGen](https://img.shields.io/badge/Build-XcodeGen-2C8EBB)](project.yml)
[![.NET 10](https://img.shields.io/badge/Windows-.NET_10-512BD4?logo=dotnet&logoColor=white)](windows/Directory.Build.props)
[![WinUI 3](https://img.shields.io/badge/UI-WinUI_3-0078D4)](docs/windows/README.md)

Requires macOS 13 or later. Supports Apple Silicon and Intel.

[Download the macOS stable release](https://github.com/YuSec2021/ai-usage-display/releases/latest) · [Windows preview](docs/windows/README.md) · [Usage guide (Chinese)](docs/USAGE.md) · [Changelog](CHANGELOG.md)

## Usage guides

- [Kimi Code usage in the macOS menu bar (中文 / English quick start)](docs/guides/kimi-code-usage-menu-bar.md)
- [Claude Code usage in the macOS menu bar](docs/guides/claude-code-usage-menu-bar.md)
- [Check local AI coding usage without entering an API key](docs/guides/local-usage-without-api-key.md)

## Features

- **Quota at a glance**. Menu bar rings show available 5-hour usage. Grok uses its shared weekly quota, and Antigravity has model-group windows. The detail view shows available reset times.
- **Last 7 days of usage**: see local token history for Codex, Claude Code, and Kimi Code.
- **Your order**: drag cards to reorder them. The menu bar shows the top three selected models by priority.
- **Native look**: light, dark, or follow the system. On macOS 26 and later, Liquid Glass and adjustable transparency are supported.
- **Local first**. The app keeps usage processing on your device. A Kimi API key you choose to configure is stored in the macOS Keychain.

For Grok personal subscriptions, AI Usage reads the shared weekly quota from the local cache of a signed-in Grok Bot. Setup and limits are described in the [usage guide](docs/USAGE.md#grok-订阅周额度) (Chinese).

## Install and connect

1. Download the DMG from [Releases](https://github.com/YuSec2021/ai-usage-display/releases/latest), drag **AIUsage** into Applications, and open it.
2. Open the app from the menu bar, go to Settings, and choose the models you want to display.
3. Connect each model as shown below:

| Model | How to connect |
| --- | --- |
| Codex | Install and sign in to the Codex CLI. The app reads current quotas and local token usage automatically. |
| Claude Code | Install the usage integration under Settings → Integrations, then finish one conversation to update the quota. |
| Kimi Code | Local tokens are read automatically. Showing the 5-hour and weekly quotas requires a Kimi Code API key under Settings → Integrations. |
| MiniMax | Open the quota panel in MiniMax Code to refresh the local cache. No API key is needed. Token history is not available. |
| Antigravity | Tokens are counted from local trajectories. Model quotas are read from the local language service once Antigravity is running. |
| Grok | Sign in to Grok Bot and open Usage & Billing to refresh the local shared weekly-quota cache. No API key is needed. |

The current build is ad-hoc signed and has not been notarized by Apple. If macOS blocks it on first launch, right-click the app in Finder and choose **Open**, or go to **System Settings → Privacy & Security** and choose **Open Anyway**.

For missing quotas, refresh behavior, and data sources, see the [usage guide](docs/USAGE.md) (Chinese).

## Privacy

AI Usage runs locally. It reads only the usage, quota-window, reset-time, and token-count fields it needs to display. It does not read or store login passwords, browser cookies, or access tokens and API keys you did not configure yourself, and it does not save prompts, response text, source code, or tool-call arguments. It does not upload keys, usage data, session information, or device information to a developer server. If you configure a Kimi Code API key, the key is sent only to Kimi's official usage endpoint. See the [privacy notice](PRIVACY.md).

## Windows preview

The Windows 11 x64 preview uses C# and WinUI 3. It includes a system tray icon and an always-on-top floating dock with model rings, plus a main window that can minimize to the taskbar. The always-visible areas do not show percentage text.

Limits of the Windows preview:

- It supports Codex, Claude Code, and Kimi Code. MiniMax shows as not supported yet.
- Antigravity and Grok are currently available on macOS only.
- It reads data on the local Windows machine only. WSL, Claude Desktop logs, and Kimi Desktop logs are not connected yet.
- The first release is not Authenticode signed and is not a Microsoft Store package, so Windows may show an unknown-publisher warning.

Download, run, and build instructions are in the [Windows guide](docs/windows/README.md).

## Local development

Requires **Xcode 26 or later** (including the macOS 26 SDK). The generated project is included in the repository:

```bash
open AIUsage.xcodeproj
```

Choose the `AIUsage` scheme and `My Mac`, then run. See `make help` for development commands, and run `make verify` before committing. After changing `project.yml`, install XcodeGen and run `make generate`. The full workflow is in the [development docs](docs/DEVELOPMENT.md).

## Documentation

[Usage guide](docs/USAGE.md) · [Privacy](PRIVACY.md) · [Development and release](docs/DEVELOPMENT.md) · [Architecture](docs/ARCHITECTURE.md) · [Product and roadmap](docs/PROJECT.md) · [Visual prototype](docs/PROTOTYPE.md) · [Detailed changelog](docs/changelog/README.md)


## License

[MIT](LICENSE)

## Star History

<a href="https://www.star-history.com/?repos=YuSec2021%2Fai-usage-display&amp;type=date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=YuSec2021%2Fai-usage-display&amp;type=Date&amp;theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=YuSec2021%2Fai-usage-display&amp;type=Date" />
    <img alt="AI Usage GitHub star history" src="https://api.star-history.com/svg?repos=YuSec2021%2Fai-usage-display&amp;type=Date" width="100%" />
  </picture>
</a>
