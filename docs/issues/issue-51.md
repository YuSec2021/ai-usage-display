# 更新仓库展示与 AI 编程工具用量指南

## 基本信息

- Issue：https://github.com/YuSec2021/ai-usage-display/issues/51
- 类型：`type/docs`
- 状态：待实施
- 工作分支：`codex/issue-51-repo-discovery`
- 负责人：项目维护团队
- 设计或产出文档：N/A — 当前类型不需要设计。

## 背景

对外推广前更新 GitHub 首页，方便通过 Kimi Code、Claude Code、Codex 等用量查询找到项目。现有中文首页缺少语言切换、原生界面图和按接入问题组织的专题指南。以已提供的英文章节及三篇指南为底稿，核对当前源码、使用手册和 Windows 预览边界。

## 目标

- 更新 GitHub 描述与十个 Topics，统一对外名称为 AI Usage (ai-usage-display)。
- 为中英文 README 增加英文摘要、语言切换、菜单栏图像和专题指南入口。
- 优先发布 Kimi Code 用量菜单栏指南，并新增 Claude Code 菜单栏与无需手动输入 API Key 的接入指南。

## 非目标

- X 推广、应用功能变更及手工升版。可选 Pages 留待后续。

## 根因说明

N/A — 当前类型不需要根因说明。

## 验收标准

- [ ] GitHub About 描述列出六个 macOS 数据源，明确 Windows 预览的范围，保留已有相关 Topics。
- [ ] 中英文 README 互链，标题和摘要符合要求，首屏包含原生菜单栏界面图。
- [ ] 三篇指南开头直接回答查询；Kimi Code 指南清楚区分本地 Token 和需要 Key 的额度，Claude Code 指明 status line，免 Key 指南解释登录及接入条件。
- [ ] 同步 About 版本说明与三处变更日志索引，保持版本由原有配置提供。通过本地验证与 PR 双架构检查后按保护规则合入。

## 模块拆解

| 模块 / 路径 | 修改内容 | 依赖 | 完成条件 |
| --- | --- | --- | --- |
| GitHub About | 描述及十个 Topics | GitHub 设置权限 | 仓库公开页可见，Windows 预览范围准确 |
| README.md、README_EN.md、docs/guides、docs/USAGE.md、assets/screenshots | 双语首页、菜单栏图、专题指南及入口；纠正已过期的 Codex 打开面板即刷新描述 | 当前实现、用户提供稿件、原生匿名 fixture 导出 | 链接有效、图片可读、接入条件与源码一致 |
| SettingsView.swift、docs/changelog、CHANGELOG.md | 同步 About 与编号变更记录 | 上述交付 | make verify 通过，版本配置与行为匹配 |

## 风险、假设与待决策项

- 风险：把本地 Token 历史写成套餐额度、把 macOS 数据源写成 Windows 支持、将示例图误读为真实账号数据。
- 假设：使用匿名 fixture 渲染当前原生组件作为公开图库。
- 待决策：N/A — 无文档实施阻塞项。

## 验证计划

- 自动验证：执行 make check-prepare、make verify、相对路径校验和 git diff --check；PR 执行双架构检查。
- 人工验证：检查渲染图及 README 首屏，核对使用指南、provider 与测试里的登录、凭证、窗口和刷新条件，校验 GitHub 元数据。
- 埋点与可观测性：N/A — 文档和 About 文案更新，无运行指标变更。
- 发布与回滚：遵循受保护 main 的 PR 与自动发布流程；必要时通过回退 PR 恢复文档，仓库元数据可在设置恢复。

## 完成定义

- [ ] 验收标准和路径与实际交付一致。
- [ ] 公开元数据、文档链接和原生截图已核对。
- [ ] 必需验证已通过；交互 UI 和真实账户额度验证范围已记录。
