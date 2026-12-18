cd /h/游戏资源/xiuxian-RPG/游戏源码
for f in scripts/puppet_god/*.gd _tasks/puppet_god/pg_selftest.gd; do /d/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . --check-only -s res://$f 2>&1 | grep -i "error" -A1 | head -8; done; echo checked
