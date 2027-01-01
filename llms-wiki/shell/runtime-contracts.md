# Nyxuri Shell 运行时与微内核契约

> 本页是 Nyxuri Shell 微内核宿主、几何插槽与 Quickshell 运行时平台约束契约，以 `shell/` 源码与 `tests/shell/` 为准。

## 微内核宿主与五大几何插槽

Shell 宿主（`shell/shell.qml`）保持极致精简，只承担：装配（`SlotHost`）、动作网关（`ActionGateway`，含 `executeIntent` 跨域意图路由）、合成器驱动面（`CompositorDriver` 单例投影 + `shell/plugins/<compositor>/Driver.qml` 插件实现，按会话单选挂载 `niri` / `umbriel`）、主题代币（`ThemeTokens` / `ThemeService`）与账本投影（`StateProjection`）。

内核侧三条不变量（同一账本、单一事件通道、点分 ID）见 [plugin-model](../plugin-model.md) §6。

- **五大几何插槽**：所有 Shell 插件（一方 `shell/plugins/<domain>/`，三方 `~/.local/share/nyxuri/plugins/<id>/`）向 5 种插槽声明挂载：
  - `edge`：bar / dock
  - `overlay`：launcher / lock / settings / clipboard / regionselector（`power` 的会话面板与 `power-menu` IPC 经其 `overlay` entry 提供）
  - `drawer`：sidebars
  - `surface:desktop`：desktopcards / wallpaper（`desktopwidgets` 已外迁至 [nyxuri-plugins](https://github.com/ech678/nyxuri-plugins)）
  - `popup:notification`：notifications
  - 岛（island）并入 `shell.bar` 作为布局部件（`plugins/bar/island/`，门控 `islandInLayout`），不再是独立单元。
- **插件注册表**：插槽归属声明在插件自己的 `manifest.toml`（`kinds` + `[entryPoints]`），由 `services/PluginRegistry.qml` 运行时读取聚合（Fork & Trim 自 Omarchy，保留守护三件套；扫描改为 `shell/scripts/system/plugin-scan.sh` 的十六进制帧协议 + `PluginScanProtocol.js` 解析/根校验/接收过滤，manifest 文本无法伪造帧；删除 `shell.json` 开关逻辑）。除 `units`/`toggles`/`settingsRoutes`/`settingsAnchors`/`actions` 外，还派生 `tools`（`[[tools]]`）、`barWidgets`（`[barWidget]`/`[[barWidgets]]`，每行一个 widget）、`sidebarPanels`（`[sidebar]`/`[[sidebars]]`，每面板一行）、`compositorPlugins`（`category="compositor"` + `[compositor].session`）；`units` 行带 `dependencies`、`service`、`sourceRevision`，按依赖拓扑 `mountDepth` 再 `(order, id, kind)` 排序；第三方记录按 `(order,id)` 过 `PluginHostContract` 冲突校验（含依赖/工具/bar widget/sidebar/action/handler），冲突整插件拒收进 `failedPlugins`。三方 id 须为合法叶名（裸名或 reverse-DNS，`shell.` / `nyxuri.` 保留；`bar-widget` 插件 id 必须含 `.`；`sidebar` 单面板形态插件 id 必须含 `.`，`[[sidebars]]` 多面板形态允许裸插件 id 但每个面板 id 必须命名空间且以插件 id 为前缀），同步由 `tests/shell/plugins/test_plugin_manifests.py` 强校验。
- **数据驱动装载与槽仲裁**：`shell.qml` 不按名实例化单元组件，由 `Repeater + Loader` 依目录装配，`active` 只读 `StateProjection` 且以 `primed`（首次账本吸收落定）为闸门——禁用单元冷启动零实例化、零读文件、不闪挂。`dependencySettled` 额外等待被依赖 Shell 单元挂载就绪；`hotReloading`/`serviceRestarting` 一次性卸载/重挂触发 `Loader` 重实例化；`ServiceHealth` 按 `[service]` 契约监督 service 单元（`maxRestarts`/`backoffMs` 可配，状态进诊断 `services[]`）；`bar-widget` 与 `sidebar` 单元不进 `units`，分别由 `BarWidgetRegistry`/`SidebarHostWindow` 装载。`Loader.active = false` 即销毁实例并注销 Process/Timer/Socket/回调。槽仲裁按 `kind` 与完整 `unitId` 执行：`shell.lock` 持有期间禁卸载（延迟至解锁）；`shell.bar` 启用且 `islandInLayout` 打开期间，`popup:notification` 行让位；`category="compositor"` 仅挂载 `CompositorSession.resolve` 选中当前会话的驱动。其余 `modelData.id`/`unit.id` 特判已清除；宿主不再直接装载插件文件（`ShortcutMap.qml` 等宿主能力面在 `services/`），跨插件动态装载由 ARCH002 禁止。
- **单一开关真相**：Shell 永不直写账本。开关只经 `UnitControlService` 派发 `nyxuri on/off <unitId>`（一方 `shell.<domain>`，三方全名），UI 不乐观翻转——`unit-changed`（`qs ipc call unit reload`，宿主 `IpcHandler target: "unit"`）到达后由 `StateProjection` 重投影（读顶层 `plugins` 键）。账本无记录时：一方 `shell.*` 默认启用，**第三方插件默认关闭**（严格遵循 S1 安装不自动执行契约）；账本损坏 = 全启用降级 + 诊断横幅。外观轴归 `PersonalizationConfig`，与开关轴正交。
- **单元自有 IPC 与通用意图派发**：业务 IPC surface 归各自单元（lock / spotlight / power-menu / control-center / settings / island / clipboard / sidebar），宿主只保留通用面（unit / plugin / shell / theme / shortcut-map / wallpaper / super-key）；`plugin` 提供 `rescan`（重扫 → 第三方与一方 `shell/plugins/**` QML 源热重载）与 `revision`；宿主 QML 变更由开发期 `shell/scripts/dev/hot-reload.sh` 走 restart 路径。`ActionGateway.executeIntent` 优先走内存注册 handler（`registerIntentHandler`）：宿主注册 `shortcut-map`，wallpaper 插件注册 `wallpaper`，`SpotlightCatalog.actionExecutor` 直接指向 `ActionGateway.executeIntent`；未命中时通过参数数组兜底派发 `nyxuri-shell --ipc <target> <method> [args…]`，第三方 `[[actions]]` 零宿主改动即可在 Spotlight 触发。第三方 `[[actions]]`/settings 的全局 id、alias 与 target 冲突由 Host Contract 在安装/更新与运行期拒绝；`ActionGateway.executeIntent` 宿主分支只保留安全/会话等显式意图，其余走 handler 或通用 IPC。`super-key`（`down`/`up`/`state`）是 held-Super 显露的生产者入口：声明 `[compositor].capabilities = ["super-key-a11y"]` 的会话（当前 niri）由 `SuperKeyService` 监听 a11y keyboard monitor 直接写 `GlobalStates.superDown`；未声明能力的合成器（Umbriel/外部）经 `shell-action.sh super-down|super-up` → `nyxuri-shell --action` 调用此入口。宿主能力面（`ActionGateway.<role>Host`）由提供插件根自注册并在销毁时清理，清单见 [extending](extending.md)。
- **第三方侧栏面板**：`kinds=["sidebar"]` 的插件由 `SidebarHostWindow.extensionPanels` 以 `file://` 装载，注入 `roleId`/`panelWidth`/`panelScreen`；`WidgetState.refreshExtensionRoles` 把 `PluginRegistry.sidebarPanels` 注入 `SidebarPolicy.setExtensionRoles`（与一方角色共用同边互斥、关闭、状态投影与 `sidebar` IPC target），禁用/卸载时面板与状态自动回收；扩展角色无设置位置选择器与 overview mask 槽位。
- **共享层与插件独立 i18n**：`shell.qml` 顶层闭包保证 `qs.commons` / `qs.commons.cards` / `qs.commons.cards.cookieclock` / `qs.commons.i18n` / `qs.ui` / `qs.ui.m3` / `qs.ui.preferences` / `qs.ui.legacy` / `qs.services` / `qs.services.cards` 对树外 `file://` 插件稳定可见。插件可在自身目录携带 `i18n/<lang>.toml`，由 `PluginRegistry` 单次扫描并经 `I18nService` 增量合并至全局词典（`Translations.mergeTranslations`）。

## 页面交接与合成器动效

`ActionGateway.requestSettingsOpen(pageId, originEdge)` 和 `requestSettingsSearch(searchId, originEdge)`
可选传入来源边。支持 `left`、`right`、`bottom`、`top`，省略或无效时取顶部。设置宿主在异步加载期间只保存方向，
不保存上一窗口、截图或全局指针坐标。底部启动器传底边，快捷设置和天气入口传所在侧栏的边。

快捷设置用 `QuickDetailHost` 暂留交接中的旧页，只有当前已请求页面可接收输入和更新服务。
详情卡用展开进度控制存续，布局完成后再采集可见内容的自然高度。关闭动效时立即停掉高度动画并使用目标值。

设置页宿主在异步加载时保留旧页面，立即停用旧路由的输入，旧页先轻轻抬起。
目标页面准备好后，从当前角度继续交接。加载较慢时停在浅倾角，只在角落显示进度。
过期的回调必须同时通过待展示对象、来源、路由和所属插件检查。连续请求在交接前可替换目标，
交接中只记录最后一次请求。主题标签只在没有旧页等待释放时提前加载目标，搜索定位直接提交。
用户连续切换时从当前角度转向，隐藏、减少动态效果或低电量会中止投影。模糊只作用于短暂的内容层，
与合成器的背景模糊区域分开。进入平面模式时共用 `M3Motion.projection`，投影归零后不再持有立体几何。

Niri 的 `motion` 槽位在 `animations.kdl` 后、用户覆盖前加载。默认空覆盖，`spatial` 只给开窗、关窗和调整尺寸
挂载自定义着色器，工作区和水平视图使用原生弹簧。`off` 关闭 Niri 动画。Shell 不重写此槽位。

## Spotlight 与剪贴板的键盘操作

### Spotlight

- 中央面板的 `Ctrl+0/1/2/3` 依次切到综合搜索、应用、壁纸、文件。中央和边缘面板都支持 `PageUp`、`PageDown` 按可见行数翻页，`Alt+1…9` 直接执行前九条结果。文件模式下用 `Ctrl+Enter` 在文件管理器里定位，`Ctrl+Shift+C` 复制路径。
- 在综合搜索或边缘面板的应用页输入 `=45+312`，也可以用 `/calc` 或 `spotlight command calc` 进入计算器。按 `Enter` 复制结果。只有显式算式会发给已有的 `tool calculator` 算术解析器，最长 256 个字符。输入停止 220 ms 后发起计算，3 秒超时，过期结果不能复制。
- 边缘面板可直接粘贴 `/files report`、`/find-settings font`、`/actions theme` 或 `/search query`。输入 `/` 先看候选命令。应用搜索可跨名称与分类匹配多个词，完整短语优先。

#### 用 Wine 打开本地 Windows 程序

在中央或边缘启动器输入 `/files 示例.exe`。点击结果、按 `Enter` 或用 `Alt+数字` 都只会打开确认框，默认焦点是“取消”。先核对文件名、实际命令和 `WINEPREFIX`，用 `PageUp` / `PageDown` 查看长路径。只对可信程序选择“用 Wine 运行”，也可选择“系统默认”交给原有 `file open` 文件关联。`Tab` 切换按钮，`Esc` 取消。Wine 可以访问个人文件，检查程序头无法判断程序是否可信。

- 只在选中程序时调用 `shell/scripts/system/launcher-wine.py`。可在启动 Shell 前将 `NYXURI_WINE_RUNNER` 设为 Wine 可执行文件的绝对路径。指定的路径无效时会提示用户检查路径，避免换用其他版本。未指定时，从当前 Shell 的绝对 `PATH` 目录查找 `wine`，其次是 `wine64`。可在启动 Shell 前将 `WINEPREFIX` 设为已有环境的绝对路径，未设置时使用 `~/.wine`。缺 Wine、`drive_c` 或 `system.reg` 时说明原因，不提供 Wine 运行按钮。启动器不安装 Wine，不创建前缀，也不改变文件关联。
- 确认框显示 PE 架构和已识别的前缀位数。只读 `system.reg` 开头 1 KiB 查找 `#arch`。已知 64 位程序遇到 win32 前缀时禁用 Wine 入口，仍可选择系统关联。未知架构不推断兼容性。
- 限制为可读的常规 `.exe` 文件，拒绝符号链接、路径控制字符、无效 PE 文件头和改名的 DLL。确认前切换搜索或关闭启动器会丢弃检查结果。执行前重新核对文件和运行环境的标识，变化时要求重新查看。进程启动成功仅说明已提交给 Wine，无需等待程序退出。
- 隔离验收运行 `python3 -m unittest tests.shell.runtime.test_launcher_wine tests.shell.runtime.test_launcher_interactions`。Linux 用例只向临时目录里的假 Wine 传递合成文件。

### 剪贴板

- 在列表或分栏里按 `Tab`、`Shift+Tab` 切换可见分类。多个搜索词可分别匹配正文、文件名和 MIME 类型，整段加英文双引号可连续匹配。搜索只覆盖已有预览、已读取的详情和置顶文本，停输后最多补读最近 30 条中的普通文本。预览最多保留前 65,536 个字符。
- `Ctrl+M` 选中或取消当前文本，`Shift+↑/↓` 沿当前布局扩选。选择顺序显示在卡片编号里，筛选后隐藏的已选记录仍会合并。多选时可用 `Alt+1…9` 切换前九项，或在搜索框为空时按空格切换当前项。`Ctrl+,` 循环切换换行、空格、英文逗号加空格。`Enter` 按顺序合并复制，面板保持打开，不自动粘贴。
- 合并只接受文本和置顶文本，最多 32 条，单条不超过 256 KiB，含分隔符合计不超过 1 MiB。`clipboard-ops.py prepare-join` 通过标准输入接收编号或置顶原文，按编号完整解码，整批读取时限 5 秒。非 UTF-8、二进制、缺项、超限或超时都整批拒绝。读取期间用 `Esc` 取消或直接关窗，旧请求不会覆盖剪贴板。只有验证完成后才调用 `clipboard-copy.sh --skip-history`。
- `Ctrl+H` 在当前 Shell 会话内隐藏或显示记录，关窗重开仍保持隐藏，后台继续收集新复制的内容。遮蔽仅用于避免屏幕展示，无法替代密码管理器的敏感剪贴板标记。
- 单条删除后 5.5 秒内可用 `Ctrl+Z` 撤销。编辑搜索词时 `Del` 和 `Ctrl+Z` 留给输入框。`Shift+Del` 需再次按下才清空全部未置顶历史，长按不会越过确认。`Home`、`End` 在搜索为空时跳到首尾，`PageUp`、`PageDown` 按页导航。

验收时用隔离的 Wayland 会话与合成记录，检查 `wl-paste -n` 的完整字节、取消时剪贴板不变、重开后的遮蔽状态与 `spotlight lifecycle` 的结果树卸载。键盘、排序、解码和撤销用例在 `tests/shell/runtime/test_launcher_interactions.py`、`tests/shell/runtime/test_spotlight_search_provider.py` 和 `tests/shell/clipboard/`。

## Quickshell 0.3.2 平台约束

以下约束基于 Quickshell 0.3.2 实测（升级运行时或切至 `qs-rs` 后须重新回归）：

1. **Loader 动态装载与 `qs.*` 闭包**：`qmldir` 只为启动扫描闭包（`shell.qml` 静态 import 递归）内的目录合成，Loader source URL 不在其中；缺 `qmldir` 会报 `module not installed / X is not a type` 并导致整单元 `compiled empty`（清缓存下确定性失败）。根因与 `file://` URL 装载形态定案见 [loader-form](loader-form.md)。**推广规则**：任何新建的 `qs.*` 合成池（例如 `commons/cards/`、`services/cards/` 等被动态装载组件引用的模块）只要未被顶层静态 import 覆盖，就必须先纳入注册/预热范围；宿主自愈重试两次后放弃并输出 ERROR，`unit-changed` 会重新武装。宿主能力窗口（如 `shell.qml` 装载的 `services/ShortcutMap.qml`）依赖 `qs.ui` 闭包解析 `ShortcutKeycap`/`ShortcutKeySymbols`，不得把这类共享类型挪到未被 import 的同目录兄弟文件。
2. **QML 磁盘缓存指纹隔离**：旧编译产物可能导致新旧代码混跑。`nyxuri-shell` wrapper 按 QML/JS/qmldir/`manifest.toml` 内容与 `qs` identity 建隔离缓存指纹——源码不变复用产物，变化即切换缓存目录。**不要设置 `QML_DISABLE_DISK_CACHE=1`**，否则每次 Loader 装载都会重踩约束①。
3. **`IpcHandler` 导入模块**：`IpcHandler` 挂在 `Quickshell.Io` 模块下。单元根新增 handler 必须显式 `import Quickshell.Io`（仅 `import Quickshell` 会导致 `IpcHandler is not a type` 且目标静默消失）。
4. **窗口与输入处理器属性差异**：`FloatingWindow` 无 `minimumWidth`/`minimumHeight`（正名为 `minimumSize`，误赋值导致单元 `compiled empty`）；`TapHandler` 无 `hovered`（hover 态一律用 `HoverHandler`）。`qmllint` 对含 `qs.*` VFS 导入的文件不做此类成员校验，Quickshell API 面改动必须实机验证。

## 降级语义与 `qmldir` 规则

- **降级语义**：能力全开、副作用明示。`off shell.lock` 后 idle 锁请求报失败横幅、无锁挂起直接执行；`off shell.wallpaper` 卸载壁纸视觉、合成器背景透出；基础域服务（通知接收、壁纸状态、主题管线输入）不随视觉单元卸载。第三方 `bar-widget` 插件禁用后条目保留在配置但不渲染（`BarWidgetRegistry.isAvailable`），卸载后 orphan 保留、重装恢复；无 compositor 规则命中时不挂任何驱动，bar/dock 等 UI 正常、compositor 设置/搜索隐藏、依赖合成器的模板不可用。
- **`qmldir` 单例特例**：纯 QML 目录不手写类型清单 `qmldir`；`shell/plugins/**` 内含 `pragma Singleton` 的目录必须登记 `singleton <名> 1.0 <文件>.qml`（详见 [loader-form](loader-form.md)，由 `test_plugin_manifests.py` 强制）。`services/`、`commons/`、`ui/` 的单例依赖 `shell.qml` 顶层 import 合成与 `qmldir` 自动登记，不手写类型清单；native/CMake 链已退役。
- **插件设置页**：域插件在 `manifest.toml` 声明 `[[settings]]` 路由并携带页面文件，聚合窗按 `sourceUrl` 以 `file://` URL 跨插件装载；仅声明五型封闭 `controls` 词表而无页面文件时，由宿主通用渲染，值经 `PluginSettings` 落 `ConfigService` 的 `[plugins."<pluginId>"]` TOML 节。默认值由 `PluginSettingsDefaults.js` 从 `PluginRegistry.settingsRoutes` 解析（manifest `default` → 类型派生默认），宿主页与插件读同一来源（见 [manifest-schema](../manifest-schema.md) 与 [config-architecture](config-architecture.md)）。
