# 037：减少后台采集与界面重复更新

日期：2026-11-30

关联：[Issue #48](https://github.com/YuSec2021/ai-usage-display/issues/48)，准备材料见 [issue-48.md](../issues/issue-48.md)。

## 问题与结果

后台刷新把额度读取、历史检查与界面更新绑定在一起，Codex 每轮启动进程，日志正文虽已增量解析，目录仍被反复枚举；Windows 每五秒重建页面和浮窗圆环。

- Codex 客户端复用同一缓存实例，成功查询缓存 60 秒，进行中请求共享；失败按 30/60/120/240 秒退避，CLI 未安装时 60 秒后再检测。缓存命中保留真实采样时间，失败保留上次有效样本。仍使用有界短生命周期 app-server，未引入常驻连接。
- macOS 后台日志和 MiniMax 缓存通过 FSEvents 维护文件元数据索引。启动与事件丢失时可重建，普通文件事件只更新对应路径；目录变化只检查相应子树。处理原子替换、重命名、删除、启动后创建目录及系统路径别名。
- 独立调用 provider.load() 保留同步发现文件的既有语义；应用调度通过 loadUsingFileEvents() 使用事件索引。显式读取不需要等待系统事件，后台不再周期枚举历史树。Claude 快照更新仍重算展示窗口和内存历史，但不扫描 transcript 目录。Codex/Claude 逐行复用 actor 内 decoder。
- Claude 两秒快照轮询改为文件事件；固定一秒窗口合并相关来源，持续写入不会无限延后。后台更新不切换刷新动画；相同 snapshots/history 不重新发布，lastRefresh 仅在数据改变时更新。
- 打开菜单只展示已有数据；手动刷新仍保留。菜单栏按实际绘制输入缓存最后一张图像，并在额度到期时单独触发显示更新，避免重复分配图像及额外的周期图像重建。
- Windows Core 使用 watcher 失效的路径索引与 provider 范围请求，进行中事件合并，连续刷新至少相隔一秒。相同业务结果不触发 Changed，空数据不再用当前时间制造变化。
- Windows 主窗口保留页面与图表控件，浮窗保留 provider 圆环与事件处理器；数据或到期状态改变才更新绘制部分，provider 顺序或页面结构变化才重新布局。浮窗尺寸不变不重复 Resize/区域裁剪，详情倒计时更新跳过图像与画刷创建，托盘提示不变时跳过系统通知。

## 验证

- 准备提交 `091ec1f`，`make check-prepare` 通过。
- `make generate` 已执行并同步生成工程；未修改 project.yml 的版本配置，XcodeGen 产生的元数据差异随工程保存。
- 新增假 CLI 并发/缓存/失败退避、相同数据发布、圆环图像复用、真实 FSEvents 增量索引、晚创建目录/重命名/删除/原子替换测试；全部 provider 使用临时 fixture，不读取真实日志或凭证。
- Swift 最新相关测试：97 项、1 项按既有配置跳过、0 失败；Windows Core 最新相关测试：47 项、0 失败。`make verify` 已通过：41 项流程测试、97 项 Swift 测试（1 项原有预览跳过）、构建后版本检查通过。
- 使用临时 XAML 字段声明和真实 WinUI 引用完成全部 Windows C# 源码类型编译（0 警告、0 错误），该检查不代替真实 XAML 编译。
- macOS 上尝试 Windows 原生构建时，WinUI XAML 编译器未生成 output.json；随后原生 Windows CI 已通过构建、打包、解压便携包、托盘与 collector 烟雾检查。
- [PR #49](https://github.com/YuSec2021/ai-usage-display/pull/49) 首轮 CI：提交 8454ec3 的 [Apple Silicon / Intel 双架构检查](https://github.com/YuSec2021/ai-usage-display/actions/runs/46401305294)与 [Windows x64 原生验证](https://github.com/YuSec2021/ai-usage-display/actions/runs/46401305366)均成功。后续文档补记提交以各自 CI 状态为准。

## 未验证与发布

未运行 Instruments/Windows CPU 性能对比，未读取真实额度、未进行真实菜单/Windows 浮窗人工交互验收；Windows 匿名 fixture 的原生构建与烟雾已由 CI 验证。尚不能宣称具体 CPU 降幅。原生组件预览仍按既有 GPU 配置跳过。FSEvents 注册失败时回退到周期发现；该降级路径仍会枚举目录。

开发分支保留 1.2.10（Build 14）；不替换已安装应用。后续通过 PR 与既有 Automatic release 流程发布，不直接合并 main、升版或覆盖 Tag。
