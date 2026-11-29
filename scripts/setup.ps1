<#
.SYNOPSIS
    Pi Bridge MCP 项目级环境一键配置脚本。

.DESCRIPTION
    依据仓库根目录的 .mcp.json.example 生成本机专用的 .mcp.json（写入绝对路径），
    并自检 git / uv / Python / Node / pi 是否就绪。

.PARAMETER SkipSync
    跳过 uv sync（仅生成配置与自检）。

.PARAMETER CheckOnly
    只做环境自检，不写入任何文件。

.EXAMPLE
    pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\setup.ps1 -CheckOnly
#>
[CmdletBinding()]
param(
    [switch]$SkipSync,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'

# Windows PowerShell 5.1 默认控制台代码页非 UTF-8，中文提示会乱码
if ($PSVersionTable.PSVersion.Major -lt 6) {
    try {
        [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
        $OutputEncoding = [System.Text.Encoding]::UTF8
    }
    catch {
        # 重定向到文件等场景下设置控制台编码可能失败，忽略即可
    }
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$templatePath = Join-Path $repoRoot '.mcp.json.example'
$targetPath = Join-Path $repoRoot '.mcp.json'
$serverPath = Join-Path $repoRoot 'server.py'

$script:failures = 0

function Write-Check {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][bool]$Ok,
        [string]$Detail = '',
        [string]$Hint = ''
    )

    if ($Ok) {
        Write-Host ("  [OK]   {0}{1}" -f $Name, $(if ($Detail) { " - $Detail" } else { '' })) -ForegroundColor Green
        return
    }

    $script:failures++
    Write-Host ("  [FAIL] {0}{1}" -f $Name, $(if ($Detail) { " - $Detail" } else { '' })) -ForegroundColor Red
    if ($Hint) {
        Write-Host ("         -> {0}" -f $Hint) -ForegroundColor Yellow
    }
}

function Get-CommandVersion {
    param(
        [Parameter(Mandatory)][string]$Command,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    try {
        $output = & $Command @Arguments 2>&1 | Out-String
        return $output.Trim().Split("`n")[0].Trim()
    }
    catch {
        return $null
    }
}

Write-Host ''
Write-Host 'Pi Bridge MCP 环境自检' -ForegroundColor Cyan
Write-Host ("仓库根目录: {0}" -f $repoRoot)
Write-Host ''

# --- Git ---
$gitVersion = Get-CommandVersion -Command 'git' -Arguments @('--version')
Write-Check -Name 'git' -Ok ([bool]$gitVersion) -Detail $gitVersion `
    -Hint '安装 Git: https://git-scm.com/downloads'

# --- uv ---
$uvVersion = Get-CommandVersion -Command 'uv' -Arguments @('--version')
Write-Check -Name 'uv' -Ok ([bool]$uvVersion) -Detail $uvVersion `
    -Hint '安装 uv: https://docs.astral.sh/uv/getting-started/installation/'

# --- Python (需存在 3.12+ 解释器，缺失时可用 uv 自动安装) ---
if ($uvVersion) {
    $pythonPath = (& uv python find "3.12" 2>&1 | Out-String).Trim()
    $pythonOk = ($LASTEXITCODE -eq 0) -and (Test-Path $pythonPath)
    Write-Check -Name 'Python >= 3.12' -Ok $pythonOk -Detail $pythonPath `
        -Hint '执行: uv python install 3.12'
}

# --- Node.js ---
$nodeVersion = Get-CommandVersion -Command 'node' -Arguments @('--version')
$nodeOk = $false
if ($nodeVersion -match '^v(\d+)\.(\d+)\.(\d+)') {
    $major = [int]$Matches[1]
    $minor = [int]$Matches[2]
    $nodeOk = ($major -gt 22) -or ($major -eq 22 -and $minor -ge 19)
}
Write-Check -Name 'Node.js >= 22.19' -Ok $nodeOk -Detail $nodeVersion `
    -Hint '安装 Node.js 22 LTS 或更高版本: https://nodejs.org/'

# --- pi CLI ---
$piPath = (Get-Command 'pi' -ErrorAction SilentlyContinue).Source
$piVersion = if ($piPath) { Get-CommandVersion -Command 'pi' -Arguments @('--version') } else { $null }
Write-Check -Name 'pi CLI (Pi Agent)' -Ok ([bool]$piPath) -Detail $(if ($piPath) { "$piPath $piVersion" } else { '' }) `
    -Hint '安装: npm install -g @earendil-works/pi-coding-agent'

Write-Host ''

if ($CheckOnly) {
    if ($script:failures -gt 0) {
        Write-Host ("自检未通过：{0} 项缺失。请按提示安装后重试。" -f $script:failures) -ForegroundColor Red
        exit 1
    }
    Write-Host '自检全部通过。' -ForegroundColor Green
    exit 0
}

# --- 生成 .mcp.json ---
if (-not (Test-Path $templatePath)) {
    Write-Host ("未找到模板文件: {0}" -f $templatePath) -ForegroundColor Red
    exit 1
}

$content = Get-Content -Raw -Path $templatePath
# JSON 字符串中反斜杠必须转义，否则 Windows 路径会破坏 JSON 语法
$repoRootJson = $repoRoot.Replace('\', '\\')
$serverPathJson = $serverPath.Replace('\', '\\')
$content = $content.Replace('__REPO_ROOT__', $repoRootJson).Replace('__SERVER_PY__', $serverPathJson)

if (Test-Path $targetPath) {
    $existing = Get-Content -Raw -Path $targetPath
    if ($existing -ne $content) {
        Write-Host '已存在不同的 .mcp.json，备份为 .mcp.json.bak' -ForegroundColor Yellow
        Copy-Item -Path $targetPath -Destination "$targetPath.bak" -Force
    }
}

# 用 .NET 写入无 BOM 的 UTF-8，避免 Windows PowerShell 5.1 输出的 BOM 破坏 JSON
[System.IO.File]::WriteAllText($targetPath, $content, [System.Text.UTF8Encoding]::new($false))

Write-Host ("已生成: {0}" -f $targetPath) -ForegroundColor Green
Write-Host ("  repoRoot : {0}" -f $repoRoot)
Write-Host ("  server.py: {0}" -f $serverPath)

# --- 同步依赖 ---
if (-not $SkipSync) {
    if (-not $uvVersion) {
        Write-Host 'uv 不可用，跳过 uv sync。' -ForegroundColor Red
        exit 1
    }

    Write-Host ''
    Write-Host '执行 uv sync ...' -ForegroundColor Cyan
    & uv sync --project $repoRoot
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'uv sync 失败。若提示 .venv 被占用，请先关闭正在使用该环境的 MCP 服务后重试。' -ForegroundColor Red
        exit 1
    }
}

Write-Host ''
if ($script:failures -gt 0) {
    Write-Host ("配置已生成，但仍有 {0} 项环境缺失，请按上方提示补齐。" -f $script:failures) -ForegroundColor Yellow
    exit 1
}

Write-Host '配置完成。下一步：在 VS Code 中重新加载窗口，并确认 pi-bridge MCP 服务已启动。' -ForegroundColor Green
exit 0
