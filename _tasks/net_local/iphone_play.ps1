param([switch]$Stop, [switch]$Status, [switch]$NoImage)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path
$out = Join-Path $root 'artifacts\iphone-lan'
$app = Join-Path $PSScriptRoot 'iphone_lan.cjs'
$file = Join-Path $out 'process.json'
$api = $null
$room = $null
if (Test-Path -LiteralPath $file) {
    $info = Get-Content -Raw -Encoding UTF8 -LiteralPath $file | ConvertFrom-Json
    $api = Get-CimInstance Win32_Process -Filter "ProcessId=$([int]$info.pid)" |
        Where-Object { $_.Name -eq 'node.exe' -and $_.CommandLine.Contains($app) }
    $room = Get-CimInstance Win32_Process -Filter "ProcessId=$([int]$info.room)" |
        Where-Object { $_.Name -eq 'node.exe' -and $_.ParentProcessId -eq $info.pid -and
            $_.CommandLine.Contains((Join-Path $PSScriptRoot 'play_server.mjs')) -and
            $_.CommandLine.EndsWith('--port=39487 --store=iphone-lan') }
}
if ($Stop) {
    if ($api) { Stop-Process -Id $api.ProcessId }
    if ($room) { Stop-Process -Id $room.ProcessId -ErrorAction SilentlyContinue }
    Write-Host 'iPhone 试玩已停止，进度保留。'
    exit 0
}
if ($Status) {
    if ($api -and $room) { Write-Host "正在运行 $($info.pack)" } else { Write-Host '未运行' }
    exit 0
}
if (!$api -and !$room) {
    $addresses = @(Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } |
        Sort-Object { $_.InterfaceDescription -match 'Apple Mobile Device Ethernet' } |
        ForEach-Object { $_.IPv4Address.IPAddress } | Where-Object { $_ -match '^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)' } |
        Select-Object -Unique)
    $ip = $addresses | Select-Object -First 1
    $access = Join-Path $out 'access.json'
    if (Test-Path -LiteralPath $access) {
        $prior = (Get-Content -LiteralPath $access -Raw -Encoding UTF8 | ConvertFrom-Json).host
        if ($prior -in $addresses) { $ip = $prior }
    }
    if (!$ip) { throw '这台电脑还没连上局域网。' }
    if (Get-NetTCPConnection -State Listen -LocalPort 8181,39487 -ErrorAction SilentlyContinue) {
        throw '试玩端口已被占用，未改动其他服务。'
    }
    Write-Host '正在启动 iPhone 试玩，首次加载可能需要一两分钟。'
    & python -X utf8 (Join-Path $PSScriptRoot 'iphone_setup.py') $ip
    if ($LASTEXITCODE -ne 0) { throw '生成测试入口失败。' }
    $p = Start-Process -FilePath (Get-Command node).Source -ArgumentList ('"' + $app + '"') -WindowStyle Hidden -PassThru -WorkingDirectory $root -RedirectStandardOutput "$out\lan.log" -RedirectStandardError "$out\lan.err"
    $expected = $p.Id
} elseif ($api -and $room) {
    $expected = $api.ProcessId
} else {
    throw '试玩进程不完整，请先运行停止脚本，再重新启动。'
}
for ($i=0; $i -lt 100; $i++) {
    if (!(Get-Process -Id $expected -ErrorAction SilentlyContinue)) { break }
    if (Get-NetTCPConnection -LocalPort 8181 -State Listen -OwningProcess $expected -ErrorAction SilentlyContinue) {
        Write-Host '已就绪。iPhone 用相机扫码，在 Safari 打开后点分享，添加到主屏幕。'
        if (!$NoImage) { Invoke-Item -LiteralPath (Join-Path $out 'iPhone.png') }
        exit 0
    }
    Start-Sleep -Seconds 2
}
throw "未能启动，请查看 $out\lan.err 和 room.log。"
