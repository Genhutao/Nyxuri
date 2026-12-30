# Nyxuri Shell 分层 TOML 配置契约

> 本页规定 Nyxuri Shell 配置系统的存储分层、优先级、只读用户层边界、差量覆写与运行时状态隔离。实现以 `shell/services/ConfigService.qml`、`shell/services/SessionState.qml`、`shell/services/config/` 与 `nyxuri/system/shell_config.py` 为准。对待外部应用/合成器配置的全局总原则见 [config-boundary](../config-boundary.md)。

## 1. 三层文件拓扑（按生命周期与所有权正交切分）

| 层级 | 路径 | 所有者 | 写入方 | 用途 |
| --- | --- | --- | --- | --- |
| **用户声明层** | `~/.config/nyxuri/config.toml` + 可选 `~/.config/nyxuri/conf.d/*.toml` | 用户 / 部署引擎 | **Shell 永不自动改写** | 手写配置、dotfiles 版本控制、片段拆分（按文件名排序叠加）。保留注释与排版 |
| **GUI 差量覆写层** | `~/.local/state/nyxuri/overrides.toml` | Shell 控制面 | `ConfigService.saveNow()` | 仅保存与「内置默认 + 用户层」不同的键（全段最小差量）；改回下层值即自动删键。数组段例外（`[[bar.configs]]`）：分层引擎对数组整值替换，条目内省略即丢声明键——故 `configs` 仅在声明层重推导与真值全等时整键省略，否则全条目按工厂基线发射（见 [bar-config](bar-config.md) 最小化写入节） |
| **运行时状态层** | `~/.local/state/nyxuri/session.toml` | Shell 会话态 | `SessionState.saveNow()` | 高频/易变运行时态：`dnd.enabled`、`idle.inhibited`、`dashboard.drawerGridLayout`、`dashboard.systemCards`、`wallpaper.recentColors`、`debug.controlPlaneResourceSampling` |

- **引擎账本不变**：`~/.local/state/nyxuri/state.json`（`StateProjection` 只读投影）继续由 Python `nyxuri` 引擎唯一持有，不与上述配置混账。
- **插件设置统一**：`PluginSettings.qml` 不再持有独立 JSON `FileView`，改为委托 `ConfigService` 读写 `[plugins."<pluginId>"]` 节；旧 `plugin-settings.json` 不再被吸收。

## 2. 生效优先级与合并规则

```
内置 Schema 默认 (SchemaDefs / BarDefaults)
  < ~/.config/nyxuri/config.toml
  < ~/.config/nyxuri/conf.d/*.toml (字典序)
  < ~/.local/state/nyxuri/overrides.toml
```

- **表递归合并，标量/数组整值覆盖**：由 `shell/services/config/ConfigLayerEngine.js` 的 `deepMerge` 执行。
- **来源追踪 (`OriginIndex`)**：`ConfigService.originOf(path)` 返回 `{ layer: "default" | "user" | "override", source }`，支持设置页一键重置单个键或清空全部 `overrides.toml`。
- **显式合并导出**：用户仅在设置 → Shell 页主动点击「合并 GUI 覆写到 config.toml」时，才由 `ConfigService.promoteOverridesToUserConfig()` 将最小有效配置写回 `config.toml` 并清空 `overrides.toml`。

## 3. 声明式 Schema 与防崩降级

- `shell/services/config/SchemaDefs.js` 与 `ConfigSchema.js` 定义各域字段类型、取值枚举、边界与动态默认值回调（`StandardPaths` / `$LANG`）。
- 任一字段损坏仅局部回退默认值并在 `ConfigService.diagnostics` 记录诊断条目（设置页横幅提示），绝不抹除相邻有效键；整个文件语法错误进入 `degraded` 只读降级模式，**原文件一字节不动**。
- `ConfigService` 与 `SessionState` 均采用 `_writeInFlight` + 最近写入文本比对，消除自写触发 `FileView` 监视器导致的全量重载风暴，并按节级差量仅对真实变更的域发 `sectionChanged`。
- `[idle.pluggedIn]` 为接电策略，接电时覆盖普通 `[idle]` 的各阶段启用状态与等待时间；默认调暗、锁屏、关屏和挂起均关闭。手动「保持唤醒」仍沿用普通策略的 inhibitor 选项。

例如接电后只在 600 秒后锁定会话：

```toml
[idle.pluggedIn]
lockEnabled = true
lockTimeout = 600
displayOffEnabled = false
suspendEnabled = false
```

### 界面样式与还原

「设置 → 主题 → 样式」按需读取 `shell/commons/assets/style-presets.json`。Shell 与 Studio 共用这六组数据。
每条记录只投影 `theme.matugenScheme` 和下表中标为「是」的 `[effects]` 字段。
选中态按当前值计算。手动微调后，若不再匹配内置或已保存样式，界面会显示「自定义」。

| `[effects]` 字段 | 取值 | 默认 | 随样式切换 |
| --- | --- | --- | --- |
| `shellDensityScale` | 0.75–1.25 | 1 | 是 |
| `shellFontScale` | 0.75–1.5 | 1 | 是 |
| `shellStrongText` | 布尔 | false | 是 |
| `shellCornerRadiusScale` | 0–2 | 1 | 是 |
| `shellBackgroundOpacity` | 0–1 | 1 | 是 |
| `shellContentTransparency` | 0–0.95 | 0.9 | 是 |
| `shellGlobalBorderEnabled` | 布尔 | false | 是 |
| `shellGlobalBorderOpacity` | 0–1 | 0.35 | 是 |
| `shellBlurEnabled` | 布尔 | true | 是 |
| `shellMotionScheme` | `expressive`、`standard` | `expressive` | 是 |
| `shellMotionSpeedScale` | 0.5–2 | 1 | 是 |
| `shellReducedMotion` | 布尔 | false | 否 |
| `shellBlurXray` | 布尔 | true | 否 |

- `ThemeStyleValues.js` 先按 Schema 验证整条记录，再批量设置已知字段。一次选择只提交一次。
  配色方案变化时走 `ThemeService.setMatugenScheme` 和现有[取色管线](theme-pipeline.md)，正在启用的应用模板仍按原设置渲染。
  选择样式保留壁纸、明暗模式、字体家族和减弱动态效果的偏好。
- **撤销**保留本次 Shell 会话内上一次切换前的值。**恢复配置文件中的样式**读取 `ConfigService.userBase`，
  只还原上述样式字段，保留其他 GUI 覆写与已保存样式。各控件的单独重置按钮使用 Schema 默认值。
- **复制样式 TOML**只在点击时将一份 `[theme]` 和 `[effects]` 片段写到剪贴板，使用现有 `Toml.stringify`。
  片段不含样式名称、路径或其他配置，便于手动导入 Studio。复制操作不读剪贴板，不保存配置。
- 具名样式保存在 `[[interfaceStyles.saved]]`，通过现有差量存储写入 `overrides.toml`。每条包含
  `name`、`theme`、`effects`，最多 8 条，名称最多 32 个 UTF-16 码元。保存、重名检测和删除均在本地完成。
  名称重复、字段缺失或取值越界时保留原数据并暂停编辑该列表。删除前按名称和值重新核对，避免配置重载后误删其他行。
- 现有 `[theme.fonts]` 的 `renderType`、`hinting` 和 `uiWeight` 与新字段一并经 Schema 校验。
  老配置缺键沿用默认值。覆盖测试见 `tests/shell/ui/test_interface_styles.py` 与 `test_style_backend.py`。

## 4. Python CLI 对齐与 Schema 8 冻结

- `nyxuri/system/shell_config.py`（纯标准库 `tomllib`）按同等优先级（`config.toml` → `conf.d/*.toml` → `overrides.toml`）为 `nyxuri/host/theme.py` 与 `nyxuri/host/shell.py` 供应只读有效配置（IPC 不可用时兜底）。
- **Schema 8 是唯一格式**：不再提供 v2–v7 版本链或 `ConfigMigrations.js`；`ConfigService.schemaVersion = 8`，写入的 `config.toml`/`overrides.toml` 头戳与有效 `configVersion` 恒为 8。
- 读取当前 schema 8 文件时，缺键走当前默认值，未知键/旧键不识别也不迁移；`PersonalizationConfig.loadFromObject` 直接消费解析后的树，没有 `resolveBarLayouts`/`configVersionDirty` 之类的迁移分支。
- 运行时易变键（`idle.inhibited`、`preferences.dndEnabled`、`preferences.drawerGridLayout`、`preferences.systemCards`、`preferences.controlPlaneResourceSampling`、`wallpaper.recentColors`）在配置分层前被 `ConfigService._stripRuntimeKeys` 剥离，由 `SessionState` 独占持有于 `session.toml`。
