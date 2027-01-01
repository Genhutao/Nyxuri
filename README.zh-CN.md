<a id="readme-top"></a>

<div align="right">
<a href="README.md">English</a> | <strong>简体中文</strong>
</div>

<div align="center">

<h1>Nyxuri</h1>

<p><strong>Arch 系发行版上的插件化桌面配置系统</strong><br />
<sub>慢慢来，搭好属于你的干净日常。ゆっくりしていってね！</sub></p>

<p>
<a href="https://archlinux.org"><img height="22" src="https://ziadoua.github.io/m3-Markdown-Badges/badges/Arch/arch2.svg" alt="Arch Linux" /></a>
&nbsp;
<a href="LICENSE"><img height="22" src="https://ziadoua.github.io/m3-Markdown-Badges/badges/LicenceGPLv3/licencegplv33.svg" alt="GPL-3.0" /></a>
</p>

<p>基于 <a href="https://github.com/ech678/Nyxuri">Echoes678 的 Nyxuri</a> 独立维护。这个版本加入离线 Studio、方案迁移和新的 Shell 交互。</p>
<a href=".github/previews/niri.webp"><img src=".github/previews/niri.webp" alt="Niri 会话中的月下渡船壁纸与快捷设置" width="95%" /></a>

<p>
<a href="https://nyxuri.pages.dev">官网</a> · <a href="https://www.bilibili.com/video/BV1c63n6dEEG">演示</a> · <a href="https://www.reddit.com/r/niri/comments/1vf53le/nyxniri_a_material_you_desktop_config_for_niri/">Reddit</a> · <a href="https://github.com/ech678/Nyxuri/wiki/Home-zh">Wiki</a>
</p>

</div>

Nyxuri 管的是桌面上那一堆配置：WM、Shell、输入法皮肤、终端……每样是一个插件，单独开关，关掉时会把自己的文件带走。我希望它足够透明，改什么之前先告诉你；哪里和预期不一样，`nyxuri doctor` 能查出来。

## 特点

<table>
<tr>
<td width="50%" valign="top">
<strong>多 WM</strong><br />
目前支持 Niri 和 MangoWM。快捷键动作统一走一层转接，换 WM、换 Shell 都不用重新记键位。
</td>
<td width="50%" valign="top">
<strong>多 Shell</strong><br />
Noctalia V5，以及我们自己的 Nyxuri Shell（基于 Quickshell，插件化，还在早期）。
</td>
</tr>
<tr>
<td width="50%" valign="top">
<strong>全局 Monet 取色</strong><br />
从静态或动态壁纸取色，铺到 Shell、GTK、kitty、fcitx5 等几乎所有地方。Nyxuri Shell 也能直接用 Noctalia V5 的应用配色模板。
</td>
<td width="50%" valign="top">
<strong>万物皆插件</strong><br />
NyxMellow 输入法皮肤、Fastfetch、Kitty、Starship、Greeter、Zed、壁纸包……没开的插件不常驻，零开销。
</td>
</tr>
<tr>
<td width="50%" valign="top">
<strong>改动不丢</strong><br />
带 <code>__custom__</code> 的文件和 <code>monitor.kdl</code> 更新时原样保留。形态（比如 Kitty 透明度）一条命令就能切。
</td>
<td width="50%" valign="top">
<strong>走得干净</strong><br />
纯 Python 标准库，不装 pip 依赖。关掉插件会把配置清理干净，出问题还有快照可以回滚。
</td>
</tr>
</table>

<details>
<summary>给 Noctalia 做的补充小工具</summary>

- **Orbit 启动器**：矢量星环轮盘，常用应用、网址和 AI/搜索转盘都在上面，TOML 全自定义。
- **壁纸选择器**：静态图片和动态视频壁纸一起检索、实时预览。
- **划词翻译**：选中文本，马上弹出轻量释义。
- **护眼模式** 与 **Scratchpad**：<kbd>Super</kbd> + <kbd>~</kbd> 呼出浮动 Kitty 终端。

</details>

### Nyxuri Shell（开发中）

还在全力赶工中——先把新 Quickshell 桌面里已经做出来的几个小组件摆出来看看：

<table>
<tr>
<td width="33%" align="center" valign="top">
<a href="https://github.com/user-attachments/assets/61177f07-f941-4825-97fb-86bbc0db9ec7"><img src="https://github.com/user-attachments/assets/61177f07-f941-4825-97fb-86bbc0db9ec7" alt="Nyxuri Shell 启动器" width="100%" /></a><br />
<sub><strong>启动器</strong> · 统一搜索</sub>
</td>
<td width="33%" align="center" valign="top">
<a href="https://github.com/user-attachments/assets/fdb55ee6-24a6-4f28-b628-614b424dfd64"><img src="https://github.com/user-attachments/assets/fdb55ee6-24a6-4f28-b628-614b424dfd64" alt="Nyxuri Shell 剪贴板" width="100%" /></a><br />
<sub><strong>剪贴板</strong> · 瀑布流便签</sub>
</td>
<td width="33%" align="center" valign="top">
<a href="https://github.com/user-attachments/assets/7c7d4a88-a40d-4c6f-a86b-b3e1b6ffc06e"><img src="https://github.com/user-attachments/assets/7c7d4a88-a40d-4c6f-a86b-b3e1b6ffc06e" alt="Nyxuri Shell 媒体卡片" width="100%" /></a><br />
<sub><strong>媒体卡片</strong> · MPRIS 与 Monet</sub>
</td>
</tr>
</table>

## 安装

> [!WARNING]
> `main` 分支正在激进开发。想要稳定的话，建议用最新的 [Release](https://github.com/ech678/Nyxuri/releases)。Nyxuri Shell 也远没完工，外观和架构都还会大改，暂不推荐日用。

**使用本仓库的版本**

在已获得仓库访问权限的 Arch 系 Linux 电脑上，以普通用户运行以下命令。

```bash
git clone --depth 1 https://github.com/Genhutao/Nyxuri.git ~/Nyxuri
cd ~/Nyxuri
python3 -m nyxuri list
./install.sh
```

只想先看看外观时，可在源码目录运行 `python3 -m nyxuri profile studio`。Windows 上用 `python`。打包或跨机复制请看[传输包说明](packaging/README.md)。

**从 AUR 安装上游版本**

```bash
paru -S nyxuri-git        # nyxuri 本体，不含桌面软件
nyxuri                    # 打开面板，挑插件装桌面
```

> [!TIP]
> 安装即进入系统包模式：更新交给 pacman。桌面软件不捆绑——启用哪个插件才装它需要的软件。自动支持 Shelly、paru、yay；都没有时，装 AUR 包前会先问你，并从官方仓库代装一个（CachyOS 优先 Shelly）。
>
> **体积提示**：`nyxuri-git` 目前首次安装会拉取完整 Git 历史（可能非常大。后续更新只有几 KB，包本体约 2 MiB）。后续会继续想办法优化体积，并在下次发布正式 Release / Tag 时提供更轻量的版本。

<details>
<summary>还没有 AUR 助手？手动构建</summary>

```bash
# 克隆 PKGBUILD 仓库
git clone https://aur.archlinux.org/nyxuri-git.git

# 构建并安装
cd nyxuri-git && makepkg -si
```

</details>

**其他上游安装方式**

```bash
# 浅克隆：只拉最新快照；要完整历史去掉 --depth 1
git clone --depth 1 https://github.com/ech678/Nyxuri.git ~/Nyxuri
cd ~/Nyxuri && ./install.sh

# 或独立在线安装
curl -fsSL --connect-timeout 10 https://raw.githubusercontent.com/ech678/Nyxuri/main/install.sh | bash
```

## 上手

直接运行 `nyxuri` 打开交互面板（概览 / 插件 / 形态 / 系统），或者按需使用下面的动词：

```bash
nyxuri list                    # 所有插件和开关状态
nyxuri on <插件>               # 开启插件
nyxuri off <插件>              # 关闭并清理干净
nyxuri use <插件> <形态>       # 切换形态
nyxuri doctor                  # 看看哪里不对
```

> [!NOTE]
> 自己的修改放进名字带 `__custom__` 的文件或目录（比如 `__custom__.kdl`、`__custom__.conf`），或者写在 `monitor.kdl` 里。更新和切换形态都不会碰它们。

## 在另一台电脑上配置桌面

### Windows 程序库和商店

![Windows 版程序商店](.github/previews/store.webp)

完整解压 `Nyxuri-Windows.zip`，双击 `Nyxuri.exe`。推荐 Windows 10/11、.NET Framework 4.8 和 WebView2。只有源码时可参考[构建说明](packaging/README.md)。也可直接用下方的离线 HTML 浏览商店、制作桌面和导出清单。

- 按 `Ctrl+K` 搜本机程序、商店、插件或快捷键。程序库读取开始菜单和系统登记的应用，也能手动添加可信的本地 EXE。按 `F2` 设置别名、分组与固定顺序。移除入口会保留原文件。
- 商店收录 75 款软件，提供 12 组可选工具组合。可按用途、系统、安装状态筛选。收藏清单可以导出，在另一台电脑上合并。检查安装状态和扩展搜索需 WinGet，联网前会提示。每次安装和更新都要单独确认。
- 用 `.\Nyxuri.exe --portable --apps` 将数据单独放在可写目录下的 `Nyxuri-Data`。请勿分享此目录。换电脑或盘符时重新选择本地 EXE。默认数据在 `%LOCALAPPDATA%\Nyxuri\Windows`。
- 在 Linux 的 Nyxuri Shell 中用 `/files` 找到 `.exe`，核对命令后选择已有 Wine 前缀或系统关联。仅运行可信文件。未配置 Wine 时也可取消或定位文件。
- 如需指定 Wine 版本，在启动 Shell 前将 `NYXURI_WINE_RUNNER` 设为 Wine 可执行文件的绝对路径，用 `WINEPREFIX` 指向已有前缀。已识别的 64 位程序遇到 32 位前缀时，启动器会禁用 Wine 运行按钮。

### 试试整页转场

Linux 上打开「设置 → 主题」，在「样式」「空间」「配色」间来回切换。页面会沿切换方向短暂立起，边缘带一层薄光，接着回正。进入「空间」，在细节动效里选「灵动」，可分别调整图层间距、指针倾斜、失焦和抖动。

试着把鼠标从面板的一角滑到另一角。底板和反光会跟着移动，按钮和输入框留在原位。将「指针倾斜」调至 0% 仍可保留立体切页。选择 2D 或减少动态效果可收起透视。Windows 伴侣与离线 Studio 的空间设置里也有这个滑杆。

在「空间」里拖动视角，切换图层，点按造型看它从立体回到平面。Windows 可运行 `Nyxuri.exe --motion`，离线 Studio 可打开 `Nyxuri-Studio.html#motion`。浏览器有 WebGL2 时按需绘制曲面，缺少加速时用 Canvas。

使用本仓库的 Niri 配置时，运行 `nyxuri use niri slot motion spatial` 可为窗口开合和改变平铺尺寸启用透视着色器。工作区切换沿用 Niri 的平移动画，单独调整了弹簧。换成 `default` 恢复原配置，换成 `off` 关闭合成器动效。这个选项与 Shell 的动效开关独立。

### 外观与迁移

窗口和 Linux 桌面各有六套可调风格。点顶部调节按钮切换导航、主题、字体、间距、对比度和动效，最多收藏八套。桌面设计可独立设置九种取色方案。Linux 桌面里选择「主题 → 样式 → 复制样式 TOML」，在 Studio 的「桌面风格 → 交换样式」粘贴并检查变化。应用后按 `Ctrl+Z` 可撤销。

在源码目录用 Python 3.11 或更新版本运行下面的命令，生成一个能直接双击打开的离线文件。Windows 可把 `python3` 换成 `py`。

```bash
python3 -m nyxuri profile studio
```

![桌面外观、程序坞和壁纸的离线编辑器](.github/previews/studio.webp)

打开 `Nyxuri-Studio.html`，选择壁纸并调整布局。点击预览里的状态区、时钟和程序坞首个图标，可试用快捷设置、通知和启动器。在插件库里查看依赖和目标路径。按 `/` 搜索，`Ctrl+Z` 撤销，`Ctrl+S` 导出。

选择“整套”可得到 `Nyxuri-Desktop.zip`。将原始 ZIP 或解压出的 `studio-project.json` 拖入另一台电脑的 Studio，核对插件差异后即可继续编辑。

在已安装 Nyxuri 的 Arch 系 Linux 上，进入解压目录，先检查插件和可能运行的安装脚本，再决定是否应用。

```bash
nyxuri profile plan nyxuri-profile.json
nyxuri profile apply nyxuri-profile.json
```

- 想带走现有插件选择时，运行 `nyxuri profile export`。方案不包含个人配置文件、密钥、快照或第三方插件源码。目标主机需要已有对应插件。应用只启用或调整所选插件及其依赖，失败时会保留已完成项。
- 方案省略的形态沿用目标机的选择。预览会列出启用时需要恢复的本机槽位。若某个槽位已有自定义文件，请先按提示备份并移出该路径，或保留原文件并取消本次变更。
- 外观单独保存为 `80-studio.toml`。放入 `~/.config/nyxuri/conf.d/` 前，先备份同名文件。图形界面保存的 `overrides.toml` 优先。壁纸请在 Shell 设置中选择。
- 浏览器中的草稿保存在本地。更换设备、清除浏览器数据或移动 HTML 前，请先导出。

## 键盘操作

| 位置 | 按键与用途 |
| --- | --- |
| 终端面板 | `Ctrl+P` 搜索并跳到插件、形态或操作 |
| 启动器 | 输入 `=` 计算，`Alt+1…9` 选取结果，文件结果可用 `Ctrl+Enter` 定位、`Ctrl+Shift+C` 复制路径 |
| 剪贴板 | `Ctrl+M` 多选文字，`Ctrl+,` 选择分隔符，`Enter` 按选取顺序合并复制，`Esc` 取消 |
| 快速设置 | `Ctrl+E` 切换编辑，`Ctrl+方向键` 调整顺序，`Ctrl+Z` 撤销 |

`Ctrl+H` 只遮住剪贴板面板里的内容，后台仍会记录新的复制操作。

## 文档

| 主题 | 内容 |
| :--- | :--- |
| [配置与自定义](https://github.com/ech678/Nyxuri/wiki/Configuration-zh) | 插件怎么组织，你的修改怎么保留 |
| [形态](https://github.com/ech678/Nyxuri/wiki/Forms-zh) | 官方形态、槽位轴、自己写形态 |
| [快捷键](https://github.com/ech678/Nyxuri/wiki/Keybindings-zh) | 全部按键，以及转接是怎么工作的 |
| [CLI 命令手册](https://github.com/ech678/Nyxuri/wiki/CLI-Reference-zh) | 所有命令 |
| [故障排除](https://github.com/ech678/Nyxuri/wiki/Troubleshooting-zh) | 进不去桌面、双显卡花屏、主题没生效 |

## 社区

**交流**：TG 频道 [@linux_ricing](https://t.me/linux_ricing) · QQ 群 `631425889` · 作者 QQ `2040244628`<br />
**反馈与支持**：[GitHub Issues](https://github.com/ech678/Nyxuri/issues) · [爱发电](https://afdian.com/a/Echoes678)

## 致谢

特别感谢这几位，帮我做了很多杂活呢~❤️

<p>
<a href="https://github.com/zhuhuaian"><img src="https://images.weserv.nl/?url=github.com/zhuhuaian.png&w=128&h=128&fit=cover&mask=circle" width="64" height="64" alt="@zhuhuaian" title="@zhuhuaian" /></a>
<a href="https://github.com/Krits03"><img src="https://images.weserv.nl/?url=github.com/Krits03.png&w=128&h=128&fit=cover&mask=circle" width="64" height="64" alt="@Krits03" title="@Krits03" /></a>
<a href="https://github.com/TyhLxxxhLrqTq"><img src="https://images.weserv.nl/?url=github.com/TyhLxxxhLrqTq.png&w=128&h=128&fit=cover&mask=circle" width="64" height="64" alt="@TyhLxxxhLrqTq" title="@TyhLxxxhLrqTq" /></a>
<a href="https://github.com/Yulliil"><img src="https://images.weserv.nl/?url=avatars.githubusercontent.com/u/78137234&w=128&h=128&fit=cover&mask=circle" width="64" height="64" alt="@Yulliil" title="@Yulliil" /></a>
<a href="https://github.com/StarWhiteIsBusy"><img src="https://images.weserv.nl/?url=github.com/StarWhiteIsBusy.png&w=128&h=128&fit=cover&mask=circle" width="64" height="64" alt="@StarWhiteIsBusy" title="@StarWhiteIsBusy" /></a>
</p>

以及每一位贡献者：

<p>
<a href="https://github.com/ech678/Nyxuri/graphs/contributors"><img src="https://contrib.rocks/image?repo=ech678/Nyxuri" alt="贡献者" /></a>
</p>

**参考与借鉴**

- [RanXOM/glassy-niri](https://github.com/RanXOM/glassy-niri)：blur 效果
- [SHORiN-KiWATA/shorin-niri](https://github.com/SHORiN-KiWATA/shorin-niri)：抄了很多！
- [sanweiya/fcitx5-mellow-themes](https://github.com/sanweiya/fcitx5-mellow-themes)：NyxMellow 的圆角形状
- [StarWhiteIsBusy/Round-Simple-Fcitx5-Skin](https://github.com/StarWhiteIsBusy/Round-Simple-Fcitx5-Skin)：NyxMellow 参考
- [doctorlogix](https://github.com/doctorlogix)：官网设计借鉴
- Nyxuri Shell 上游参考与复用：[Clavis](https://github.com/StatIndet/quickshell)、[end4-pC](https://github.com/pctrade/end4-pC)、[Caelestia](https://github.com/caelestia-dots/shell)、[iNiR](https://github.com/snowarch/inir)、[Omarchy](https://github.com/basecamp/omarchy)、[Noctalia](https://github.com/noctalia-dev/noctalia)、[dux-shell](https://github.com/duxlabs-dev/dux-shell)、[QmlMaterial](https://github.com/hypengw/QmlMaterial)、[Zen Browser](https://github.com/zen-browser/desktop)（详见 [shell/LICENSE](shell/LICENSE)）

## 许可证

Nyxuri 整体采用 [GPL-3.0-only](LICENSE)，仅适用 GNU 通用公共许可证第 3 版。本分支的全部原创内容也采用同一许可，包括 Shell 改动、离线 Studio、Windows 伴侣、工具、文档和原创素材。

第三方代码和素材保留各自的许可与署名。详见 [Shell 第三方声明](shell/LICENSE) 和 [Studio 素材声明](nyxuri/studio/NOTICE.txt)。随仓壁纸 `plugins/wallpapers/lawson_fuji.webp` 来自 Wallhaven，不包含在项目许可范围内。

<details>
<summary>名字的小秘密</summary>

读作 `/nɪkˈsuːri/`，是把几样喜欢的东西悄悄拼在一起：

- **Nyx**：夜之女神，陪你过安静的夜晚（也是老名字 NyxNiri 的念想）。
- **Yukkuri**（ゆっくり / にゅっくり）：放轻松，慢慢折腾。
- **Yuri**（百合 / ゆり）：美好的日常和女孩子之间的羁绊（作者的小小私心）。
- **…至于 URI？** 早先在架构文档里硬编过一个唬人的缩写，叫"统一运行时接口 (Unified Runtime Interface)"……忘掉它吧~ QWQ

</details>

---

<div align="right">
<a href="#readme-top">↑ 返回顶部</a>
</div>
