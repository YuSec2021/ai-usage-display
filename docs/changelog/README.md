# AI Usage 变更日志

从本次流程接入起，逐次变更采用编号记录；此前的发布历史保留在根目录 [CHANGELOG.md](../../CHANGELOG.md)。记录描述对应构建和验证范围，不代表已发布或已安装。

## 最新更新

- [043：发布 1.2.13](043-release-1.2.13.md)：自动补丁升版为 1.2.13（Build 17），发布结果以 Actions 为准。
- [042：修复 Claude Desktop 停更 plan-usage-history 后额度显示过期/缺失](042-claude-desktop-cache-quota.md)：新增纯 Swift Zstd 与 Chromium Simple Cache v5 只读解码，从 Claude Desktop 本地 HTTP 缓存读取官方 `/usage` 5 小时与 7 天额度及精确重置时间。
- [041：发布 1.2.12](041-release-1.2.12.md)：自动补丁升版为 1.2.12（Build 16），发布结果以 Actions 为准。
- [040：精简 macOS 菜单栏弹窗顶部区域布局](040-compact-menubar-header.md)：移除弹窗顶部独立的 `AI Usage` 标题行，将刷新状态合并至拖动提示行右侧，腾出更多卡片可视空间。
- [039：双语仓库首页与菜单栏用量指南](039-repository-discovery.md)：增加英文 README、原生菜单栏示例与三个专题指南，更新 GitHub About 和 Topics。
- [038：发布 1.2.11](038-release-1.2.11.md)：自动补丁升版为 1.2.11（Build 15），发布结果以 Actions 为准。
- [037：减少后台采集与界面重复更新](037-refresh-performance.md)：缓存并合并 Codex 额度查询，使用文件事件索引读取历史，移除 Claude 两秒轮询和菜单打开全量刷新，Windows 保留控件并合并源事件。
- [036：发布 1.2.10](036-release-1.2.10.md)：自动补丁升版为 1.2.10（Build 14），发布结果以 Actions 为准。
- [035：修复自动版本 PR 跨 Runner XcodeGen 发布契约失败](035-release-contract-xcodegen.md)：将 `AIUsage.xcscheme` 纳入版本 PR 生成白名单并规范跨 XcodeGen 版本元数据差异，同时调整 `release.yml` 在 Tag 检出上先验证再重新生成工程。
- [034：Windows 浮窗轮廓裁剪、原生三角箭头与过渡动效还原度优化](034-windows-floating-fidelity.md)：使用 `SetWindowRgn` 裁剪胶囊与带原生三角箭头的详情卡轮廓，升级 `2.6` DIP 单色前景圆环、`Storyboard` 动效，合并系统托盘为单一应用图标并优化全胶囊跟手拖拽。
- [033：补齐 Windows Release 附件与自动发布](033-windows-release-assets.md)：复用 Windows 验证流程按同一 Tag 构建，双平台成功后共同发布安装包与 SHA-256。
- [032：macOS/Windows 用量统计共享 fixture 与一致性测试](032-shared-usage-fixtures.md)：为 Codex、Claude Code、Kimi Code 建立 15 组匿名共享 fixture 与统一 `expected.json`，统一修复 macOS 7 天历史截断（D1）与 Windows Claude 缓存 Token 口径（D2），双端 15/15 零豁免通过。
- [031：发布 1.2.9](031-release-1.2.9.md)：自动补丁升版为 1.2.9（Build 13），发布结果以 Actions 为准。
- [030：Windows 毛玻璃胶囊浮窗与悬浮详情卡](030-windows-floating-dock.md)：将 Windows 桌面浮窗升级为毛玻璃胶囊 Dock 与联动悬浮详情卡，支持空白区拖拽、悬停切换、固定详情、深浅色毛玻璃适配及核心布局测试。
- [029：发布 1.2.8](029-release-1.2.8.md)：自动补丁升版为 1.2.8（Build 12），发布结果以 Actions 为准。
- [028：显示 Grok 订阅周额度](028-grok-subscription-usage.md)：只读当前 Grok Bot 个人账号缓存，显示共享周额度、重置时间与缓存状态，不将周额度混作 5 小时或 Token。

- [026：新增 Google Antigravity 用量与多分组额度监控](026-antigravity-usage.md)：支持 Antigravity 本地轨迹 Token 增量统计与 Gemini 5h/本周、Argon 本周、Claude/GPT 等多分组额度展示。

- [025：发布 1.2.7](025-release-1.2.7.md)：自动补丁升版为 1.2.7（Build 11），发布结果以 Actions 为准。
- [024：Windows 圆环托盘与桌面浮窗预览](024-windows-rings.md)：新增原生 WinUI 3 工程，任务栏右侧圆环与独立浮窗共用用量状态，提供 Windows CI、自包含预览与隔离验证。

- [023：发布 1.2.6](023-release-1.2.6.md)：自动补丁升版为 1.2.6（Build 10），发布结果以 Actions 为准。
- [022：落实标准开发门禁与受保护分支发布](022-standard-dev-gates.md)：统一 Issue/分支准备记录，检查准备提交顺序和日志编号，采用版本 PR 发布并落实 main 保护。

- [021：发布 1.2.5](021-release-1.2.5.md)：自动补丁升版为 1.2.5（Build 9），发布结果以 Actions 为准。
- [020：精简 README 与技术栈展示](020-simplify-readme.md)：聚焦功能、安装和接入，迁移详细使用说明，增加技术栈徽章与适配明暗主题的 Star 历史曲线。

- [019：发布 1.2.4](019-release-1.2.4.md)：自动补丁升版为 1.2.4（Build 8），发布结果以 Actions 为准。
- [018：发布 1.2.3](018-release-1.2.3.md)：自动补丁升版为 1.2.3（Build 7），发布结果以 Actions 为准。
- [017：独立共用 ISO 日期解析](017-shared-iso-date-parser.md)：Codex、Claude、Kimi 共用独立 ISO 日期解析，保留时区与小数秒兼容及原有解析失败回退。

- [016：合并 Claude 重置推断遍历](016-claude-reset-inference.md)：复用 Claude 短周期与周额度的重置推断遍历，保留原有零值、负值和过期规则。

- [015：复用增量行读取与残行处理](015-incremental-line-reader.md)：复用日志增量行读取，保留各模型的初读与去重策略；失败会重试，尺寸快照外的追加留到下轮。

- [014：MiniMax 标准缓存直接解码 JSON](014-minimax-direct-json.md)：MiniMax 标准缓存响应直接解码 JSON，旧格式扫描独立回退，保留缓存和额度保护。

- [013：集中 Kimi 验证状态并拒绝旧响应](013-kimi-verification-state.md)：Kimi 授权使用明确的验证状态，更换或移除 Key 后旧响应不会恢复连接状态。

- [012：按模型定向刷新](012-targeted-provider-refresh.md)：Claude 文件变化只刷新 Claude；全量刷新与定向刷新共用结果合并，并保留刷新期间的后续请求。

- [011：移除 MiniMax API 授权入口](011-remove-minimax-authorization.md)：移除 MiniMax API Key 与区域验证入口，额度仍由 Desktop 本地缓存刷新；Kimi 授权保留。

- [010：修复 MiniMax 额度缓存刷新](010-minimax-cache-refresh.md)：解析新版 Brotli 与已用百分比字符串，明确周额度无限制，兼容旧明文响应并保留写入中的有效样本。

- [009：修复 Codex 重置后的额度缺失](009-codex-quota-refresh.md)：主动读取官方当前额度，超时回退日志，打开面板刷新并区分已重置和无数据。

- [008：发布 1.2.2](008-release-1.2.2.md)：自动补丁升版为 1.2.2（Build 6），发布结果以 Actions 为准。
- [007：main 自动升版并调用 Release](007-auto-main-release.md)：main 更新后自动增加补丁号与构建号，同步版本记录并原子推送 Tag，再复用 Release 构建和发布；无需额外 Token。
- [006：原生预览导出改为本机显式启用](006-local-preview-export.md)：避免 Intel 托管 runner 的虚拟 GPU 触发 Metal 崩溃，CI 继续执行全部逻辑与菜单圆环图像测试。
- [005：自动构建通用 Release 安装包](005-automated-release-build.md)：Tag 或手动触发版本校验、测试、通用 DMG 构建及 GitHub Release 附件上传，整合原有 Tag 检查。
- [004：导入 standard-dev-flow 完整技能包](004-import-standard-dev-flow.md)：从 `ai_novel_agent` 原样复制四个技能文件并提供本地入口，保留当前项目的 Git 与验证规则。
- [003：液态玻璃界面与模型额度圆环](003-liquid-glass-quota-rings.md)：macOS 26 原生 Liquid Glass、透明度设置、ChatGPT/模型图标外圈显示 5 小时已用额度，并保留无数据和无障碍状态。
- [002：接入 MacEverything 标准化开发流程](002-standard-development-workflow.md)：同步 About 与日志的规则、统一 Make 入口、固定测试语言，以及 Apple Silicon/Intel PR 检查；版本保持 1.2.1（Build 5）。
- [001：修复 Claude Code 旧额度与缺失数据显示](001-claude-quota-refresh.md)：移除已过期额度、按窗口选择有效来源，保留无额度快照时的本地 Token；真实新额度样本尚待验证。

## 变更索引

| # | 类型 | 标题 | 日期 |
| --- | --- | --- | --- |
| [001](001-claude-quota-refresh.md) | bugfix | 修复 Claude Code 旧额度与缺失数据显示 | 2026-11-11 |
| [002](002-standard-development-workflow.md) | workflow | 接入 MacEverything 标准化开发流程 | 2026-11-11 |
| [003](003-liquid-glass-quota-rings.md) | feature | 液态玻璃界面与模型额度圆环 | 2026-11-11 |
| [004](004-import-standard-dev-flow.md) | chore | 导入 standard-dev-flow 完整技能包 | 2026-11-11 |
| [005](005-automated-release-build.md) | chore | 自动构建通用 Release 安装包 | 2026-11-11 |
| [006](006-local-preview-export.md) | test | 原生预览导出改为本机显式启用 | 2026-11-12 |
| [007](007-auto-main-release.md) | chore | main 自动升版并调用 Release | 2026-11-12 |
| [008](008-release-1.2.2.md) | release | 发布 1.2.2 | 2026-11-12 |
| [009](009-codex-quota-refresh.md) | bugfix | 修复 Codex 重置后的额度缺失 | 2026-11-12 |
| [010](010-minimax-cache-refresh.md) | bugfix | 修复 MiniMax 额度缓存刷新 | 2026-11-13 |
| [011](011-remove-minimax-authorization.md) | refactor | 移除 MiniMax API 授权入口 | 2026-11-13 |
| [012](012-targeted-provider-refresh.md) | refactor | 按模型定向刷新 | 2026-11-13 |
| [013](013-kimi-verification-state.md) | bugfix | 集中 Kimi 验证状态并拒绝旧响应 | 2026-11-13 |
| [014](014-minimax-direct-json.md) | refactor | MiniMax 标准缓存直接解码 JSON | 2026-11-13 |
| [015](015-incremental-line-reader.md) | refactor | 复用增量行读取与残行处理 | 2026-11-13 |
| [016](016-claude-reset-inference.md) | refactor | 合并 Claude 重置推断遍历 | 2026-11-13 |
| [017](017-shared-iso-date-parser.md) | refactor | 独立共用 ISO 日期解析 | 2026-11-13 |
| [018](018-release-1.2.3.md) | release | 发布 1.2.3 | 2026-11-12 |
| [019](019-release-1.2.4.md) | release | 发布 1.2.4 | 2026-11-14 |
| [020](020-simplify-readme.md) | docs | 精简 README 与技术栈展示 | 2026-11-14 |
| [021](021-release-1.2.5.md) | release | 发布 1.2.5 | 2026-11-14 |
| [022](022-standard-dev-gates.md) | chore | 落实标准开发门禁与受保护分支发布 | 2026-11-14 |
| [023](023-release-1.2.6.md) | release | 发布 1.2.6 | 2026-11-14 |
| [024](024-windows-rings.md) | feature | Windows 圆环托盘与桌面浮窗预览 | 2026-11-15 |
| [025](025-release-1.2.7.md) | release | 发布 1.2.7 | 2026-11-16 |
| [026](026-antigravity-usage.md) | feature | 新增 Google Antigravity 用量与多分组额度监控 | 2026-11-16 |
| [028](028-grok-subscription-usage.md) | feature | 显示 Grok 订阅周额度 | 2026-11-17 |
| [029](029-release-1.2.8.md) | release | 发布 1.2.8 | 2026-11-16 |
| [030](030-windows-floating-dock.md) | feature | Windows 毛玻璃胶囊浮窗与悬浮详情卡 | 2026-11-22 |
| [031](031-release-1.2.9.md) | release | 发布 1.2.9 | 2026-11-23 |
| [032](032-shared-usage-fixtures.md) | refactor | macOS/Windows 用量统计共享 fixture 与一致性测试 | 2026-11-24 |
| [033](033-windows-release-assets.md) | bugfix | 补齐 Windows Release 附件与自动发布 | 2026-11-17 |
| [034](034-windows-floating-fidelity.md) | feature | Windows 浮窗轮廓裁剪、原生三角箭头与过渡动效还原度优化 | 2026-11-23 |
| [035](035-release-contract-xcodegen.md) | bugfix | 修复自动版本 PR 跨 Runner XcodeGen 发布契约失败 | 2026-11-27 |
| [036](036-release-1.2.10.md) | release | 发布 1.2.10 | 2026-11-27 |
| [037](037-refresh-performance.md) | bugfix | 减少后台采集与界面重复更新 | 2026-11-30 |
| [038](038-release-1.2.11.md) | release | 发布 1.2.11 | 2026-12-01 |
| [039](039-repository-discovery.md) | docs | 双语仓库首页与菜单栏用量指南 | 2026-12-13 |
| [040](040-compact-menubar-header.md) | feature | 精简 macOS 菜单栏弹窗顶部区域布局 | 2026-12-14 |
| [041](041-release-1.2.12.md) | release | 发布 1.2.12 | 2026-12-14 |
| [042](042-claude-desktop-cache-quota.md) | bugfix | 修复 Claude Desktop 停更 plan-usage-history 后额度显示过期/缺失 | 2026-12-28 |
| [043](043-release-1.2.13.md) | release | 发布 1.2.13 | 2026-12-28 |
