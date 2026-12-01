{
 "summary": "## 上古传承复查（fix 轮之后）\n\n结论：fix 轮各项都生效，没发现回退，两个档位都跑通了；整体已经比较像样。剩下 1 个较重问题（天灵加持说不清楚）和 10 个小问题，基本是体验和精致度上的。\n\n我没改任何游戏文件，只加了一个跑测试的脚本 `_tasks/inherit/review3_run.sh`。系统不让我写 `report_recheck.md`，所以完整报告就是这里的内容。\n\n### 跑了什么\n- **导入和脚本载入检查**（check_load）：bad=0。\n- **数据模拟 sim.gd**：147 项全过，bad=0。\n- **果实走查（桌面档）**：fruit / fe / fz / fq / fr / fawk / fae / faz / faq / far / fend / flock / faw2 / faw0 / fdmg 全过。\n- **大世界里的走查 fraid**（要加 `--tsb-level=mulan`）：撤离一局、身死一局都过。熟练经验 +380，Lv1 升到 Lv3；身死时材料留一半，古魂向上取整。\n- **果实锁（手机档）**：flock 在兼容渲染器 + 触屏下过，锁住的键显示 Lv3 / Lv6 / Lv10。\n- **传承界面 24 个测试场景，各跑了两档**：\n  - 桌面 1600×900：24 个全过，脚本报错 0 个。\n  - 手机 / 网页档（兼容渲染器 + 触屏 + 随包字体，1600×720，也就是 20:9 的 2000×900 画面）：24 个全过，脚本报错 0 个。\n- **跳过动画**：单抽或十连连点两下、或者按 Esc，1.1–1.4 秒就到结果，而且不会关掉页面。\n\n### fix 轮逐条核对\n- 解锁等级 1 / 3 / 6 / 10 生效。\n- 神阶碎片合成降到 100。\n- 抽到神阶时约 51% 是装配中的化龙，概率公示里也写了。\n- 古魂用不上会退回；身死时古魂向上取整。\n- 红点只在「看过启灵页以后又攒了材料」时亮。\n- 技能键字三处统一。\n- 联机状态位改成发「下标 + 1」，faw0 / faw2 远端都解码正确。\n- 十连拔下来是靛蓝卡背，卷轴缩成底下一条。\n- 只有最好的那张闪全屏。\n- 未开放的结果盖「未启」。\n- 炼化揭晓放到画面正中，点一下再收。\n- 手机上能点的地方都加高到 88。\n\n### 确实好的地方\n- 卡面着色器五个品阶一眼能分开。\n- 单抽节奏到位：蓄力、卷轴、擦边、憋一下、翻牌。\n- 十连拔卡和高阶单独挑出来憋的那一下效果好。\n- 合成 / 融合的动画完整。\n- 局内结算那一行写清了熟练加多少、升到几级、解锁了哪招。\n\n另外，`_tasks/inherit/` 下没有任何 `report_*.md`，包括 DESIGN 第十一节引用的 `report_fix.md`。我是直接看代码和截图做的复查。",
 "findings": [
  {
   "area": "scripts/inherit/page_draw.gd — _update() line 446 (_boost_lab) / _make_card / _tag_small / _show_result; InheritStore.draw",
   "severity": "major",
   "problem": "天灵加持（古魂）的提示容易误会，抽到的结果里也看不出哪几抽被加持了。按钮下写的是「天灵加持 ×N · 不出凡阶」，但 InheritStore.draw 只把古魂给前 N 个非保底的抽。每张卡的结果里其实有 boosted 字段，界面却从来没用它。所以十连照样会出凡阶卡，玩家会觉得最稀有的古魂（约 2.3 个 / 小时）白花了。新档第一次十连（见面礼带 1 个古魂）一开局就会遇到这个情况。",
   "evidence": "draw10_r3 / draw10_r3m 两档：一键放入了 3 个古魂，按钮下写「天灵加持 ×3 · 不出凡阶」，结果却有 3 张凡阶（踏云步、天罗银丝 ×2），也就是第 4、6、9 张，前 3 张是被加持的。在 page_draw.gd 和 reveal_fx.gd 里搜 boosted，只有注释，没有代码用到 r[\"boosted\"]。概率公示里倒是写对了（「古魂加持：这一抽不出凡阶」）。",
   "fix": "按钮下的字改成「其中 N 抽不出凡阶」（或「N 抽天灵加持」）。r[\"boosted\"] 为真的卡要打个标：卷轴上那格、拔出来的卡背、翻开后的卡角，都加一个小紫火或「加持」角标。十连结果右边的小结里再加一行「加持 ×N」。"
  },
  {
   "area": "scripts/inherit/draw_reel.gd + shaders/inherit_reel.gd（单抽 / 十连的卷轴）",
   "severity": "minor",
   "problem": "卷轴上只有按品阶染色的卡背，看不出是哪一枚传承。CS:GO 开箱最刺激的「差一点」，是看清某件宝贝擦过中线；现在玩家只看到「一张金色的」擦过去。单抽最长的 4 秒正是这段，离用户要的「看的很爽，刺激」还差一截。",
   "evidence": "draw1_r3 第 37–64 帧、draw1t0_r3 第 41–65 帧：金色卡背在中线旁边慢慢挪，但上面只有八卦卡背纹样，没有灵丹的图或剪影。",
   "fix": "天阶 / 神阶的格子（至少中线附近的几格）在卡背上印灵丹剪影或缩小的图标，可以用一张 48 格的图集按下标采样。快速滚动时继续保持模糊。陪跑的神阶格子可以偶尔印上化龙，制造「差一点就是它」的感觉。"
  },
  {
   "area": "scripts/inherit/page_draw.gd — _tag_small（十连结果）/ _show_result",
   "severity": "minor",
   "problem": "十连结果里印章太多。48 枚里有 47 枚还没开放，一次十连通常有 9 张卡各盖一枚灰色的「未启」，满屏约 20 枚印章。最好的那张不再显眼，每次十连都像在提醒玩家「这些都没用」。",
   "evidence": "draw10_r3_161.jpg / draw10_r3m_131.jpg：10 张卡里 9 张在「新得 / 觉醒」旁边又并排盖了一枚灰色「未启」。",
   "fix": "「未启」改成卡角一把淡淡的小锁（卡的着色器或角标），不再单独盖一枚印章；或者只在右边小结里写一行「未启 ×9（技能参悟中）」。印章只留给 新得 / 觉醒 / 余份 这三种结果。"
  },
  {
   "area": "scripts/inherit/page_draw.gd — _show_result（单抽）和 _tag_small（十连）",
   "severity": "minor",
   "problem": "抽到重复的只显示「觉醒 n/4」，没说觉醒的是哪一招。化龙是现在唯一能用的传承，觉醒一招是最主要的成长时刻。养成页的碎片合成会提示「觉醒 3/4 龙卷」，抽卡结果反而没有。",
   "evidence": "draw1_r3_130.jpg：化龙那张只有「觉醒 3/4」和「保底」两枚印章，觉醒珠多亮了一颗，但没写出新招「龙卷」（神龙摆尾 → 龙卷）。grow_r3_2.jpg 的提示条里写了「觉醒 3/4 龙卷」。",
   "fix": "传承能用、结果是觉醒时，在大名字下面加一行「觉醒 · 神龙摆尾 → 龙卷」，招名用 Defs.skill_row(id, aw-1).awake_name，可以配一个金色小火花。十连则在点那张卡时弹出的提示里带上招名。"
  },
  {
   "area": "scripts/inherit/page_forge.gd — _draw_chip",
   "severity": "minor",
   "problem": "炼化页左边的品阶片在 融合 / 分解 模式下，数字换成了余份数，图标却还是那颗碎片晶体（shard_%d.png）。玩家会把余份数当成碎片数，和顶栏的碎片数对不上。",
   "evidence": "decomp_r3_29.jpg：品阶片上是碎片图标加「凡 2」，顶栏的凡阶碎片却是 31。代码里是 `var n := Store.shards(t) if _mode == \"synth\" else Store.spare_count(t)`，图标总画 `shard_%d.png`。",
   "fix": "融合 / 分解模式下换成卡片图标（或在数字前加「余」字 / 加「余份」角标）；或者整列加个小标题，写明「余份」还是「碎片」。"
  },
  {
   "area": "scripts/inherit/page_grow.gd — layout()（约 199–211 行）以及未开放 / 未拥有时右栏的内容",
   "severity": "minor",
   "problem": "养成页右边一列三块宽度不一样：技能路线框是 min(w,560)+20，伤害条是 w，合成按钮是 min(w,520)，桌面和手机上三块的右边缘都参差不齐。未开放的传承，Lv3 / Lv6 / Lv10 三行是空的，只有等级数字。没拥有的传承也显示「伤害 +0% / 斗法 +0%」和空的熟练环，看起来像没做完。",
   "evidence": "grow_r3m_1.jpg：三块的右边缘分别在约 1415 / 1578 / 1375。grow_r3_4.jpg（朱面降魔）：Lv3 / Lv6 / Lv10 三行没有内容，下面是「伤害 +0%」。",
   "fix": "三块统一用一个宽度，比如 rw = min(w, 560)。未开放的那几行写「？？？」或「待参悟」并画一把锁。没拥有时把伤害条换成一行怎么得到（「启灵或碎片合成可得」），或者直接隐藏伤害条。"
  },
  {
   "area": "scripts/inherit/inherit_ui.gd — toast()（位置 y = BAR_H + 8、水平居中）与 page_grow 的标题",
   "severity": "minor",
   "problem": "两行的提示条（比如「传承碎片·天阶不足（9/80）＋ 哪里掉」）宽约 720，摆在画面正上方，正好压住养成页右栏的传承名字。提示条显示的那两秒，玩家看不到自己点的是哪一枚。",
   "evidence": "grow_r3_4.jpg：提示条横在 440–1160 像素，「朱面降魔」这个名字只剩一点影子，旁边只看得见「天阶」那枚章。",
   "fix": "提示条往下挪到内容区中间偏下、按钮上方；或者让页面给壳一个「别挡的区域」，提示条避开它；或者把警告收成一行，「哪里掉」放到第二条提示里。"
  },
  {
   "area": "scripts/inherit/page_codex.gd — _btn_grow（UI.btn(\"养成\", 170, bh, \"gold\", 30)）在没拥有的传承上显示「合成 有/要」",
   "severity": "minor",
   "problem": "网页 / 手机用随包的毛笔字体，「合成 160/100」比 170 宽的按钮还宽。按钮被撑大，字左右完全贴边，和旁边的「去启灵」几乎挤在一起。",
   "evidence": "codex_r3m_12.jpg（兼容渲染器 + 随包字体）：金色按钮的边框贴着「合」和最后一个「0」，和「去启灵」之间只有约 3 像素空隙。桌面档 codex_r3_12 用系统字体，显示正常。",
   "fix": "写「合成 有/要」时把字号降到 26 左右，或者给这个按钮的 StyleBox 加左右内边距；也可以分两行写：上面「合成」，下面小字「160/100」。"
  },
  {
   "area": "assets/inherit/icons/*.png（来源 修仙秘技图标/Q弹灵丹立体版，192²）",
   "severity": "minor",
   "problem": "卡面上的主图是 192×192 的原图放大约 1.5–2 倍后画在大卡上（图鉴正中、单抽结果、养成环、炼化揭晓），1080p 上偏软；高分辨率手机（画布 ×1.2）放大接近 2.3 倍，正是最该显得精致的地方。来源目录里没有更高分辨率的图。",
   "evidence": "map_assets.md 第 1 节：48 张都是 192×192，没有更高分辨率的原图。导入设置是 compress/mode=0 并开了 mipmaps。draw1_r3_130.jpg、grow_r3_13.jpg 上的大卡图标都能看出被放大。",
   "fix": "至少把 4 枚神阶和 8 枚天阶用 image-gen（edit_image 或 nanobanana 放大，保持 Q 弹画风）做到 512²，存到 assets/inherit/icons_hd/，Defs.tex() 优先读高清版；小格子和列表里继续用 192 的。"
  },
  {
   "area": "assets/inherit/mat_guhun.png、mat_lingjing.png、mat_shougu.png、assets/inherit/shard.png",
   "severity": "minor",
   "problem": "这四个文件和 assets/inherit/mats/ 下的图一模一样（字节数相同），没有任何地方引用，但导出设置是 all_resources，会白白打进网页包。",
   "evidence": "在 scripts / shaders / scenes 里搜这几个路径都搜不到。Defs.MAT_ICON 和 SHARD_ICON 指向的是 res://assets/inherit/mats/*.png。文件大小：mat_guhun 44717 = mats/guhun 44717，shard.png 19154 = mats/shard.png 19154。",
   "fix": "删掉这四个文件和它们的 .import；或者在 export_presets.cfg 的 exclude_filter 里排除掉。"
  },
  {
   "area": "_tasks/inherit/（文档）以及 _tasks/inherit/sim.gd 的合成价标签",
   "severity": "minor",
   "problem": "任务里说的五份工作报告和 report_fix.md（DESIGN 第十一节写着「详见 _tasks/inherit/report_fix.md」）在 _tasks/inherit/ 下都不存在，下一位接手的人没有 API 和改动清单可查。sim.gd 输出里那行 PASS 的标签还写着「五阶的合成价 20 / 30 / 50 / 80 / 150」，而实际神阶已经是 100（同一段输出里打印的就是 100）。",
   "evidence": "`find . -name 'report_*.md'` 什么都没找到。sim 输出：「神阶 赤牙龙噬：100 个 → 差一个…」，下面那行却是「PASS 五阶的合成价 20 / 30 / 50 / 80 / 150」。",
   "fix": "补上报告，或者把 DESIGN 第十一节里的引用改成实际存在的文档。sim.gd 里那行标签改成从 Defs.SYNTH_COST 拼出来，不要写死。"
  }
 ]
}