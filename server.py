import subprocess
import shutil

from mcp.server import MCPServer

mcp = MCPServer("pi-bridge", version="1.0.0")


@mcp.tool()
def ask_pi(prompt: str) -> str:
    """将一段任务或问题委派给 Pi Agent 执行，返回 Pi 的最终输出。
    适用于代码生成、审查、重构等需要 Pi 专长的场景。

    Args:
        prompt: 要交给 Pi Agent 执行的完整提示词。
    """
    # 1. 动态解析出 pi 的完整绝对路径
    # 这一步帮你自动处理了 Windows 的 .cmd，以及 Mac/Linux 的环境变量
    pi_path = shutil.which("pi")
    
    # 2. 防御性编程：如果 PATH 里真的没有，给出明确报错
    if pi_path is None:
        return "错误：找不到 `pi` 命令。请确认 Pi 已安装并在系统的环境变量 PATH 中。"

    try:
        # 3. 传入解析后的绝对路径
        result = subprocess.run(
            [pi_path, "-p", prompt],
            capture_output=True,
            text=True,
            timeout=300,  # 根据 Pi 任务的典型耗时调整
        )
    except subprocess.TimeoutExpired:
        return "错误：Pi 执行超时（300 秒）。"
    except Exception as e:
        return f"错误：执行 Pi 时发生未知异常：{str(e)}"

    if result.returncode != 0:
        return f"Pi 执行失败（退出码 {result.returncode}）：{result.stderr.strip()}"

    return result.stdout.strip()


if __name__ == "__main__":
    mcp.run()