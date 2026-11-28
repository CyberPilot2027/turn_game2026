<#
.SYNOPSIS
    一键测试 Rogue Incremental Demo（Godot 4.x + GDScript）。

.DESCRIPTION
    自动寻找 Godot 可执行文件（依次尝试 -GodotExe、$env:GODOT_BIN、
    C:\Program Files\Godot、D:\Godot、%LOCALAPPDATA%\Programs\Godot），
    然后按 -Mode 执行：
      smoke  —— headless 冒烟测试 tests/smoke_test.tscn（默认，退出码 0 即通过）
      game   —— 直接启动游戏（跳过编辑器）
      editor —— 用编辑器打开本工程（随后可按 F5 手动试玩）
      export —— 导出 Windows 单文件 exe 到 build\

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode editor
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode smoke -GodotExe 'D:\Godot\Godot.exe'
#>
param(
    [ValidateSet('smoke', 'game', 'editor', 'export')]
    [string]$Mode = 'smoke',

    # 工程根目录，默认是本脚本上一级
    [string]$ProjectPath = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,

    # 手动指定 Godot 可执行文件（优先级最高）
    [string]$GodotExe = ''
)

$ErrorActionPreference = 'Stop'

function Resolve-Godot {
    param([switch]$PreferConsole)

    if ($GodotExe) {
        if (-not (Test-Path -LiteralPath $GodotExe)) { throw "指定的 Godot 不存在：$GodotExe" }
        return $GodotExe
    }

    $candidates = @()
    if ($env:GODOT_BIN) { $candidates += $env:GODOT_BIN }
    $roots = @(
        'C:\Program Files\Godot',
        'D:\Godot',
        (Join-Path $env:LOCALAPPDATA 'Programs\Godot')
    )
    foreach ($root in $roots) {
        if (Test-Path -LiteralPath $root) {
            $candidates += (Get-ChildItem -LiteralPath $root -Filter 'Godot*.exe' -File -ErrorAction SilentlyContinue).FullName
        }
    }
    $candidates = $candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    if (-not $candidates) {
        throw ' 没找到 Godot 可执行文件：请用 -GodotExe 指定，或设置环境变量 GODOT_BIN'
    }

    if ($PreferConsole) {
        $hit = $candidates | Where-Object { $_ -match 'console\.exe$' } | Select-Object -First 1
        if ($hit) { return $hit }
    } else {
        $hit = $candidates | Where-Object { $_ -notmatch 'console\.exe$' } | Select-Object -First 1
        if ($hit) { return $hit }
    }
    return $candidates[0]
}

function Show-SmokeLog {
    # smoke_test.gd 会把日志刷到 user://smoke_log.txt；项目名可能变，直接找最新的那份
    $userDir = Join-Path $env:APPDATA 'Godot\app_userdata'
    if (-not (Test-Path -LiteralPath $userDir)) { return }
    $log = Get-ChildItem -LiteralPath $userDir -Recurse -Filter 'smoke_log.txt' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $log) { return }
    Write-Host "`n===== $($log.FullName)（最后 25 行）=====" -ForegroundColor Cyan
    Get-Content -LiteralPath $log.FullName -Tail 25 -Encoding UTF8
}

if (-not (Test-Path -LiteralPath (Join-Path $ProjectPath 'project.godot'))) {
    throw "这个目录不是 Godot 工程（缺 project.godot）：$ProjectPath"
}

Write-Host "工程：$ProjectPath"

switch ($Mode) {
    'smoke' {
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/smoke_test.tscn
        $code = $LASTEXITCODE
        Show-SmokeLog
        if ($code -ne 0) {
            Write-Host "`n冒烟测试失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n冒烟测试通过：exit=0" -ForegroundColor Green
    }
    'game' {
        $exe = Resolve-Godot
        Write-Host "Godot：$exe`n"
        & $exe --path $ProjectPath
    }
    'editor' {
        $exe = Resolve-Godot
        Write-Host "Godot：$exe`n（打开后按 F5 运行；F6 只运行当前场景）`n"
        & $exe -e --path $ProjectPath
    }
    'export' {
        $exe = Resolve-Godot -PreferConsole
        $out = Join-Path $ProjectPath 'build\RogueIncrementalDemo.exe'
        Write-Host "Godot：$exe`n导出到：$out`n"
        & $exe --headless --path $ProjectPath --export-release 'Windows Desktop' $out
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            Write-Host "导出失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "导出完成：$out" -ForegroundColor Green
    }
}
