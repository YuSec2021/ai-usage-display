# 优化 macOS 菜单栏弹窗顶部区域布局，移除标题行并合并状态与拖动提示

## 基本信息

- Issue：https://github.com/YuSec2021/ai-usage-display/issues/54
- 类型：`type/feature`
- 状态：待实施
- 工作分支：`codex/issue-54-compact-menubar-header`
- 负责人：YuSec
- 设计或产出文档：`docs/design/issue-54-compact-menubar-header.md`

## 背景

macOS 菜单栏弹窗顶部原有的 `AI Usage` 标题行与右侧刷新状态（`✓ 刚刚更新` / 刷新中指示器）单独占用顶部空间，其下方列表首行又单独占一行展示 `↕ 上下拖动卡片可调整显示顺序`，导致顶部出现冗余留白并压缩了用量卡片的可视区域。

## 目标

- 移除 `MenuBarView` 顶部独立的 `AI Usage` 标题行，让弹窗首屏更紧凑。
- 将刷新状态（`ProgressView` 与 `✓ 刚刚更新`）下移至拖动提示行右侧，形成单行紧凑状态栏并与卡片边缘对齐。
- 补充 `MenuBarTopBarState` 单元测试，覆盖多模型、单模型、未选模型、刷新中及初始未刷新场景。
- 同步更新 About 版本说明与变更记录，并通过 `make verify`。

## 非目标

- 不改动弹窗宽高、底部操作栏、卡片内部排版及拖拽排序算法。
- 不改动 Windows 客户端界面。

## 根因说明

N/A — 当前类型为 `type/feature`，不需要根因说明。

## 验收标准

- [ ] `MenuBarView` 移除独立的 `AI Usage` 顶部标题行。
- [ ] 当显示多张卡片时，左侧显示拖动提示、右侧同行显示刷新状态（刷新中或最近更新时间）。
- [ ] 当仅显示 0 或 1 张卡片时，隐藏拖动提示但保留右侧刷新状态；若既无拖动提示也无刷新状态，则不渲染多余空行。
- [ ] `PresentationTests` 新增对应单元测试并全部通过。
- [ ] `SettingsView` About 版本说明、`CHANGELOG.md` 及 `docs/changelog/` 已同步更新，且 `make verify` 通过。

## 模块拆解

| 模块 / 路径 | 修改内容 | 依赖 | 完成条件 |
|---|---|---|---|
| `Sources/AIUsage/Views/MenuBarView.swift` | 移除独立 `header`，新增 `MenuBarTopBarState` 并在卡片列表顶部渲染合并后的单行状态栏 | `UsageStore`、`UsageFormatting`、`L10n` | 编译通过，布局满足所有状态展示要求 |
| `Tests/AIUsageTests/PresentationTests.swift` | 为 `MenuBarTopBarState` 添加单元测试 | `AIUsage` | `make test` 全量通过 |
| `Sources/AIUsage/Views/SettingsView.swift`、`CHANGELOG.md`、`docs/changelog/` | 更新 About 版本说明、新增编号变更记录并更新索引与未发布摘要 | 代码与测试完成 | `make verify` 全量通过 |

## 风险、假设与待决策项

- 风险：单行合并后若中英文拖动提示与更新时间文本同时较长，可能在 390pt 宽度下出现换行；通过 `.lineLimit(1)` 与 `.caption` 字体及弹性 `Spacer(minLength: 8)` 控制单行显示。
- 假设：弹窗宽度维持 390pt，且用户通过菜单栏图标打开弹窗时无需顶部再重复展示应用名 `AI Usage`。
- 待决策：N/A — 无阻塞项。

## 验证计划

- 自动验证：运行 `make check-prepare` 验证准备门禁；实施完成后运行 `make verify`（含 `check-process`、Python 工作流测试、Swift 单元测试与构建产物版本校验）。
- 人工验证：对照用户提供的菜单栏弹窗截图确认顶部布局紧凑性与对齐关系；未在真实桌面弹窗中截图验证时，在变更记录和交付说明中明确记录。
- 埋点与可观测性：N/A — 本地桌面菜单栏应用无埋点或远端遥测。
- 发布与回滚：通过 PR 合入 `main` 后由 `Automatic release` 自动升版发布；如有问题可直接 revert 对应 PR。

## 完成定义

- [ ] 设计和拆解与最终实现一致。
- [ ] 所有验收标准已完成。
- [ ] 必要测试、评测、构建和审查已通过。
- [ ] 文档、埋点、迁移、发布及回滚事项已处理或明确标记不适用。
