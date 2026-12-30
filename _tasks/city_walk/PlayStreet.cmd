@echo off
setlocal
pushd "%~dp0..\.."
set "game=D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%game%" set "game=godot.exe"
set "hour=12.70"
if /i "%~1"=="night" set "hour=21.50"
if not exist "_shots" mkdir "_shots"
start "Shibuya" "%game%" --path . --resolution 1360x765 --log-file _shots/walk_live.log res://_tasks/city_walk/walk.tscn -- --city-look --city-no-raid --city-rain=off --city-hour=%hour% --walk-play --eye=gate,96.2,-4.8,-0.012,0.063,%hour%
popd
endlocal
