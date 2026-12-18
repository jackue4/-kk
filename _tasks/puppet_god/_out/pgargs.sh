# 试玩参数各开 45 秒看有没有报错（不带窗口，不占显卡）
cd /h/游戏资源/xiuxian-RPG/游戏源码
for a in full p2 p3 move:slam move:clap ult pull finale; do
	timeout 75 D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . res://scripts/puppet_god/puppet_god_test.tscn -- --pg=$a --max-lv > _tasks/puppet_god/_out/arg_clean.txt 2>&1
	echo "== $a  报错 $(grep -a -c 'SCRIPT ERROR\|Lambda capture\|Parse Error' _tasks/puppet_god/_out/arg_clean.txt)  $(grep -a '\[boss\]' _tasks/puppet_god/_out/arg_clean.txt | tr '\n' '|' | cut -c1-160)"
done
