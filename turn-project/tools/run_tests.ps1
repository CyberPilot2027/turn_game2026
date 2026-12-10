<#
.SYNOPSIS
    一键测试 Rogue Incremental Demo（Godot 4.x + GDScript）。

.DESCRIPTION
    自动寻找 Godot 可执行文件（依次尝试 -GodotExe、$env:GODOT_BIN、
    C:\Program Files\Godot、D:\Godot、%LOCALAPPDATA%\Programs\Godot），
    然后按 -Mode 执行：
      smoke   —— headless 冒烟测试 tests/smoke_test.tscn（默认，退出码 0 即通过）
      pixel   —— headless 像素立绘自检 tests/pixel_art_test.tscn（约 2s，改美术先跑这个）
      pickup  —— headless 限时道具自检 tests/pickup_test.tscn（v7.7，约 2s）
      shock   —— headless 感电传导自检 tests/shock_chain_test.tscn（v7.8，约 2s）
      goods   —— headless 武器专属强化券自检 tests/weapon_goods_test.tscn（v7.9，约 3s）
      crit    —— headless 局外 AD / 武器暴击自检 tests/crit_meta_test.tscn（v7.6，约 3s）
      preview —— 把程序化像素立绘导出成 4× 放大 png 到 build\pixel_art_preview\（挑图/给美术参照）
      knife   —— 白底大图 → 透明 PNG（v6.9 品红魔焰刃预处理），产物直接被 WeaponSprite 接管
      game   —— 直接启动游戏（跳过编辑器）
      editor —— 用编辑器打开本工程（随后可按 F5 手动试玩）
      export —— 导出 Windows 单文件 exe 到 build\

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pixel
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode pickup
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode shock
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode goods
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode crit
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode preview
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode editor
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode smoke -GodotExe 'D:\Godot\Godot.exe'
    powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode knife -SrcImage 'D:\art\weapon_knife_src.png' -Crop '60,20,1150,1200' -MaxSize 512
#>
param(
    [ValidateSet('smoke', 'pixel', 'pickup', 'shock', 'goods', 'crit', 'preview', 'knife', 'game', 'editor', 'export')]
    [string]$Mode = 'smoke',

    # 工程根目录，默认是本脚本上一级
    [string]$ProjectPath = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path,

    # 手动指定 Godot 可执行文件（优先级最高）
    [string]$GodotExe = '',

    # ↓ 以下四个只在 -Mode knife（白底抠图）时用
    # 源图：白底大图，绝对路径最省事
    [string]$SrcImage = '',
    # 产物：默认覆盖 assets\weapons\weapon_knife.png，丢进游戏即生效
    [string]$OutImage = 'res://assets/weapons/weapon_knife.png',
    # 先裁掉画布外的空白/水印：x,y,w,h
    [string]$Crop = '',
    # 长边上限（0 = 不缩放）；512 对 126px 的屏幕上尺寸已经绰绰有余
    [int]$MaxSize = 0,
    # 判定“白”的门槛 0~255；底不纯白就往下调
    [int]$Thresh = 235
)

$ErrorActionPreference = 'Stop'

# Godot 的 stdout 是 UTF-8，Windows PowerShell 默认 GBK 会把中文打成乱码
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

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

function Show-TestLog {
    # 测试脚本会把日志刷到 user://xxx_log.txt；项目名可能变，直接找最新的那份
    param([string]$FileName, [int]$Tail = 25)
    $userDir = Join-Path $env:APPDATA 'Godot\app_userdata'
    if (-not (Test-Path -LiteralPath $userDir)) { return }
    $log = Get-ChildItem -LiteralPath $userDir -Recurse -Filter $FileName -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $log) { return }
    Write-Host "`n===== $($log.FullName)（最后 $Tail 行）=====" -ForegroundColor Cyan
    Get-Content -LiteralPath $log.FullName -Tail $Tail -Encoding UTF8
}

function Show-SmokeLog { Show-TestLog -FileName 'smoke_log.txt' -Tail 25 }
function Show-PixelLog { Show-TestLog -FileName 'pixel_art_test_log.txt' -Tail 45 }
function Show-PickupLog { Show-TestLog -FileName 'pickup_test_log.txt' -Tail 45 }
function Show-ShockLog { Show-TestLog -FileName 'shock_chain_test_log.txt' -Tail 55 }
function Show-GoodsLog { Show-TestLog -FileName 'weapon_goods_test_log.txt' -Tail 70 }
function Show-CritLog { Show-TestLog -FileName 'crit_meta_test_log.txt' -Tail 70 }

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
    'pixel' {
        # 像素立绘自检：2s 内跑完，改完美术/立绘注入链路先跑这个
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/pixel_art_test.tscn
        $code = $LASTEXITCODE
        Show-PixelLog
        if ($code -ne 0) {
            Write-Host "`n像素立绘自检失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n像素立绘自检通过：exit=0" -ForegroundColor Green
    }
    'pickup' {
        # 限时道具自检（v7.7）：视野门控 / 到期 / 刷新 / 商店独立 / 回血 / 武器射程 / 同屏上限
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/pickup_test.tscn
        $code = $LASTEXITCODE
        Show-PickupLog
        if ($code -ne 0) {
            Write-Host "`n限时道具自检失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n限时道具自检通过：exit=0" -ForegroundColor Green
    }
    'shock' {
        # 感电传导自检（v7.8）：概率 / 链几何 / 衰减 / Boss 尾排除 / 定身 / 多目标各自起链
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/shock_chain_test.tscn
        $code = $LASTEXITCODE
        Show-ShockLog
        if ($code -ne 0) {
            Write-Host "`n感电传导自检失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n感电传导自检通过：exit=0" -ForegroundColor Green
    }
    'goods' {
        # 武器专属强化券自检（v7.9）：按武器隔离 / 限购 / 爆裂 / 感电封顶 / 商店保底
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/weapon_goods_test.tscn
        $code = $LASTEXITCODE
        Show-GoodsLog
        if ($code -ne 0) {
            Write-Host "`n武器券自检失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n武器券自检通过：exit=0" -ForegroundColor Green
    }
    'crit' {
        # 局外 AD / 武器暴击自检（v7.6）：软衰减 / 成本 / 三武器倍率 / AOE 不暴击 / HUD
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath res://tests/crit_meta_test.tscn
        $code = $LASTEXITCODE
        Show-CritLog
        if ($code -ne 0) {
            Write-Host "`n暴击 / AD 自检失败：exit=$code" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n暴击 / AD 自检通过：exit=0" -ForegroundColor Green
    }
    'preview' {
        # 把程序化立绘导出成 4× 放大的 png（build/pixel_art_preview），用于挑图/给美术参照
        $exe = Resolve-Godot -PreferConsole
        Write-Host "Godot：$exe`n"
        & $exe --headless --path $ProjectPath --script res://tools/export_pixel_art.gd
        $code = $LASTEXITCODE
        $out = Join-Path $ProjectPath 'build\pixel_art_preview'
        $count = 0
        if (Test-Path -LiteralPath $out) {
            $count = @(Get-ChildItem -LiteralPath $out -Filter '*.png' -File).Count
        }
        Write-Host "`n产物目录：$out（$count 个 png，含 _sheet.png 拼图）"
        if ($code -ne 0 -or $count -eq 0) {
            Write-Host "导出像素立绘失败：exit=$code" -ForegroundColor Red
            exit 1
        }
        Write-Host "导出完成：直接用图片浏览器打开 _sheet.png 看全套立绘" -ForegroundColor Green
    }
    'knife' {
        # 白底大图 → 透明 PNG（v6.9 品红魔焰刃）：抠图 + 去白边 + 裁到内容边界
        if (-not $SrcImage) {
            Write-Host @'
用法：tools\run_tests.ps1 -Mode knife -SrcImage <白底大图> [参数]
  -Crop    x,y,w,h   先裁掉画布外的空白/水印（可选）
  -MaxSize 512       长边上限，0 = 不缩放
  -Thresh  235       “白”的门槛，底不纯白就往下调
  -OutImage          产物路径，默认 res://assets/weapons/weapon_knife.png
'@
            exit 1
        }
        $exe = Resolve-Godot -PreferConsole
        $argList = @('--headless', '--path', $ProjectPath,
            '--script', 'res://tools/white_bg_to_alpha.gd', '--',
            "--in=$SrcImage", "--out=$OutImage", "--thresh=$Thresh")
        if ($Crop) { $argList += "--crop=$Crop" }
        if ($MaxSize -gt 0) { $argList += "--max=$MaxSize" }
        Write-Host "Godot：$exe`n"
        & $exe @argList
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            Write-Host "`n抠图失败：exit=$code（先把 -Thresh 往下调试试）" -ForegroundColor Red
            exit $code
        }
        Write-Host "`n抠图完成：$OutImage" -ForegroundColor Green
        Write-Host '重进游戏即可看到手持刀换图（缺 hilt_uv/tip_uv 时用日志里的“支点参考”填 WeaponSprite.CFG）'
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
