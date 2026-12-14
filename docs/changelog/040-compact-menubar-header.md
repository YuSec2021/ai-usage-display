# 040：精简 macOS 菜单栏弹窗顶部区域布局

日期：2026-12-14
关联：[Issue #54](https://github.com/YuSec2021/ai-usage-display/issues/54)

- 移除 `MenuBarView` 顶部独立的 `AI Usage` 标题行，为用量卡片列表腾出更多垂直可视空间。
- 新增 `MenuBarTopBarState`，将刷新指示器（`ProgressView`）与最近更新时间标签（`✓ 刚刚更新`）下移至拖动排序提示行右侧，合并为单行紧凑状态栏并与卡片左右边缘对齐。
- 单模型或未选模型时自动隐藏拖动提示并保留右上角刷新状态；既无多模型也无刷新态时不渲染多余空行。
- 在 `PresentationTests` 中补充 `testMenuBarTopBarStateCombinesReorderHintAndRefreshStatus` 单元测试，覆盖多模型、单模型、空模型与刷新中状态。
- 同步更新 `SettingsView` About 版本说明与变更记录。

验证说明：通过 `make verify`（含 `check-process`、`WorkflowTests`、`xcodebuild test` 与构建产物版本校验）。本次未在真实桌面弹窗中执行人工交互截图验收，也未触发真实账户额度刷新。版本保持 1.2.11（Build 15），开发分支不手动升版。
