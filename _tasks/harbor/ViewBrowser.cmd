@echo off
setlocal
pushd "%~dp0"
python -B -X utf8 view_site.py
if errorlevel 1 pause
popd
endlocal
