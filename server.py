import subprocess
import shutil
import sys

from mcp.server import MCPServer

mcp = MCPServer("pi-bridge", version="1.0.0")


def resolve_pi() -> str | None:
    """解析 `pi` 命令的绝对路径。

    Windows 上 npm 会同时安装 `pi`（Unix shim，无扩展名）与 `pi.cmd` / `pi.ps1`。
    其中无扩展名的 `pi` 无法被 CreateProcess 执行（会抛 WinError 193），
    因此必须按 PATHEXT 顺序优先选择可执行扩展名。
    """
    if sys.platform != "win32":
        return shutil.which("pi")

    for ext in (".exe", ".cmd", ".bat"):
        found = shutil.which(f"pi{ext}")
        if found:
            return found

    # 兜底：若 PATH 中只有 PowerShell 脚本，交给 pwsh 执行
    ps1 = shutil.which("pi.ps1")
    if ps1:
        return ps1
    return shutil.which("pi")


@mcp.tool()
def ask_pi(prompt: str) -> str:
    """将一段任务或问题委派给 Pi Agent 执行，返回 Pi 的最终输出。
    适用于代码生成、审查、重构等需要 Pi 专长的场景。

    Args:
        prompt: 要交给 Pi Agent 执行的完整提示词。
    """
    pi_path = resolve_pi()

    if pi_path is None:
        return "错误：找不到 `pi` 命令。请确认 Pi 已安装并在系统的环境变量 PATH 中。"

    command = [pi_path, "-p", prompt]
    if pi_path.lower().endswith(".ps1"):
        command = ["pwsh", "-NoProfile", "-File", pi_path, "-p", prompt]

    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=300,  # 根据 Pi 任务的典型耗时调整
        )
    except subprocess.TimeoutExpired:
        return "错误：Pi 执行超时（300 秒）。"
    except Exception as e:
        return f"错误：执行 Pi 时发生未知异常：{str(e)}"

    if result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip()
        return f"Pi 执行失败（退出码 {result.returncode}）：{detail}"

    return result.stdout.strip()


if __name__ == "__main__":
    mcp.run()