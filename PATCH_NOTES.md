# winui-mcp-server（fork 说明）

本仓库是 [whyb/winui_mcp_server](https://github.com/whyb/winui_mcp_server) `v0.3.0`（提交 `d1034c2`）的 fork，已并入上游完整源码，并叠加针对 0.3.0 的修复：解决「UIA 桌面根节点枚举被个别无响应窗口拖住 60~120 秒」导致的 `list_windows` / `discover` / `dump_tree` 等全部超时问题。

## 症状

- MCP 工具调用报 `MCP error -32001: Request timed out`。
- 任何从桌面根节点（`GetRootControl().GetChildren()` / `FindAll`）出发的 UIA 查询都卡约 120 秒。
- 按窗口句柄查询（`ElementFromHandle`）以外的常规查找全部不可用。

## 根因

UIA 桌面根枚举会遍历所有顶层窗口的 provider。当系统中某个第三方应用的 UIA provider 无响应时（实测某网盘客户端的常驻窗口 `DuiHostWnd` / `Chrome_WidgetWin` 等，单独调 UIA 需 60~120 秒），整个根枚举被拖满超时。与杀毒/安全软件无关。

验证方法：`Win32 EnumWindows` 枚举全部顶层窗口仅需约 1ms；逐个 HWND 用子进程加超时调用 `ElementFromHandle` + `FindAll(TreeScope_Subtree)`，即可定位到卡住的窗口。

## 修复内容

- `winui_mcp/driver.py`
  - 新增 `_enum_top_level_windows()`：用 Win32 `EnumWindows` + `GetWindowTextW` / `GetClassNameW` / `IsWindowVisible` 枚举顶层窗口。
  - `_find_window_by_title()`：改为 Win32 匹配标题/类名，命中后用 `auto.ControlFromHandle(hwnd)` 绑定 UIA。
  - `_find_window_by_process()`：改为 Win32 枚举 + PID→进程名匹配，再按 HWND 绑定，避免触碰无响应窗口。
  - `AppDriver.get_search_roots()`：改为只收集同 PID 的可见顶层窗口（`ControlFromHandle`）。
  - `AppDriver.get_foreground_window()`：改用 `GetForegroundWindow()` + PID 判断。
- `winui_mcp/skills_library.py`
  - `list_windows()`：改为纯 Win32 元数据输出（class / title / pid / process_name / handle），不再触发任何 UIA 根枚举。

修复后：`list_windows` 约 0.02s，`discover` / `dump_tree` 约 0.2s（原来均超过 120s 超时）。

## 文件说明

- `winui_mcp/`、`tests/`、`pyproject.toml`、`uv.lock` 等：上游 `v0.3.0` 完整源码与测试。
- 修复落在：`winui_mcp/driver.py`、`winui_mcp/skills_library.py`；另在 `pyproject.toml` 将依赖固定为 `mcp[cli]>=1.0,<2`（mcp 2.x 移除了 FastMCP）。
- `patches/winui-mcp-server-0.3.0-root-enum-fix.patch`：相对 0.3.0 上游原版的 unified diff（仅驱动/技能两文件）。
- `apply.ps1`：把修补后的两个文件复制到已安装的 uv tool 目录。

## 源码构建与测试

```powershell
uv sync                 # 按 uv.lock 安装依赖（mcp 1.27.2）
uv run python -m unittest discover -s tests -v
uv build                # 产物在 dist/
```

## 安装与部署

```powershell
# 1) 安装（注意：必须固定 mcp<2，mcp 2.x 移除了 FastMCP；该包提供的可执行文件名为 winui-mcp）
uv tool install --force --with "mcp<2" winui-mcp-server

# 2) 应用修补
pwsh -File .\apply.ps1
```

MCP 配置（`~/.codebuddy/mcp.json`）：

```json
{
  "mcpServers": {
    "winui": {
      "type": "stdio",
      "command": "C:/Users/<you>/.local/bin/winui-mcp.exe",
      "args": []
    }
  }
}
```

注意：
- `command` 请使用**正斜杠**路径（部分 IDE 的 MCP 启动器会吞掉反斜杠，导致 `C:Users...` 找不到命令）。
- 文档里的 `uvx winui-mcp-server` 在 0.3.0 不可用，包只提供 `winui-mcp(.exe)`；也可用 `uvx --from winui-mcp-server winui-mcp`（同样需 `--with "mcp<2"`）。
- 修改后需重连（Reconnect）MCP 或重启 IDE 才会加载新代码。

## 还原

```powershell
uv tool install --force --with "mcp<2" winui-mcp-server
```

## 已知限制

- 该修复只规避桌面根枚举；若直接操作一个 UIA provider 本身无响应的应用窗口，速度仍取决于该应用。
- 自绘 UI 应用（UIA 树几乎为空）仍需截图 + 坐标点击，本修复不涉及。
