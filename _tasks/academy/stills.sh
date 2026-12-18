#!/bin/bash
cd "H:/游戏资源/xiuxian-RPG/游戏源码" || exit 1
R="timeout 240 python -I _tasks/trailer/run_hidden.py . _shots/acs2 --resolution 900x900"
$R -s res://_tasks/academy/stills.gd -- --ac-still=sfgate --v=60,120,-250,-130,100,-430,65 --v=-40,150,-180,-170,90,-800,60 --v=130,40,-560,-120,120,-430,70
grep "still" _shots/acs2_out.txt
$R -s res://_tasks/academy/stills.gd -- --ac-still=brawl
grep "still" _shots/acs2_out.txt
$R -s res://_tasks/academy/stills.gd -- --ac-still=test
grep "still" _shots/acs2_out.txt
$R res://scripts/tokyo_tower/tokyo_tower_test.tscn -- --tt-shot --tag=acs
grep "tt-shot" _shots/acs2_out.txt | head -3
$R res://scripts/nyc/nyc_test.tscn -- --ny-shot --tag=acs
grep "ny-shot" _shots/acs2_out.txt | head -3
