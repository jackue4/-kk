# 停掉我自己起的批处理和 puppet_god 测试进程，别人的一概不动
powershell -NoProfile -Command "
Get-CimInstance Win32_Process -Filter \"Name='bash.exe'\" | Where-Object { \$_.CommandLine -match 'puppet_god/_out/batch\d+.sh|puppet_god/perf.sh|puppet_god/run.sh' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force -ErrorAction SilentlyContinue }
Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -match 'puppet_god_test' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force -ErrorAction SilentlyContinue }"
