# AGENT.md

本文件面向在本仓库中工作的 AI 编码代理（Claude Code / Copilot / Pi 等）。
其中描述的约定**优先于通用编程习惯**；与通用最佳实践冲突时，以本文件为准。
全部输出（回复、注释、提交信息、文档）使用**简体中文**。

---

## 1. 项目概述

**pi-bridge-mcp** 是一个 MCP（Model Context Protocol）服务器，把 [Pi Coding Agent](https://www.npmjs.com/package/@earendil-works/pi-coding-agent) 接入 VS Code Copilot 等 MCP 宿主，使主智能体可以把任务**委派**给本机的 `pi` CLI 执行。

- **性质**：单文件服务（`server.py`）为主的最小化桥接层，无业务数据、无数据库、无网络服务端口。
- **暴露能力**：唯一 MCP 工具 `ask_pi(prompt: str) -> str`，内部以子进程方式执行 `pi -p <prompt>`，返回其 `stdout`。
- **仓库的第二目的**：把整套「Copilot + Pi Bridge MCP + Pi 子代理 + 协作技能」打包为**可复制环境**，换机后 `git clone` + 跑一次 `scripts/setup.ps1` 即可复用。
- **主分支**：`main`（远端 `origin`）。所有改动走特性分支 + PR。

> 关键认知：MCP 服务是**无状态**的。每次 `ask_pi` 调用都是一次独立的 `pi -p` 进程，无会话记忆、无上下文复用，默认超时 300 秒。

---

## 2. 技术栈与依赖

| 类别 | 选型 | 说明 |
| --- | --- | --- |
| 语言 | Python **≥ 3.12**（`.python-version` 固定为 `3.12`） | 使用了 `str \| None` 等现代类型语法 |
| 包管理 | **uv** | `pyproject.toml` + `uv.lock` 锁定；虚拟环境为仓库内 `.venv` |
| MCP SDK | `mcp >= 2.3.0`（锁定 2.3.0） | 使用 `from mcp.server import MCPServer` 与 `@mcp.tool()` 装饰器 |
| 外部 CLI | `pi`（npm 全局包 `@earendil-works/pi-coding-agent`，≥ 1.6） | 运行时必需，不随仓库安装 |
| 前置运行时 | Node.js ≥ 22.19.0（供 `pi` 使用） | 本体代码不依赖 Node |
| 脚本运行时 | PowerShell 5.1 或 PowerShell 7（`pwsh`） | `scripts/setup.ps1` 需兼容两者 |
| 宿主 | VS Code + Copilot Chat（支持 MCP） | 通过工作区根目录的 `.mcp.json` 以 `stdio` 启动服务 |

**没有引入**：测试框架、lint/format 工具、CI 流水线、打包发布配置。新增这类基础设施属于「工程决策」，需先与用户确认，不要擅自引入。

---

## 3. 目录结构说明

```text
.
├── AGENT.md                              # 本文件：面向 AI 代理的仓库约定
├── README.md                             # 面向人类用户的部署与排错文档（最权威的安装说明）
├── server.py                             # 核心：MCP 服务，暴露 ask_pi
├── main.py                               # 脚手架示例入口，无实际用途，不要在此加逻辑
├── pyproject.toml                        # 项目元数据与依赖（mcp >= 2.3.0）
├── uv.lock                               # 依赖锁定文件，必须与 pyproject.toml 同步提交
├── .python-version                       # 3.12
├── .mcp.json.example                     # MCP 配置模板，含 __REPO_ROOT__ / __SERVER_PY__ 占位符
├── .mcp.json                             # 本机生成物（含绝对路径），已 gitignore，禁止提交
├── .gitignore
├── .agents/
│   └── skills/
│       ├── git-commit-info/SKILL.md      # 技能：gitmoji + 约定式中文提交信息
│       └── github-flow/SKILL.md          # 技能：GitHub Flow 分支/PR/合并流程
├── .github/
│   └── agents/Pi_Delegator.agent.md      # 子代理：仅调用 ask_pi，原样转交请求
├── scripts/
│   └── setup.ps1                         # 环境自检 + 生成 .mcp.json + uv sync
└── .venv/                                # uv 创建的虚拟环境（gitignore）
```

**归属约定**

- `server.py` 是唯一需要维护的运行时代码；其余 `.py` 文件均为占位。
- `.agents/skills/*/SKILL.md` 与 `.github/agents/*.agent.md` 是**产品交付物的一部分**（供 Copilot 自动发现），修改等同功能变更，需同步更新 README。
- `.mcp.json` 属个人环境产物，永不出现在提交中。

---

## 4. 开发与构建 / 测试命令

### 4.1 环境初始化

```powershell
# 一键配置（自检 + 生成 .mcp.json + uv sync）
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1

# 仅自检，不写文件
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1 -CheckOnly

# 跳过依赖同步
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1 -SkipSync
```

无 `pwsh` 时用系统自带 `powershell`（脚本已兼容 5.1）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1
```

### 4.2 依赖操作

```powershell
uv sync                                  # 安装/同步 .venv
uv add <pkg>                             # 新增依赖（会同时改 pyproject.toml 与 uv.lock）
uv lock                                  # 只重算锁文件
uv run python -c "from mcp.server import MCPServer; print('mcp ok')"   # 依赖可导入性校验
```

### 4.3 手动启动与冒烟测试

```powershell
# stdio 方式启动服务（前台阻塞，Ctrl+C 退出）
uv run --project . python server.py

# 不需要真实启动服务也能校验的关键点：pi 命令解析
pi --version
```

服务本身没有单元测试；**验收方式**是在 Copilot Chat 中执行冒烟测试：

```text
请调用 ask_pi 工具，prompt 参数传：Reply with exactly: PIBRIDGE_OK
```

预期返回包含 `PIBRIDGE_OK`。完整 5 步验证清单见 `README.md` 的「验证清单」章节。

### 4.4 语法 / 静态检查（临时手段）

仓库未配置 linter，最少做语法与导入自检：

```powershell
uv run python -m compileall -q server.py
uv run python -c "import ast, pathlib; ast.parse(pathlib.Path('server.py').read_text(encoding='utf-8'))"
```

---

## 5. 代码风格与提交规范

### 5.1 Python 风格

- 遵循 PEP 8；4 空格缩进；UTF-8 无 BOM；换行符 LF（`.ps1` 除外，见下）。
- 模块级顺序：`import` 标准库 → 第三方库 → 本地；本仓库无本地包，故只有前两组。
- 类型注解：函数签名必须标注参数与返回类型，允许 `str | None` 现代语法（Python 3.12）。
- 文档字符串：使用 `"""..."""` 中文说明，公开函数（尤其是 MCP 工具）需写清**何时使用**与 `Args` 段——工具描述会直接进入模型上下文，措辞要面向智能体。
- 注释只解释**非显而易见的约束**（如 Windows `.cmd` shim、编码、超时原因），不复述代码。
- 错误处理：`ask_pi` 采用「返回错误字符串」而非抛异常，保证 MCP 调用方始终拿到可读结果；新增工具应沿用该风格。
- 文本 I/O 必须显式指定编码（`encoding="utf-8", errors="replace"`），避免 Windows 默认 GBK 导致乱码。
- 命令拼装一律用列表形式传给 `subprocess.run`，不要用 `shell=True` 拼字符串。

### 5.2 PowerShell 脚本风格（`scripts/setup.ps1`）

- **必须保存为 UTF-8 with BOM**：Windows PowerShell 5.1 在无 BOM 时会按 ANSI 解析中文，导致语法错误。
- 面向 5.1 兼容编写：不使用 `??`、`-Parallel`、`Get-Content -AsByteStream` 等 7.x 专有语法。
- 写 JSON 文件用 `[System.IO.File]::WriteAllText($path, $content, [System.Text.UTF8Encoding]::new($false))`，避免 BOM 破坏 JSON。
- 路径中的反斜杠在写入 JSON 前需 `.Replace('\', '\\')`。
- 检查项统一用 `Write-Check` 输出 `[OK]/[FAIL]`，失败计数后以非零码退出。

### 5.3 提交规范（强制）

采用 **gitmoji + 约定式提交**，`type` 保留英文枚举，`scope`/`subject`/`body`/`footer` 全部中文。详细规则见技能 [`.agents/skills/git-commit-info/SKILL.md`](./.agents/skills/git-commit-info/SKILL.md)。

```text
<gitmoji> <type>(<中文scope>): <中文subject，50 字内>

- 背景：<一句话原因>
- 改动：
  - <文件或模块>：<具体改动点>
  - <文件或模块>：<具体改动点>
- 影响：<影响范围，无则写「无」>

<中文 footer：需求关联 / 修复场景 / 兼容说明 / 自测情况>
```

- `body` 与 `footer` **必填**，禁止只有单行标题。
- 表情与 `type` 之间无空格。常用映射：`feat` ✨、`fix` 🐞、`docs` 📝、`refactor` ♻️、`chore` 🔧、`build` 📦、`style` 🌈、`test` ✅、`merge` 🔀、`revert` 🔄、`init` 🎉。
- 一次功能的多文件改动**合并为一条提交**，不拆零散小提交；提交保持单一意图、可独立回退。

### 5.4 分支与协作规范（强制）

遵循 GitHub Flow，详见 [`.agents/skills/github-flow/SKILL.md`](./.agents/skills/github-flow/SKILL.md)。

- 禁止直接向 `main` 提交或推送；从最新 `main` 切出特性分支。
- 命名：`<type>/<简短中文描述>`，如 `feature/ask_pi超时配置`、`fix/pi路径解析`、`docs/换机配置`。
- 推送 `git push -u origin <分支名>`，通过 PR 合并；PR 正文写「背景 / 改动 / 自测」。
- 合并、变基、强推、删除分支等破坏性操作**必须先获得用户确认**。
- 禁止静默丢弃用户未提交的改动（先询问 stash / 提交 / 放弃）。

#### 合并方式与目标分支结构（强制）

合并一律使用 `--no-ff` 合并提交，**禁止 Squash merge 与 Rebase merge**：二者会把分支压平为单父提交，丢失分支结构痕迹。合并提交信息格式为 `🔀 merge(主分支): 合并 <分支名> 分支`，正文采用「背景 / 改动 / 影响」三段式。

以下为 `46f8e04` 到 `45e14d5` 区间的真实历史，可作为目标形态参照：

```text
*   45e14d5 🔀 merge(主分支): 合并 docs/换机配置 分支
|\
| * 72eec44 📝 docs(项目文档): 补齐换机配置文档并修复跨机可用性问题
|/
*   325bca9 🔀 merge(主分支): 合并 docs/技能文档规范调整 分支
|\
| * 27ef04a 📝 docs(技能文档): 补充合并类型并统一分支命名为简短中文描述
|/
*   4063a84 🔀 merge(智能体工程配置): 合并 chore/智能体配置 分支
|\
| * 95fb1a1 🔧 chore(智能体技能): 新增提交信息与分支流程技能配置
| * 8c4640b 🔧 chore(智能体工程配置): 新增 Pi 委派代理与 MCP 服务配置
|/
* 46f8e04 🔀 merge(Pi 桥接服务): 合并 feature/MVP 分支的 ask_pi 能力实现
```

`46f8e04` 是上一层合并提交（第二父 `979081f`），作为基线；其上依次叠加 `4063a84`、`325bca9`、`45e14d5` 三条独立合并记录，每条分支均从当前主线切出后以 `--no-ff` 回到主线。

- 每条特性分支都从当前主线合并点切出，禁止在分支内部挂接其他分支历史，避免出现 `|\|` 交叉。
- 合并提交第一父为主线，第二父为该分支末次提交；正文「合入提交」哈希必须与第二父一致。
- 历史已压平时，可用 `git commit-tree` 按原 tree、原作者与时间戳重建，`--force-with-lease` 推送后校验根树哈希与内容零差异。

---

## 6. 关键架构与模块职责

### 6.1 数据流

```text
用户 → VS Code Copilot（主智能体）
     → pi-bridge MCP Server（server.py，stdio）
     → subprocess: pi -p <prompt>
     → stdout 文本 → 主智能体 → 用户
```

### 6.2 模块职责

**`server.py`（核心，唯一需维护的运行时代码）**

1. 创建单例服务：`mcp = MCPServer("pi-bridge", version="1.0.0")`。
2. `resolve_pi() -> str | None`：解析 `pi` 可执行文件绝对路径。
   - 非 Windows：`shutil.which("pi")`。
   - Windows：npm 会同时生成 `pi`（Unix shim，无扩展名）、`pi.cmd`、`pi.ps1`。无扩展名的 `pi` 无法被 `CreateProcess` 执行（`WinError 193`），因此必须按 `.exe` → `.cmd` → `.bat` 顺序挑选；仅有 `.ps1` 时交由 `pwsh` 执行。
3. `ask_pi(prompt)`：MCP 工具，负责
   - 未找到 `pi` → 返回中文错误串；
   - `.ps1` 场景改写为 `["pwsh", "-NoProfile", "-File", pi_path, "-p", prompt]`；
   - `subprocess.run(..., capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300)`；
   - 超时/异常/非零退出码分别返回可读错误串（非零退出附 `stderr or stdout`）；
   - 成功返回 `stdout.strip()`。
4. `if __name__ == "__main__": mcp.run()` —— 以 **stdio** 传输运行。

**`scripts/setup.ps1`**

- 依赖自检：`git` / `uv` / `uv python find 3.12` / `node`（≥22.19）/ `pi`，逐项 `[OK]/[FAIL]` + 安装提示。
- 由 `.mcp.json.example` 替换占位符生成本机 `.mcp.json`；已存在且内容不同时先备份为 `.mcp.json.bak`。
- 执行 `uv sync --project <repoRoot>`。
- 参数：`-SkipSync`（不装依赖）、`-CheckOnly`（只自检不写文件）。
- 退出码：0 成功；1 有缺失项或同步失败。

**`.mcp.json.example`**

- MCP 启动方式：`uv run --project <repoRoot> python <repoRoot>/server.py`。
- 用 `--project` 而非裸 `python`：保证无论宿主的 cwd 是什么，都使用仓库的 `.venv` 与 `uv.lock`。

**`.github/agents/Pi_Delegator.agent.md`**

- `tools: ['pi-bridge/*']` 严格限定只能调用 `ask_pi`；职责是把用户请求**原样**转交并**完整**回传结果，不自行回答、不解释、不增删。

**`.agents/skills/`**：Copilot 自动发现的技能，分别约束提交信息与分支流程。

---

## 7. 常见任务指引与注意事项

### 7.1 常见任务

| 任务 | 做法 |
| --- | --- |
| 修改 `ask_pi` 行为（超时、参数） | 只改 `server.py`；同步更新 README「已知问题与排错」中的超时说明 |
| 新增一个 MCP 工具 | 在 `server.py` 用 `@mcp.tool()` 装饰，写中文 docstring（含 `Args`），沿用「返回错误字符串」风格；随后更新 README 能力清单与 `Pi_Delegator` 的工具授权范围（如适用） |
| 升级 MCP SDK | `uv add "mcp>=x.y"`，确认 `from mcp.server import MCPServer` 与 `@mcp.tool()` 仍可用；提交需同时包含 `pyproject.toml` 与 `uv.lock` |
| 调整环境自检项 | 改 `scripts/setup.ps1`，保持 5.1 兼容、UTF-8 with BOM、`[OK]/[FAIL]` 输出风格，并同步 README 前置依赖表 |
| 更新部署文档 | 只改 `README.md`，保持「架构 → 能力 → 依赖 → 4 步配置 → 验证 → 排错 → 安全」结构 |
| 换机部署 | 建议用户按 README「4 步配置」执行，并用「验证清单」5 项逐条验收 |

### 7.2 必守红线

1. **禁止提交 `.mcp.json`**（含本机绝对路径，已 gitignore）；只维护 `.mcp.json.example`。
2. **禁止提交任何凭据**：`GITHUB_TOKEN` 仅从环境变量读取，不得写入文件、日志、文档或对话。
3. **禁止把 `main.py` 当作入口扩展**；也不要为「好看」把 `server.py` 拆成多文件包——当前体量适合单文件，拆分需用户决策。
4. **不要引入 `shell=True`、隐式编码、硬编码绝对路径**；路径一律运行时解析（`shutil.which`、`$PSScriptRoot`）。
5. **不要擅自跑 `uv sync` 于服务运行期间**：Windows 上 `.venv\Lib` 被占用会报「拒绝访问」，需先停用 MCP 服务。
6. **不要修改技能/子代理文件而不同步 README**，它们是交付物的一部分。

### 7.3 高频坑

| 现象 | 原因与处理 |
| --- | --- |
| `WinError 193` | 命中了无扩展名的 `pi` shim；`resolve_pi()` 必须保持按 `.exe → .cmd → .bat → .ps1` 顺序解析 |
| `ask_pi` 返回乱码 | 子进程编码非 UTF-8；`subprocess.run` 必须显式 `encoding="utf-8"` |
| PowerShell 5.1 报语法错误 | `.ps1` 丢了 UTF-8 BOM；重新以 UTF-8 with BOM 保存 |
| MCP 服务在 Copilot 中不可见 | 工作区根目录不是仓库根、或缺少 `.mcp.json`；确认后 Reload Window |
| `.venv` 删除/同步失败 | MCP 服务占用；关闭 VS Code 或停用 `pi-bridge` 后重试 |
| 长任务超时 | 默认 300 秒；拆分任务，或经用户确认后调整 `server.py` 的 `timeout` |

### 7.4 完成改动前的自检清单

1. `uv run python -m compileall -q server.py` 通过；
2. 若改动涉及启动方式，`uv run --project . python server.py` 能正常阻塞启动、无异常栈；
3. `.mcp.json`、`.venv/`、`__pycache__/` 未进入 `git status`；
4. 文档（`README.md` / 本文件）与代码行为一致；
5. 提交信息符合第 5.3 节模板（含 body 三段式与 footer）。
