Nyxuri · Windows

Windows 伴侣和离线 Studio 均采用 GPL-3.0-only，全文见 LICENSE。
Windows companion and offline Studio are licensed under GPL-3.0-only. See LICENSE.
源码 / Source code  https://github.com/Genhutao/Nyxuri
第三方声明 / Third-party notices  NOTICE.txt · WebView2-LICENSE.txt

完整解压后双击 Nyxuri.exe。请把 runtimes 子目录和 DLL 保留在原来的位置。
建议 Windows 10/11、.NET Framework 4.8 和 Microsoft Edge WebView2 运行时。
这份本地生成的程序未作发布者签名。请先核对来源与校验清单，保留系统的安全提示。
若此电脑无法启动程序，双击同目录 Nyxuri-Studio.html，可离线设计桌面和浏览商店。

程序库读取当前用户和公共开始菜单以及系统登记的应用。点“添加程序”可以选择本地
或移动盘上的 .exe。EXE 升级或移动后请重新选择。移除入口不会删除文件或卸载程序。
点“检查安装状态”时，WinGet 可能联网检查软件源。安装与更新均需逐个确认。
商店的收藏和导出计划不会触发安装。插件方案用于 Arch 系 Linux，不能部署到 Windows。

本机数据保存在 %LOCALAPPDATA%\Nyxuri\Windows，包括 WebView2 数据和手动添加的程序路径。
移动或分享时请使用原始压缩包，勿分享该目录。无需注册服务、添加启动项或安装 Python。
命令行可指定启动页 Nyxuri.exe --apps / --store / --home。按 Ctrl+K 快速查找。
用 Nyxuri.exe --motion 看图标立起再落平，按“3D → 2D”重播。减弱动效时保留平面图标。
用 Nyxuri.exe --spatial 打开空间总览，点“保存预览图”选择 PNG 保存位置。
在浏览器中打开离线版后，在地址末尾加 #motion 或 #spatial 也能进入对应预览。
需要随盘携带时，用 Nyxuri.exe --portable --apps 启动。此模式在可写目录下单独保存
Nyxuri-Data，包含程序路径和 WebView2 资料，请勿分享。换盘符或电脑后重新选择 EXE。
关闭程序后再拔盘。跨电脑迁移样式和收藏推荐使用导出功能。

Extract the entire Windows ZIP before opening Nyxuri.exe. Keep the DLLs and runtimes together.
Use Windows 10 or 11, .NET Framework 4.8 and the Microsoft Edge WebView2 Runtime.
This locally built executable is unsigned. Verify the source and hashes. Keep system protections on.
Open the adjacent Nyxuri-Studio.html to design desktops and browse the catalog without the companion.

Apps reads local Start menu and registered applications. Use Add app to register a local or
removable-drive EXE. Re-select changed or moved files. Forgetting an entry never uninstalls it.
Checking package status can contact the WinGet source. Each install or update needs confirmation.
Saved apps and exported lists never run installers. Desktop profiles are for Arch-based Linux.

Local settings, manually selected paths and WebView2 data live in %LOCALAPPDATA%\Nyxuri\Windows.
Share the original ZIP without this directory. No service, startup entry or Python install is needed.
Select a start page with Nyxuri.exe --apps, --store or --home. Press Ctrl+K for quick search.
Run Nyxuri.exe --motion to see an icon lift and flatten. Replay with “3D → 2D”.
Reduced motion keeps the icon flat. Run Nyxuri.exe --spatial for the overview and choose
Save image to save a PNG in a folder you select.
In the offline browser version, append #motion or #spatial to the address for the same previews.
Run Nyxuri.exe --portable --apps to keep a separate Nyxuri-Data folder next to the executable.
Keep this folder private. It contains app paths and a WebView2 profile. Close Nyxuri before
ejecting a drive. Re-select EXEs after changing drives or computers. Prefer explicit style and
collection exports to move settings between computers.
