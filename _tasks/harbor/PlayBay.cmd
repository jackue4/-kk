@echo off
setlocal
pushd "%~dp0..\.."
set "game=D:\ugc-ai\tools\godot\Godot_v4.7.2-stable_win64.exe"
if not exist "%game%" set "game=godot.exe"
set "hour=13.55"
set "stop=1"
set "lite="
set "input="
:options
if "%~1"=="" goto play
if /i "%~1"=="night" set "hour=21.55"
if /i "%~1"=="sunset" set "hour=17.60"
if /i "%~1"=="blue" set "hour=18.93"
if /i "%~1"=="rain" set "hour=22.63"
if /i "%~1"=="dawn" set "hour=7.60"
if /i "%~1"=="gl" set "lite=--rendering-method gl_compatibility"
if /i "%~1"=="gl" set "input=--touch"
for /l %%i in (1,1,53) do if "%~1"=="%%i" set "stop=%%i"
for /l %%i in (1,1,9) do if "%~1"=="0%%i" set "stop=%%i"
if /i "%~1"=="cars" set "stop=30"
if /i "%~1"=="train" set "stop=31"
if /i "%~1"=="court" set "stop=33"
if /i "%~1"=="cross" set "stop=16"
if /i "%~1"=="dog" set "stop=35"
if /i "%~1"=="park" set "stop=36"
if /i "%~1"=="ball" set "stop=37"
if /i "%~1"=="kite" set "stop=38"
if /i "%~1"=="track" set "stop=39"
if /i "%~1"=="clock" set "stop=4"
if /i "%~1"=="orange" set "stop=6"
if /i "%~1"=="yacht" set "stop=7"
if /i "%~1"=="hamacho" set "stop=40"
if /i "%~1"=="beach" set "stop=44"
if /i "%~1"=="torii" set "stop=45"
if /i "%~1"=="shrine" set "stop=48"
if /i "%~1"=="beacon" set "stop=49"
if /i "%~1"=="ruri" set "stop=51"
if /i "%~1"=="iris" set "stop=52"
if /i "%~1"=="meadow" set "stop=53"
shift
goto options
:play
if not exist "_shots" mkdir "_shots"
start "Shibuya Bay" "%game%" --path . %lite% --resolution 1440x810 --log-file _shots/harumi_walk.log res://_tasks/harbor/play.tscn -- --city-look --city-no-raid --city-rain=off --city-hour=%hour% --bay-stop=%stop% %input%
popd
endlocal
