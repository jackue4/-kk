# 别的带窗口 Godot（抢显卡的）有几个：others.sh        等到没有为止：others.sh wait [次数，每次 10 秒]
n() { powershell -NoProfile -Command "@(Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -notmatch 'headless|puppet_god' }).Count" | tr -d '\r'; }
if [ "$1" = wait ]; then
	for i in $(seq 1 ${2:-60}); do [ "$(n)" = 0 ] && break; sleep 10; done
fi
echo "others=$(n)"
