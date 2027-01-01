# Windows 伴侣与离线 Studio

Windows 版提供程序库、程序商店和桌面设计。Niri、Quickshell 和部署引擎运行在目标 Linux 机器。运行环境与离线构建步骤见 [打包说明](../packaging/README.md)。

## 两个入口

- `Nyxuri-Studio.html` 是 `nyxuri profile studio` 生成的单文件。可离线编辑、搜索、收藏和导出。页面没有用于列出本机程序、打开 EXE 或调用包管理器的权限。
- `Nyxuri.exe` 使用 .NET Framework、WinForms 和本机 WebView2。默认进商店，可传 `--home`、`--store`、`--apps`、`--spatial` 或 `--motion`。`--portable` 可与其中一个组合。参数中不接受程序名、路径、URL 或要执行的命令。
- 在浏览器用 `Nyxuri-Studio.html#spatial` 打开空间总览，用 `Nyxuri-Studio.html#motion` 直接看图标立起再落平。后者对应 Windows 的 `--motion`，在空间页就绪后触发一次，沿用当前的投影和减弱动效设置。已经打开 HTML 时也可以在地址栏切换这两个片段。对话框或全屏预览打开时忽略切换。Windows 通过 `ready` 消息选择页面，内嵌文档地址始终不变。
- 按 `Ctrl+K` 查程序、商店、插件、快捷键和页面。在 Windows 中可为这次运行开启 `Ctrl+Alt+Space`，退出即释放。商店项回车只打开详情。本机程序回车会发出启动请求。
- `/` 搜当前页面。商店 `Ctrl+S` 打开清单，桌面 `Ctrl+S` 打开导出。在程序库用方向键移动，`F2` 或右键进入管理。

## 页面切换与窗口动效

点击导航切页时，正文沿导航方向翻入，落稳后恢复平面。顶部导航左右切，侧栏导航上下切。浏览器只截取当前视口内的正文，导航始终可点。连续点击以最后一页为准，按下快捷键时立即结束转场，在目标页响应。搜索、编辑和启动时直接显示内容。

系统、Studio 界面或桌面偏好中任一处开启减弱动效，或将细节动效关闭、投影切到平面、位移或空间深度调为零，都会跳过翻页。浏览器缺少 View Transitions 时只让新页轻移入场。不能播放或等待截帧超过 200 毫秒时，直接切页。

在插件库选中 Niri 后，可在「窗口动效」里选「沿用本机」「原动画」「空间抬升」或「关闭合成器动画」。沿用本机会省略 `motion` 槽位，其余三项分别写入 `default`、`spatial` 和 `off`。选择随插件方案导出，部署到 Linux 后才作用于 [Niri 窗口](shell/development.md#4-原版-niri-的窗口动效)。Studio 翻页和 Shell 减弱动效都不会替你改这个选项。

## 本机边界

`windows/Desktop.cs` 只向 WebView2 提供嵌入程序集的单页。虚拟地址 `https://nyxuri.invalid/studio` 由宿主直接答复，没有监听端口。拒绝外部导航、子框架和新窗口。页面脚本用内容摘要约束。宿主不暴露 JS 对象，也不把网页消息转发给命令解释器。

`Bridge.cs` 同时检查来源文档、当前文档和消息字段。每次请求只接收序号、操作、键与语言。安装、更新、官网依赖同一内嵌目录中的 ID。额外搜索返回一次性 ID，原始包名与可执行参数留在宿主。WinGet 确认框默认取消。程序操作需要本次枚举返回的 ID。保存文件要通过导出名白名单和本机对话框。允许本页连续导出，但不会替用户接受保存路径。

`Programs.cs` 扫描当前用户与公共开始菜单和系统登记的打包应用。快捷方式启动前复查，图标在进入视区后读取。程序库初次构建最多 96 项，查询始终覆盖整个索引。`PortablePrograms.cs` 只接受本地或移动盘上的常规 PE 程序。索引记录路径、大小和修改时间。文件移动或更新后须重新选择。此检查不判断发布者或文件是否可信。忘记入口只移除索引项，记录损坏时保留原件。

默认数据目录是 `%LOCALAPPDATA%\Nyxuri\Windows`。便携模式用应用同目录的 `Nyxuri-Data`。两处各有独立的 `programs.json` 和 WebView2 数据，含本地路径、收藏、别名和草稿。只分享干净的发行包与主动导出的文件。换盘符后重新选择本机程序。关掉所有窗口再移动目录或拔盘。

## 目录和导出

`保存预览图` 导出当前空间视角的 `Nyxuri-Spatial.png`，长边为 2160 像素。Windows 只接受内嵌页面的同源图片 Blob。默认下载目录存在同名文件时，宿主先去掉 WebView2 自动附加的 ` (1)` 等编号，再核对完整导出名。每次保存都要选择位置，覆盖已有文件会再次确认。

`nyxuri/studio/apps.json` 是精选目录。`nyxuri/system/app_catalog.py` 校验 ID、分类、用途、HTTPS 官网和包名。Windows 和 Arch 可分别缺省。离线的 12 组工具只使用双平台条目。TUI 使用含 Arch 包名的条目，独立的仓库与 AUR 结果沿用原生来源。

- `Nyxuri-Apps.json` 仅保存目录 ID，导入时预览新增项，再合并去重。`Nyxuri-Apps.txt` 包含官网和逐条命令，可供人工复核。二者均不触发安装。在线搜索结果不进入清单。
- `Nyxuri-Style.json` 只保存 Studio 的布局、色彩、字号等有界值，窗口内可收藏八套。不会引入 CSS、脚本或本机路径。
- `shell/commons/assets/style-presets.json` 定义六套桌面样式。窗口外观与 Linux 桌面样式分开保存。Studio 只识别「复制样式 TOML」生成的两个表、一个取色方案和十一项效果，按两位小数精度检查。部分片段、重复键和额外字段都拒绝。应用可撤销，保留壁纸、深浅模式与减弱动效偏好。
- 空间与交互偏好通过 `nyxuri.spatial` 第 1 版 JSON 与 Linux 双向交换。字段、范围与片段兼容规则见 [Shell 配置契约](shell/config-architecture.md#空间与交互偏好)。Studio 拒绝重复键，片段中缺少的项保留当前值。应用、撤销和重做会同步更新本机草稿。切换桌面样式时保留这组偏好。
- 桌面 ZIP 中的 `studio-project.json` 默认仍用第 2 版，`80-studio.toml` 省略这十项，沿用目标主机的设置。任一项偏离默认值时，工程改用第 3 版，`prefs.spatial` 和 TOML 的 `[effects]` 同时保存完整的十项。恢复继承或全部调回默认值后再次导出即回到第 2 版。
- 导入工程时按版本核对全部字段。导入桌面 ZIP 还要按对应版本逐字核对 TOML，第 1 版工程补齐后续新增的缺省值。插件方案仍为第 1 版。桌面包不携带 Windows 程序位置。格式和上限见 [命令目录](operation-map.md)。

## Linux 打开 Windows 程序

在 Nyxuri Shell 的启动器中用 `/files` 搜本地 `.exe`。确认框会给出路径、可用的 Wine 命令和前缀，取消为默认焦点。仅使用已有 Wine 和已初始化的前缀，启动前复核目标。仍可选择系统关联。不会下载 Wine、创建前缀或处理 MSI。Wine 内的程序可接触当前用户文件，只打开可信程序。详见 [Shell 运行契约](shell/runtime-contracts.md)。

## 维护

- Windows 本机回归见 [测试约定](testing.md)，`tests/windows` 的程序入口与进程调用放在临时目录。SDK 缓存缺失时跳过 WebView2 宿主编译测试。
- 运行时分发参照 [Microsoft WebView2](https://learn.microsoft.com/en-us/microsoft-edge/webview2/concepts/distribution)。应用信息核对 [WinGet 清单](https://github.com/microsoft/winget-pkgs) 和 [Arch 软件包](https://archlinux.org/packages/)。图标来源见[说明](../nyxuri/studio/NOTICE.txt)。
