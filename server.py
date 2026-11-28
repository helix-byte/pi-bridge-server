import subprocess
from mcp.server import MCPServer

mcp = MCPServer("pi-bridge", version="1.0.0")


@mcp.tool()
def ask_pi(prompt: str) -> str:
    """将一段任务或问题委派给 Pi Agent 执行，返回 Pi 的最终输出。
    适用于代码生成、审查、重构等需要 Pi 专长的场景。

    Args:
        prompt: 要交给 Pi Agent 执行的完整提示词。
    """
    try:
        result = subprocess.run(
            ["pi", "-p", prompt],
            capture_output=True,
            text=True,
            timeout=300,  # 根据 Pi 任务的典型耗时调整
        )
    except FileNotFoundError:
        return "错误：找不到 `pi` 命令。请确认 Pi 已安装并在 PATH 中。"
    except subprocess.TimeoutExpired:
        return "错误：Pi 执行超时（300 秒）。"

    if result.returncode != 0:
        return f"Pi 执行失败（退出码 {result.returncode}）：{result.stderr.strip()}"

    return result.stdout.strip()


if __name__ == "__main__":
    mcp.run()