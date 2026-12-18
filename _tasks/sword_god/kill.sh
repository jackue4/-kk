#!/bin/bash
# 只停自己启动的（命令行里带 sword_god 的）Godot
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.Name -like 'Godot*' -and \$_.CommandLine -like '*sword_god*' } | ForEach-Object { Write-Output \$_.ProcessId; Stop-Process -Id \$_.ProcessId -Force }"
