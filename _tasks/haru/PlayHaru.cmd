@echo off
setlocal
pushd "%~dp0..\.."
set "game=D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%game%" set "game=godot.exe"
if not exist "_shots" mkdir "_shots"
start "Haru" "%game%" --path . --resolution 1360x764 --log-file _shots/haru_live.log res://_tasks/haru/route.tscn -- --city-look --city-no-raid --city-rain=off --city-hour=13.15 --haru-live
popd
endlocal
