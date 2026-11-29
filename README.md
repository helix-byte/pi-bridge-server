# Pi Bridge MCP

把 [Pi Coding Agent](https://www.npmjs.com/package/@earendil-works/pi-coding-agent) 以 MCP（Model Context Protocol）标准接入 VS Code Copilot，
让 Copilot 可以把任务**委派**给 Pi 执行，并在仓库内附带两个协作技能与一个委派子代理。

> **本仓库的唯一目的**：把整套「Copilot + Pi Bridge MCP + Pi SubAgent + 技能」打包成可复制环境。
> 在新电脑上 `git clone` 后，按本文档执行**一次**配置即可复用。

---

## 目录

- [架构与原理](#架构与原理)
- [能力清单](#能力清单)
- [前置依赖](#前置依赖)
- [项目级配置（4 步）](#项目级配置4-步)
- [验证清单](#验证清单)
- [派发给 Agent 的提示词模板](#派发给-agent-的提示词模板)
- [已知问题与排错](#已知问题与排错)
- [安全提示](#安全提示)
- [仓库结构](#仓库结构)

---

## 架构与原理

```mermaid
flowchart LR
    U["你"] -->|提问| C["VS Code Copilot<br/>（主智能体）"]
    C -->|"@Pi_Delegator 或直接调用"| M["pi-bridge MCP Server<br/>server.py（stdio）"]
    M -->|"subprocess: pi -p PROMPT"| P["Pi Coding Agent CLI<br/>（npm 全局包）"]
    P -->|最终输出| M
    M -->|文本结果| C
    C -->|回答| U

    S1[".agents/skills/<br/>git-commit-info<br/>github-flow"] -.->|自动加载| C
    S2[".github/agents/<br/>Pi_Delegator.agent.md"] -.->|子代理| C
```

**数据流说明**

1. VS Code 通过 `.mcp.json` 以 `stdio` 方式启动 `server.py`；
2. `server.py` 暴露唯一工具 `ask_pi(prompt)`；
3. `ask_pi` 用 `subprocess` 调用本机 `pi` CLI，并回传其 `stdout`；
4. `.agents/skills/` 中的技能与 `.github/agents/` 中的子代理由 Copilot 自动发现，无需额外注册。

> MCP 服务是**无状态**的：每次调用都是独立的 `pi -p` 进程，默认超时 300 秒。

---

## 能力清单

| 能力 | 位置 | 作用 |
| --- | --- | --- |
| `ask_pi` 工具 | [`server.py`](./server.py) | 把任意提示词委派给 Pi，返回其最终输出 |
| `Pi_Delegator` 子代理 | [`.github/agents/Pi_Delegator.agent.md`](./.github/agents/Pi_Delegator.agent.md) | 严格只调用 `ask_pi`，把请求原样转交 Pi |
| `git-commit-info` 技能 | [`.agents/skills/git-commit-info/SKILL.md`](./.agents/skills/git-commit-info/SKILL.md) | 生成 gitmoji + 约定式中文提交信息 |
| `github-flow` 技能 | [`.agents/skills/github-flow/SKILL.md`](./.agents/skills/github-flow/SKILL.md) | 按 GitHub Flow 管理分支、PR 与合并 |
| 一键配置脚本 | [`scripts/setup.ps1`](./scripts/setup.ps1) | 环境自检、生成 `.mcp.json`、执行 `uv sync` |

---

## 前置依赖

| 依赖 | 版本要求 | 检查命令 | 预期输出 |
| --- | --- | --- | --- |
| Git | 任意较新版本 | `git --version` | `git version 2.x` |
| uv | 建议 ≥ 0.5 | `uv --version` | `uv 0.x.x` |
| Python | **≥ 3.12** | `uv python find 3.12` | 输出 `python.exe` 的绝对路径 |
| Node.js | **≥ 22.19.0** | `node --version` | `v22.19.0` 或更高 |
| Pi CLI | ≥ 1.6 | `pi --version` | `1.x.x` |
| VS Code | 支持 MCP 的版本 | - | 需启用 Copilot Chat |

### 安装命令

```powershell
# 1) uv（若未安装）
powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"

# 2) Python 3.12（由 uv 管理，无需手动装）
uv python install 3.12

# 3) Node.js 22 LTS（任选其一）
winget install OpenJS.NodeJS.LTS

# 4) Pi Coding Agent（提供 pi 命令）
npm install -g @earendil-works/pi-coding-agent

# 5) 确认 pi 可执行
pi --version
```

> **Windows 注意**：`npm install -g` 会生成 `pi`（Unix shim，无扩展名）、`pi.cmd`、`pi.ps1`。
> 无扩展名的 `pi` **无法被直接执行**，[`server.py`](./server.py) 已按 `.exe` → `.cmd` → `.bat` → `.ps1`
> 的顺序自动挑选可执行的那个，无需手动处理。

---

## 项目级配置（4 步）

### 第 1 步：克隆仓库

```powershell
git clone <仓库地址>
cd pi-bridge-server
```

### 第 2 步：一键配置（推荐）

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
```

该脚本会：

1. 自检 `git` / `uv` / `Python 3.12` / `Node.js` / `pi`，逐项打印 `[OK]` 或 `[FAIL]`；
2. 依据 [`.mcp.json.example`](./.mcp.json.example) 生成本机专用 `.mcp.json`（写入真实绝对路径）；
3. 执行 `uv sync` 安装依赖并创建 `.venv`。

预期输出结尾：

```text
已生成: <仓库路径>\.mcp.json
  repoRoot : <仓库路径>
  server.py: <仓库路径>\server.py

执行 uv sync ...
Installed 29 packages in 0.3s

配置完成。下一步：在 VS Code 中重新加载窗口，并确认 pi-bridge MCP 服务已启动。
```

<details>
<summary>使用 Windows 自带的 PowerShell 5.1</summary>

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
```

脚本已兼容 5.1（自动设置 UTF-8 控制台编码并以无 BOM 写入 JSON）。
</details>

<details>
<summary>手动配置（等价做法）</summary>

```powershell
# 1) 安装依赖
uv sync

# 2) 把 .mcp.json.example 复制为 .mcp.json
Copy-Item .mcp.json.example .mcp.json

# 3) 编辑 .mcp.json，把两个占位符替换为本机真实路径（注意 JSON 中反斜杠要写成 \\）
#    __REPO_ROOT__  -> D:\\path\\to\\pi-bridge-server
#    __SERVER_PY__  -> D:\\path\\to\\pi-bridge-server\\server.py
```

</details>

### 第 3 步：让 VS Code 识别 MCP 服务

1. 用 VS Code 打开**本仓库作为工作区根目录**（`File > Open Folder`）；
2. `Ctrl+Shift+P` → **Developer: Reload Window**；
3. 打开 Copilot Chat，`Ctrl+Shift+P` → **Chat: Open Customizations** → **MCP Servers**，
   确认 `pi-bridge` 处于已启用状态（首次会弹出信任确认，选择信任 / 允许）。

### 第 4 步：配置 GitHub 凭据（仅推送代码时需要）

```powershell
# 从用户环境变量读取，避免明文写入文件
$env:GITHUB_TOKEN
```

若为空，则在**用户级**环境变量中设置（设置后需重启终端与 VS Code）：

```powershell
[Environment]::SetEnvironmentVariable('GITHUB_TOKEN', '<你的 PAT>', 'User')
```

Token 需要 `repo` 权限（只读克隆可更低）。

---

## 验证清单

按顺序执行，全部通过即代表环境可用。

### 1. 依赖可导入

```powershell
uv run python -c "from mcp.server import MCPServer; print('mcp ok')"
```

预期：`mcp ok`

### 2. 配置已生成且为合法 JSON

```powershell
Get-Content .mcp.json -Raw | ConvertFrom-Json | Select-Object -ExpandProperty mcpServers
```

预期：打印出 `pi-bridge` 节点，且 `args` 中的路径指向本机真实位置。

### 3. Pi CLI 可独立运行

```powershell
pi --version
```

预期：`1.x.x`

### 4. MCP 工具在 Copilot 中可见

在 Copilot Chat 中提问：

```text
列出当前可用的 MCP 工具中属于 pi-bridge 的那一个。
```

预期：回答中出现 `ask_pi`。

### 5. `ask_pi` 冒烟测试

```text
请调用 ask_pi 工具，prompt 参数传：Reply with exactly: PIBRIDGE_OK
```

预期：返回内容包含 `PIBRIDGE_OK`。

若返回以下任一错误，请查[排错](#已知问题与排错)：

| 返回内容 | 含义 |
| --- | --- |
| `错误：找不到 pi 命令...` | `pi` 不在 PATH 中 |
| `错误：执行 Pi 时发生未知异常：[WinError 193]` | `.cmd` shim 未正确解析（旧版 `server.py`） |
| `错误：Pi 执行超时（300 秒）` | Pi 任务耗时过长或卡住 |
| `Pi 执行失败（退出码 N）` | Pi 自身报错，关注随附的 stderr |

---

## 派发给 Agent 的提示词模板

在新电脑上打开空白项目后，把下面这段（替换仓库地址）直接发给负责该项目的 Agent：

```text
请在当前项目中配置「Copilot + Pi Bridge MCP + Pi SubAgent + 技能」环境。

仓库地址：<把这里替换为仓库 URL>
参考文档：仓库根目录的 README.md

要求：
1. 先检查前置依赖：git、uv、Python >= 3.12、Node.js >= 22.19、pi（npm 包 @earendil-works/pi-coding-agent）。
   缺失的项请先安装，并给出每条命令的输出。
2. 把仓库克隆到合适的目录，进入仓库根目录。
3. 执行：pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
   （若本机没有 pwsh，改用：powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1）
4. 用 README.md「验证清单」逐条验证，并汇报每一步的实际输出。
5. 完成后告诉我：仓库路径、.mcp.json 内容、5 项验证结果。
6. 不要修改 server.py 与技能文件内容；不要提交 .mcp.json（它含本机绝对路径，已在 .gitignore 中）。
```

---

## 已知问题与排错

| 现象 | 原因 | 解决 |
| --- | --- | --- |
| `error: failed to remove directory ...\.venv\Lib: 拒绝访问` | 正在运行的 MCP 服务占用了 `.venv` | 关闭 VS Code 或停用 `pi-bridge` MCP 后重试 `uv sync` |
| Python 版本不匹配报错 | 本机无 3.12+ | `uv python install 3.12`，再执行 `uv sync` |
| MCP 服务未出现在 Customizations 中 | 未以仓库根目录打开工作区，或 `.mcp.json` 不存在 | 确认 `.mcp.json` 在**工作区根**，然后 Reload Window |
| `ask_pi` 返回 `WinError 193` | 命中了无扩展名的 Unix shim `pi` | 升级到本仓库最新 `server.py`（已按 PATHEXT 顺序解析） |
| 用 PowerShell 5.1 执行脚本报语法错误 | `.ps1` 文件编码缺少 BOM，5.1 会按 ANSI 解析中文 | 本仓库 `setup.ps1` 已保存为 **UTF-8 with BOM**；若自行编辑请保持该编码 |
| `ask_pi` 返回乱码 | 子进程输出编码非 UTF-8 | 本仓库 `server.py` 已显式 `encoding="utf-8"` |
| `pi` 命令找不到 | 未安装或未加入 PATH | `npm install -g @earendil-works/pi-coding-agent` 后重开终端 |
| 长任务超时 | `ask_pi` 默认 300 秒 | 拆分任务；或按需调整 [`server.py`](./server.py) 中的 `timeout` |
| `git push` 401 | 未提供凭据 | 使用 `GITHUB_TOKEN`（见 [第 4 步](#第-4-步配置-github-凭据仅推送代码时需要)） |

---

## 安全提示

- **`GITHUB_TOKEN` 绝不入库**：仅从环境变量读取，不写入任何文件、不提交、不粘贴到聊天里。
- **`.mcp.json` 不入库**：它包含本机绝对路径，已加入 [`.gitignore`](./.gitignore)；
  仓库只跟踪不敏感的模板 [`.mcp.json.example`](./.mcp.json.example)。
- **MCP 服务以你的用户权限运行**：`ask_pi` 会执行本机 `pi` CLI，该 CLI 具备读写文件与执行命令的能力。
  仅在你信任该仓库的前提下启用。
- **public 仓库**：本仓库不含任何凭据；提交前请再次确认没有把 `.env`、Token 或本地路径带进 Git。

---

## 仓库结构

```text
.
├── .agents/
│   └── skills/
│       ├── git-commit-info/SKILL.md      # 提交信息生成技能
│       └── github-flow/SKILL.md          # GitHub Flow 工作流技能
├── .github/
│   └── agents/Pi_Delegator.agent.md      # 只调用 ask_pi 的委派子代理
├── scripts/
│   └── setup.ps1                         # 环境自检 + 生成 .mcp.json + uv sync（UTF-8 with BOM）
├── .gitignore
├── .mcp.json.example                     # MCP 配置模板（含占位符）
├── .python-version                       # 3.12
├── pyproject.toml                        # 依赖定义（mcp >= 2.3.0）
├── uv.lock                               # 锁定的依赖版本
├── server.py                             # MCP 服务，暴露 ask_pi
├── main.py                               # 脚手架示例入口（可忽略）
└── README.md
```

---

## 常见问题

**Q：为什么用 `uv run --project <根目录>` 而不是 `python server.py`？**
A：`--project` 让 uv 始终使用仓库的 `.venv` 与 `uv.lock`，无论 MCP 的启动 cwd 在哪都能正确解析依赖。

**Q：可以多个 VS Code 窗口同时使用吗？**
A：可以。每个窗口会各起一个 `server.py` 进程；但请避免在服务运行时执行 `uv sync`（会争用 `.venv`）。

**Q：Pi 和 Copilot 是什么关系？**
A：两者独立。Copilot 是主对话智能体；Pi 是被调用的外部 CLI。`ask_pi` 只是把提示词转交出去，
所有代码改动仍由调用它的智能体流程决定。
