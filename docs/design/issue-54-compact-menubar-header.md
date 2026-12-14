# macOS 菜单栏弹窗顶部区域紧凑化：模块设计

## 1. 基本信息

- ISSUE：https://github.com/YuSec2021/ai-usage-display/issues/54
- 状态：已确认
- 负责人：YuSec
- 更新日期：2026-12-14

## 2. 背景与目标

### 背景

当前 macOS 菜单栏弹窗（`Sources/AIUsage/Views/MenuBarView.swift`）顶部存在独立的标题栏 `header`，左侧显示固定应用名 `AI Usage`，右侧显示刷新状态（`ProgressView` 或 `✓ 刚刚更新`），并带有上下 14pt 内边距。其下方列表首行又单独占一行显示 `↕ 上下拖动卡片可调整显示顺序`，右侧大片留白。这导致弹窗顶部双行冗余，在 640pt 固定高度的弹窗中压缩了下方用量卡片的可视空间。

### 目标

- 移除 `MenuBarView` 顶部独立的 `AI Usage` 标题行，为用量卡片释放约 44pt 垂直可视空间。
- 将刷新状态（刷新中的 `ProgressView` 与最近更新时间标签 `✓ 刚刚更新`）下移至拖动提示行右侧，合并为单行紧凑状态栏，与下方卡片左右边缘对齐。
- 保持单模型、多模型、未选模型、刷新中及尚未刷新等所有状态下的显示正确性，不出现空行占位或状态丢失。
- 提取可测试的顶部状态栏展示逻辑并在 `PresentationTests` 中补充回归测试。

### 非目标

- 不修改弹窗尺寸（`390 × 640`）、底部工具栏 `footer`、卡片内部视觉样式（`ProviderCard`）以及卡片拖拽排序交互逻辑。
- 不修改 Windows 端界面与逻辑。
- 不修改菜单栏图标无障碍标签（`MenuBarLabel` 中的 `AI Usage` 保持不变）。

## 3. 现状与约束

- 必须遵守的 ADR / 规范：根目录 `AGENTS.md`、`.agents/skills/standard-dev-flow/SKILL.md` 及 `docs/DEVELOPMENT.md`。
- 外部依赖与权限：无新增外部依赖；沿用现有 SwiftUI / AppKit 与本地化能力 `L10n`、`UsageFormatting`。

## 4. 复用声明

- 仓库是否已有该能力：部分已有，仓库已有 `UsageFormatting.updatedDescription(_:)` 格式化更新时间文案、既有 `MenuBarView` 拖动排序提示和刷新态展示组件，以及 `PresentationTests` 展示层单元测试体系。
- 搜过什么关键词：`MenuBarView`、`上下拖动卡片可调整显示顺序`、`Drag cards vertically`、`刚刚更新`、`updatedDescription`、`AI Usage`。
- 看过哪些既有实现：`Sources/AIUsage/Views/MenuBarView.swift`（主布局与 `header`）、`Sources/AIUsage/Services/Formatting.swift`（`UsageFormatting.updatedDescription`）、`Tests/AIUsageTests/PresentationTests.swift`（展示层单元测试）。
- 为什么不能复用：现有 `MenuBarView.header` 将标题行与刷新状态硬编码在 `ScrollView` 外部独立一行，且拖动提示直接内联在 `ScrollView` 列表首行，未合并为统一顶部状态栏，因此需要调整 `MenuBarView` 布局并抽出轻量状态判断结构体复用现有 `UsageFormatting.updatedDescription(_:)` 与 `L10n.text(...)`。

## 5. 方案

### 核心流程

1. 移除 `MenuBarView` 顶部独立的 `header` 视图。
2. 在 `MenuBarView` 中新增纯值类型 `MenuBarTopBarState`（依据 `displayedProviderCount`、`isRefreshing`、`lastRefresh` 计算是否显示拖动提示、是否显示刷新态以及整行是否可见）：
   - `showsReorderHint`: `displayedProviderCount > 1`
   - `refreshDisplay`: `.refreshing`（当 `isRefreshing == true`）、`.updated(Date)`（当 `isRefreshing == false` 且 `lastRefresh != nil`）、`.none`
   - `isVisible`: `showsReorderHint || refreshDisplay != .none`
3. 在 `ScrollView` 内部 `VStack(spacing: 12)` 顶部渲染合并后的单行 `topStatusBar`（仅在 `topBarState.isVisible` 为 `true` 时渲染）：
   - `HStack(alignment: .center, spacing: 8)`：
     - 左侧：当 `showsReorderHint` 为 `true` 时渲染 `Label(L10n.text("上下拖动卡片可调整显示顺序", "Drag cards vertically to reorder"), systemImage: "arrow.up.arrow.down")`，字体 `.caption`、前景色 `.secondary`、`.lineLimit(1)`。
     - 中间：`Spacer(minLength: 8)`，确保仅有右侧刷新状态时仍靠右对齐。
     - 右侧：复用原刷新指示逻辑，`.refreshing` 显示 `ProgressView().controlSize(.small)`，`.updated(date)` 显示 `Label(UsageFormatting.updatedDescription(date), systemImage: "checkmark.circle.fill")`（`.font(.caption)`、`.foregroundStyle(.secondary)`、`.labelStyle(.titleAndIcon)`、`.lineLimit(1)`）。

### 接口与数据

N/A — 无公共 API、持久化字段或数据格式变化；`MenuBarTopBarState` 为模块内部展示状态辅助类型。

### 受影响模块

| 模块 / 路径 | 修改内容 | 调用方或依赖 | 验证方式 |
|---|---|---|---|
| `Sources/AIUsage/Views/MenuBarView.swift` | 移除 `header` 标题行，新增 `MenuBarTopBarState` 并将刷新状态合并至拖动提示行右侧 | `AIUsageApp`（MenuBarExtra）、`UsageStore`、`UsageFormatting`、`L10n` | `make verify`（含构建与单元测试） |
| `Tests/AIUsageTests/PresentationTests.swift` | 新增 `MenuBarTopBarState` 单元测试覆盖多模型、单模型、空模型、刷新中及初始空态 | `AIUsage` 模块 | `make test` |
| `Sources/AIUsage/Views/SettingsView.swift`、`CHANGELOG.md`、`docs/changelog/` | 同步更新 About 版本说明与编号变更记录 | 发布与更新检查脚本 `make check-process` | `make check-process` / `make verify` |

## 6. 异常、安全与兼容性

- 失败处理：当 `lastRefresh == nil` 且未刷新时，右侧不显示更新时间标签；若同时只有 0 或 1 个已选模型，整行隐藏不产生多余空白。
- 安全与隐私：N/A — 纯本地 UI 布局调整，不涉及凭证、网络请求或日志读取。
- 兼容与迁移：N/A — 不修改本地存储键与数据结构；如需回滚只需恢复 `MenuBarView.swift` 顶部 `header` 结构即可。

## 7. 可观测性与埋点

N/A — 本项目为本地桌面菜单栏工具，不采集遥测或埋点事件。

## 8. 验证与发布

- 自动验证：运行 `make check-prepare`、`make verify`（包含 `check-process`、WorkflowTests、Swift 单元测试与构建产物版本核验）。
- 人工验证：截图视觉对照及本地运行菜单栏弹窗人工检查（若自动化环境未执行真实 GUI 截图验收，将在变更记录与交付说明中如实注明）。
- 发布与回滚：按受保护分支 PR 流程合入 `main`，由 `Automatic release` 走版本 PR 自动升版与发布；出现异常时可直接 revert PR 回滚。

## 9. 待决策项

N/A — 无待决策项，用户已明确确认移除 `AI Usage` 标题行并将刷新状态下移至拖动提示行右侧。
