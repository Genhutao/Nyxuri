# Shell 启动与资源归属

> 本页说明当前启动路径和资源 owner；运行状态以容器日志、`shell metrics` 和消费者生命周期测试为准，静态声明不代表已实例化。

## 启动路径

1. `nyxuri-shell` 配置导入路径，计算 QML/JS/qmldir/manifest.toml 内容及 qs 可执行文件身份，选择独立编译缓存。版本身份以可执行文件内容、路径和 stat 为准，不再为版本号额外启动 Qt 进程。
2. `shell.qml` 注册展示池和服务池。import 只做类型注册，不等于实例化插件窗口；设置诊断经 ActionGateway.settingsHost 的窄接口读取，不额外导入整套设置 UI。
3. `PluginRegistry` 扫描插件 manifest；`StateProjection.primed` 之后，宿主 Repeater/Loader 按账本装配五类插槽。未启用插件保持 Loader inactive。
4. `IPC_READY` 是 IPC 就绪标记；真实首帧由窗口 `frameSwapped` 报告。两者分别计时，不将 callLater 标记当作实际呈现。
5. `ShellStartupService` 在真实首帧后逐个执行后台队列。FontService 的字体角色同步可用，设置用选项列表排在首帧后构建。

## 可选能力与资源释放

- `ThemeService` 检查驱动的区域模糊能力，再把 `BlurService.enabled` 传给 `Appearance`。初始值关闭。只有实际提交过模糊区域的窗口才需要清理 `BackgroundEffect`，否则读取附着属性本身就会在不支持该协议的合成器上产生告警。
- `WallpaperColorPicker` 保留会话句柄，打开时才装载窗口、画布与色块。父窗口关闭或会话失效时取消草稿。关掉侧栏常驻选项后，即使首帧已完成预热，未显示的角色也会在收起动画结束后卸载。
- 亮度控件依赖 `BrightnessService.available`。系统背光或 DDC 返回有效读数前，界面显示不可用并拒绝写入。0% 是有效值。系统能识别内屏连接器时，不把内屏背光套用到缺少 DDC 的外屏。

## 资源归属

| 资源 | Owner | 创建或运行条件 | 回收条件 |
| --- | --- | --- | --- |
| 插件入口 Loader | shell.qml | 账本启用且满足插槽仲裁 | 单元关闭；锁屏持有例外 |
| 天气 backend、预测模型、请求和刷新 Timer | WeatherService / WeatherBackend | 至少一个消费者租约 | 最后一个租约释放，Loader 销毁 backend |
| CPU、内存、磁盘 stream | SystemMonitorService | 消费者请求模块 | 最后一个相应模块消费者离开 |
| Bar 资源订阅 | ResourceUsageMonitor | 目标和所属窗口可见 | 隐藏或销毁；多屏实例使用独立 owner |
| Dock 应用列表和窗口映射 | DockService / DockSurface / DockApps | 组件构造完成后建立首个模型，配置晚到时再更新。每屏仅当前方向接入模型 | 切换方向或停用 Dock 时释放旧模型。自动隐藏时保留模型，用于计算边缘唤起区域尺寸 |
| 字体选项列表 | FontService | 首帧后后台任务，或早期显式选字体 | 单例生命周期；不重复枚举初始字体 |
| Spotlight 结果树 | LauncherWindow.resultsLoader | 开窗或关闭动画尚未结束 | 关闭动画结束后卸载；重开重新创建 |
| Spotlight 算式请求 | CalculatorBackend | 显式算式且面板可用 | 修改输入、离开计算模式或关闭面板即销毁进程并停表 |
| 剪贴板检索索引与便签 | ClipboardWindow / ClipboardMasonryView | 显示历史时创建检索行，按视口与缓冲区增减便签 | 遮蔽、关窗或切换布局时回收视图，关窗与遮蔽清空检索行 |
| 剪贴板批量解码 | ClipboardBatchBackend | 确认多选复制后才创建只读进程 | 取消、超时、遮蔽、关窗或结果就绪时销毁 |
| 媒体位置 Timer | MediaService | 有位置消费者、支持位置且播放中 | 暂停或最后位置消费者离开 |
| 歌词 tick / 校准 | LyricsService | 页面 active、媒体播放；tick 另需歌词存在 | 页面退出、暂停或销毁 |
| Cava | 域内媒体 backend | 可见消费者需要音频谱 | 无消费者或停播 |
| 日志目录与轮转 | LogService | 首次 flush | 短进程退出，不在构造时单独 mkdir |
| 应用使用历史 | SpotlightAppUsage | 启动器访问历史或从 Dock 启动应用时读取。Dock 不订阅历史变动 | 读取期间新增的启动记录在读取完成后合并，首次保存才创建目录 |
| 配置分层加载与覆写写回 | ConfigService | 启动探测用户 `config.toml`、`conf.d/*.toml` 与 `overrides.toml`（必要时触发旧 JSON 吸收） | 仅写 `~/.local/state/nyxuri/overrides.toml`（diff-only）；解析出错保持只读降级 |
| 运行时会话状态 | SessionState | 首次读写 `~/.local/state/nyxuri/session.toml`（`dnd` / `idle.inhibited` / 卡片布局 / 近期色板） | 随服务生命周期析构并停表 |
| Niri IPC / 版本探测 | NiriDriver | 原版 Niri 能力存在 | 断连、超时或服务销毁 |

## 观察方式

`ShellStartupService.qmlCensus()` 记录宿主 Loader 当前 active、loaded、status，以及显式登记的 Timer/Process/FileView/Connections。Canvas、纹理和 layer 没有统一的运行时枚举接口，缺失值保留为 null，不写成零。

静态清单可以在宿主生成，不启动图形环境：

```bash
python3 shell/scripts/dev/inventory/resource_inventory.py --root shell --format json --output /tmp/resources.json
python3 shell/scripts/dev/inventory/singleton_inventory.py --root shell --format json --output /tmp/singletons.json
python3 shell/scripts/dev/inventory/model_cache_inventory.py --root shell --format json --output /tmp/models.json
```

真实内存、CPU、首帧与回收必须走 [容器基准](development.md)。完整验收条件见 [性能计划](performance-plan.md)；不根据对象声明数量推断收益。
