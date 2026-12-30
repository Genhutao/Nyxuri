# packaging — AUR 上架手册

单包全量 `nyxuri-git`：引擎 + `plugins/` + `shell/` 同船，`.system-install` 标记
驱动系统包模式（更新交给 pacman，引擎不越权 git pull）。首次克隆由
`makepkg` 拉取主仓历史（实测 ~161 MiB，仅首次；后续增量仅数 KB），最终
安装包约 1.9 MiB。

## 内容物

| 文件 | 职责 |
| --- | --- |
| `PKGBUILD` | 包配方。`depends` 只有引擎运行时（`python`）；每个插件的包都在 `optdepends`——`nyxuri on <plugin>` 披露并代装，pacman 不强塞桌面 |
| `gen-deps.py` | 依赖数组自动汇聚：加插件只动 `plugins/*/manifest.toml`，跑 `python3 packaging/gen-deps.py --update` 重写生成块。`ENGINE_OPTDEPENDS` 准入标准：仓库代码直接 spawn 它，或无条件引用它（QML 模块、图标字体） |
| `nyxuri-git.install` | libalpm 提示钩子：升级只换 `/usr/share/nyxuri` 蓝图，永不自动重部署用户配置 |
| `portable.py` | 在本地生成跨平台传输包，独立于 AUR 发布流程 |

## 本地传输包

在 Git 工作树根目录运行 `python3 packaging/portable.py build/portable`。Windows 可用
`python` 替换 `python3`。需要 Git 和 Python 3.11 或更新版本。请选择空的目标目录，
同名产物会阻止构建。脚本从当前工作树读取已跟踪文件，用索引中的执行位和符号链接
信息构建 Linux 源码包。构建前请检查本地修改。开发中的新增文件默认不会被收录，
在逐项检查 `git ls-files --others --exclude-standard` 后可使用 `--include-new`。
新增可执行脚本和符号链接请先以正确的模式加入索引。

将 `Nyxuri-Portable.zip` 和 `SHA256SUMS` 一起传输。解压 ZIP 可直接打开
`Nyxuri-Studio.html`，或在另一台 Arch 系 Linux 上将 `Nyxuri-Linux.tar.gz`
解压到全新目录。完整构建目录下可用 `sha256sum -c SHA256SUMS` 校验三个产物。
源码包不包含 Git 历史、用户状态或预装依赖。安装前请阅读根目录的中文说明。

## Transfer bundle

Run `python3 packaging/portable.py build/portable` from the Git checkout with Python 3.11
or newer. On Windows, use `python`. Choose an empty output directory. The script packages
current tracked files with executable bits and symbolic links from the Git index.
Review local edits first. To include new files, inspect `git ls-files --others --exclude-standard`
and use `--include-new`. Stage new scripts or links with their intended modes.

Verify all three files from the output directory with `sha256sum -c SHA256SUMS`.
Open `Nyxuri-Studio.html` locally or transfer `Nyxuri-Portable.zip` and the checksums.
Extract the inner `Nyxuri-Linux.tar.gz` on Arch Linux in a new directory. The archive
contains the source tree without history, personal settings or preinstalled dependencies.
See the project README for installation and rollback guidance.

## 发布流程（nyxuri-git 已上架；以下是元数据同步与复验流程）

**分工契约**：`packaging/` 是唯一真值源，AUR 仓库只收三件套（PKGBUILD、
.SRCINFO、nyxuri-git.install）。维护者 Yulliil；上游作者 Echoes678 暂无
AUR 账号（注册关闭，可在 aur-general 邮件列表申请手动建号；拿到账号后
由 Yulliil 加 co-maintainer，或 disown/adopt 接管）。

**触发规则**：GitHub push main **永不**需要动 AUR——`-git` 滚动包，
`source` 拉 main、`pkgver()` 构建时 describe，代码层零滞后。只有元数据
变了才需要同步：gen-deps 生成块（依赖数组）、`package()` 逻辑、install
钩子、source 地址。漂移自查（在 AUR 克隆内跑）：

```bash
diff <(curl -s https://raw.githubusercontent.com/ech678/Nyxuri/main/packaging/PKGBUILD) PKGBUILD
```

**维护交接卡**（同步元数据的机械操作，约 1 分钟；AUR 账号设置页挂 SSH
key，验证 `ssh aur@aur.archlinux.org` → `HI <user>!`）：

```bash
nyx=<Nyxuri 克隆路径> aur=<AUR 克隆路径>
cd "$nyx" && git pull --ff-only
cp packaging/PKGBUILD packaging/nyxuri-git.install "$aur/"
cd "$aur" && makepkg --printsrcinfo > .SRCINFO
git add -A && git commit -m "sync: packaging@$(git -C "$nyx" rev-parse --short HEAD)" && git push
```

**发布前复验**：`cd packaging && extra-x86_64-build`（devtools），随后
`namcap nyxuri-git-*.pkg.tar.zst` 对照下方假阳性清单，E 级应只剩已定性
条目；用户通道冒烟 `paru -S nyxuri-git && HOME=$(mktemp -d) /usr/bin/nyxuri test`。

## namcap 已定性假阳性（勿"修复"）

| 报错 | 定性 |
| --- | --- |
| `glib2 detected and not included` | `gi.repository` 经 `python-gobject` 传递（noctalia 单元声明链覆盖）；namcap 不解析依赖树 |
| `python-typing_extensions detected` | vendor kdl 的 `if TYPE_CHECKING:` 块内兼容 fallback，运行时不触达（引擎要求 3.11+） |
| `QML module 'qs.plugins.*' is an uninstalled dependency` | quickshell root-relative import 语义，不是 QML 包 |
| `Dependency bash detected and implicitly satisfied` | bash 由 base 保证 |
