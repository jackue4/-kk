# 只认全程没有别的 Godot 抢机器的那一轮：perf.sh <日志名> "<引擎参数>" <游戏参数...>    要先 lock.sh take
n=$1; e=$2; shift 2
cnt() { powershell -NoProfile -Command "@(Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -notmatch 'puppet_god_test' }).Count" | tr -d '\r'; }
f=/h/游戏资源/xiuxian-RPG/游戏源码/_tasks/puppet_god/_out/oth_$n.txt
for k in 1 2; do
	for i in $(seq 1 60); do [ "$(cnt)" = 0 ] && break; sleep 8; done
	: > $f
	( while [ -f $f ]; do c=$(cnt); [ "$c" != 0 ] && echo "$(date +%T) $c" >> $f; sleep 6; done ) & w=$!
	TAIL=400 bash /h/游戏资源/xiuxian-RPG/游戏源码/_tasks/puppet_god/run.sh $n 1280x720 "--disable-vsync $e" --pgt=perf "$@" > /dev/null
	s=$(wc -l < $f); echo "第 $k 轮 $n：别的 Godot 在场采样 $s 次 $(head -1 $f | cut -c1-8) ~ $(tail -1 $f | cut -c1-8)"; cp $f ${f}.keep; rm -f $f; wait $w
	grep -h "帧时\|渲染 CPU\|预热" /h/游戏资源/xiuxian-RPG/游戏源码/_shots/pg_${n}_out.txt
	echo "慢帧 $(grep -c 慢帧 /h/游戏资源/xiuxian-RPG/游戏源码/_shots/pg_${n}_out.txt)"; grep -h 慢帧 /h/游戏资源/xiuxian-RPG/游戏源码/_shots/pg_${n}_out.txt | awk '{print $NF}' | sort | uniq -c
	[ "$s" = 0 ] && break
done
