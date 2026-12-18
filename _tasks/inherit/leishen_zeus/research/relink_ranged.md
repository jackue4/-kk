# 《碧蓝幻想 Relink》远程角色战斗设计调研（给雷神全远程改造用）

- 调研日期：2026-12-14
- 用途：雷神（雷矛 / 标枪投掷）普攻连段与全部技能改全远程时的机制、数据参考
- 范围：机制与数据层面；画面细节不在本文范围（已有逐帧视频）
- 版本注意：资料横跨两个版本。**Ver1.2.x（2024-04，索恩 / 希耶提加入）** 与 **Ver2.0「Endless Ragnarok」（2026，新增大师风格 Master Style，部分招式派生改动）**。凡是只在某一版本成立的内容都单独标出。

## 0. 可信度图例

| 标记 | 含义 |
|---|---|
| 【官】 | 官方来源：官网、Cygames 的 CEDEC 讲演幻灯片、开发者访谈 |
| 【库】 | 攻略站 / wiki 的数据页（relink.gbf.wiki、Game8、アルテマ、ゲームライン） |
| 【玩】 | 玩家实测 / 个人攻略文（游民星空、巴哈姆特、ameblo、note）。数值是秒表或木桩测出来的，只能当量级参考 |
| 【推】 | 我根据上面事实做的归纳或建议，不是 Relink 的事实 |
| 未查到 | 查过但没找到可靠来源，没有编 |

名词对照（英 / 日 / 中，中文译名来自游民星空简中攻略与巴哈繁中攻略，两边不一致时都列出）：

| 英 | 日 | 中 |
|---|---|---|
| Tweyen | ソーン | 索恩 / 蘇恩（玩家俗称「二姐」） |
| Seofon | シエテ | 希耶提 |
| Ultrasight Lv | 魔眼Lv | 魔眼等级 / 箭槽 |
| Multilock Hail | マルチロックショット | 多重锁定射击 / 多重瞄准射击 / 追踪箭 |
| Skybound Art (SBA) | 奥義 | 奥义 |
| Combo Finisher | コンボフィニッシュ | 连段终结技 |
| Link Attack / Link Time | リンクアタック / リンクタイム | 连携攻击 / 连携时间 |
| Chain Burst / Full Burst | チェインバースト / フルチェイン | 奥义连锁 |
| Sigil | ジーン | 因子 |

---

## 1. Tweyen（索恩）

### 1.1 定位与基础数值

- 光属性，武器弓；基础 HP 3260 / ATK 686 / 暴击率 5% / 眩晕值 80。【库】https://relink.gbf.wiki/Tweyen
- 「可以边移动边攻击的远程输出」。【库】https://altema.jp/grablurelink/chara28
- **没有距离衰减**；但 △ 攻击、Clincher 等很多动作自带向后的击退（后坐），会把自己推出站位，甚至推进敌人的地面范围技里。【库】https://game8.jp/gbf-relink/594793
- 箭有飞行时间，拉远了反而打不中好动的小体型目标；玩家普遍认为她实际是「中近距离」角色，扇形箭贴脸全中才是高输出位。【玩】https://home.gamer.com.tw/artwork.php?sn=5929050 ，https://rhbiyori.hatenadiary.jp/entry/2026/03/10/000000
- Game8 英文站给的评价：稳定的远程伤害、控场可靠、靠连段位移保命，但要自己管理距离；强度 B 档。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/606702

### 1.2 独有机制（共 4 条）

1. **魔眼等级（Ultrasight Lv，0~10）**。被动「Dark Huntress / 魔眼の狩人」：攻击和技能命中会涨魔眼等级；按住 △ 可按当前魔眼等级同时锁定多个目标放箭，箭数随等级增加。【库】https://relink.gbf.wiki/Tweyen ，https://game8.jp/gbf-relink/594793
2. **奥义后的强化窗口**。被动「Bring the Thunder / 殲雷の鏑矢」：放完奥义获得该状态，期间伤害技能增伤并附带麻痹。【库】同上。玩家实测补充：只对「下一次攻击技能」生效，任何攻击技能都会把它吃掉；【玩】https://home.gamer.com.tw/artwork.php?sn=5929050 。该 buff 本身没有时限，可以先把技能打完再放奥义。【玩】https://www.gamersky.com/handbook/202405/1740526.shtml
3. **蓄力射击（面板没写）**。所有 □ 和每条连段的第一段 △ 都可以按住蓄力；第二段 △ 不能蓄力，按住它会变成开始蓄多重锁定。蓄力后伤害上限明显更高（□ 约 3 倍上限），眩晕值和魔眼增量也更高。【玩】https://home.gamer.com.tw/artwork.php?sn=5929050 ；【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421
4. **「按了几下 □」决定终结技形态**。□ 的次数（1 / 2 / 3）决定后面两段 △ 是位移射击、扇形散射还是重狙，见下表。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421

### 1.3 普攻连段表

输入以 PS 键位写：□ = 普通攻击，△ = 特殊攻击。Game8 英文站把第一段 △ 叫 Combo Finisher（可蓄力），第二段 △ 叫 Power Finisher（不可蓄力）。

| 名称 | 输入 | 表现与用途 |
|---|---|---|
| Combo A（玩家叫 C1 / ABB） | □ → △（可按住蓄）+ 左摇杆 → △ + 左摇杆 | 两段都是单发射击，同时朝摇杆方向做中距离位移。可前进也可拉开。**没有无敌帧**，不能当闪避用。第一段位移长、第二段翻滚短 |
| Combo B（C2 / AABB） | □ → □ → △（可蓄）→ △ | 扇形散射，**每支箭独立判定伤害**。蓄力后第一段 △ 会多出第二排扇形。大体型贴脸时三条里 DPS 最高，奥义槽回收也最高 |
| Combo C（C3 / AAABB） | □ → □ → □ → △（可蓄）→ △ | 单发高伤狙击箭，伤害、眩晕、魔眼增量都是三条里单发最高。打小体型或站远时的首选 |
| Multilock Hail | 按住 △ | 按魔眼等级放多支追踪箭，见 1.5 |
| 打上げ攻击 | 起跳后立刻 □ | 资料只列了输入 |
| 空中连段 | 空中 □ → □ → □ | 资料只列了输入 |
| 落下攻击 | 空中 △ | 资料只列了输入 |

来源：输入表【库】https://altema.jp/grablurelink/chara28 ，https://gameline.jp/grablu-relink/playable/tweyen/ ；各条用途【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421 ；【玩】https://home.gamer.com.tw/artwork.php?sn=5929050 ，https://www.gamersky.com/handbook/202404/1738939.shtml

补充细节：

- □ 的三段（X1 / X2 / X3）**箭数递增**；常规配装下蓄力把单箭伤害从约 2 万抬到约 8 万，所以三段 □ 都应该蓄。配了专属因子和快蓄后蓄力接近秒蓄，但仍要有「按住」的动作，狂点 □ 收益很低。【玩】https://www.gamersky.com/handbook/202404/1738939.shtml
- 大体型（贝希摩斯）贴脸打 C2，实际命中约 18 + 8 支箭。【玩】https://www.gamersky.com/handbook/202405/1740526.shtml
- 蓄力的 △ 被翻滚取消后，可以跳过蓄力直接派生收招，用于躲招后止损。【玩】同上
- Power Finisher 放出后立刻闪避，可以取消后摇并减少后坐位移。蓄多重锁定时闪避可以取消蓄力。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421
- Game8 日文站的两条基本连：打小体型 = □□□ → 蓄 △ → △；贴大体型 = □□ → 蓄 △ → △（贴大型时 □□△ 是最高 DPS）。【库】https://game8.jp/gbf-relink/594793
- **Ver2.0 改动**：多重锁定可以从「蓄力 △ 终结技」后直接派生，攻击间隔变短。【库】同上

### 1.4 魔眼增量（玩家实测）

x = □，y = △。小数会累积；不到整数不进层。【玩】https://www.gamersky.com/handbook/202404/1739132.shtml

| 连段 | 每段增量 | 合计 |
|---|---|---|
| xyy（C1） | 0.1 + 0.45 + 0.45 | 1.0 |
| xxyy（C2） | 0.1 + 0.2 + 0.5 + 0.5 | 1.3 |
| xxxyy（C3） | 0.1 + 0.2 + 0.3 + 0.725 + 0.725 | 2.05 |
| xxx + 蓄 y + y | 0.1 + 0.2 + 0.3 + 1.45 + 1.45 | 3.45 |

规律：**蓄力让该段增量翻倍，蓄满后的第二段 y 也跟着翻倍**。同一篇文里 C1 蓄力那一行的算式自相矛盾，没有采用。

各技能的魔眼增量见 1.6 表格。Peerless Eye 的「狙击」状态让增量再翻倍。

### 1.5 多重锁定射击（Multilock Hail）

- 按住 △ 发动；箭数 = 魔眼等级相关，等级越高总伤害越高；会消耗魔眼。【玩】https://home.gamer.com.tw/artwork.php?sn=5929050
- 对单个目标使用时**所有箭集中到这一个目标**。【库】https://gameline.jp/grablu-relink/playable/tweyen/
- 攻略一致建议等到 10 级再放，因为专属因子「魔眼の万箭」要求「满级 + 全弹放完」才触发：10% 增伤 30 秒 + 30% 概率追击 30 秒。循环得好可以在 buff 断之前再放一次。【库】https://game8.jp/gbf-relink/594793
- **Link Time 期间魔眼固定为 10**，可以连续放。【库】同上，https://gameline.jp/grablu-relink/playable/tweyen/
- 每支箭的倍率、齐射的具体箭数上限：未查到。

### 1.6 技能表（8 个，战斗中带 4 个）

冷却没有官方数据页，全部是玩家实测，两份来源并列。倍率和伤害上限来自 relink.gbf.wiki 的 Skill Data（所有技能 DMG Multiplier 一栏都是 120）。

| 技能（英 / 日 / 中） | 效果 | 冷却【玩】 | 倍率 / 上限【库】 | 多段、范围、位移 | 魔眼增量【库 / 玩】 |
|---|---|---|---|---|---|
| Clincher / クリンチャー / 致命一击 | 朝前方放一发重箭，敌人身上弱体数越多伤害越高（只加伤害不加上限） | 45s / 约 47s | 0 弱体时 1815 / 199,999 | 单发，射程远，高眩晕，出手慢，自带后坐 | +2 |
| Depravity / ディプラヴィティ / 堕落箭雨、腐化 | 向前持续射箭；按住可延长，并按顺序挂 攻击下降 → 防御下降 → 灼热 → 中毒 → 缓速，最多 5 种。奥义后使用可带麻痹 | 180s / 约 3 分 | 每 hit 53 / 3,999 | 多段，持续射击，按住延长 | +2~3（不蓄约 1，按满约 3） |
| Lethal Rain / キリングレイン / 致命箭雨、殺戮之雨 | 在范围内降下箭雨，眩晕值高；按住可指定落点（锁定中不能移动落点） | 30s / 约 32s | 每 hit 259 / 19,999 | 多段，范围，放置型，脱手 | +1~2（静止目标约中 6 发） |
| Valiant Weave / ヴェリエンス / 散矢疾影 | 跳起射 3 箭并向后回避；空中推摇杆可改回避方向 | 10s / 约 10s | 233 / 19,999 | 3 段，带后跳位移 | 固定 +1 |
| Wheel of Death / フェアタイレン / 圆弧散射、散環 | 原地旋转向四周放箭，命中把敌人打浮空 | 10s / 约 32s（两份来源冲突） | 103 / 7,999 | 多段，全方向，每箭独立判定；贴大体型 10 发以上 | +1~2，全中约 +5 |
| Merculight / マーキュライト / 信使神光、共鳴虹光 | 自身攻击上升 + 幻影（抵消 3 次受击） | 约 80s，持续约 33s | 无 | 自 buff | 无 |
| Peerless Eye / ピアレス / 弓魄无双、絕騎 | 自身霸体（怯み無効）+ 狙击（魔眼增量翻倍） | 约 2 分，持续约 33s | 无 | 自 buff | 增量 ×2 |
| Two-Crown's Strife / 二王の諍い / 二王之诤 | 向前方放一轮齐射，命中延长敌人身上弱体时间 | 开战后 180s（另一说约 3 分 10 秒）才可用，**全场一次**；不吃减冷却；倒地（濒死）会重置等待时间 | 首 hit 5344 / 599,999 | 多段，跳起空中齐射 | 直接充满 10 |

来源：效果文本【库】https://relink.gbf.wiki/Tweyen ，https://game8.jp/gbf-relink/594793 ；倍率【库】https://relink.gbf.wiki/Tweyen/Skill_Data ；冷却【玩】https://www.gamersky.com/handbook/202404/1738939.shtml 与 https://ameblo.jp/hetarerimuru/entry-12852504608.html ；魔眼增量【库】https://gameline.jp/grablu-relink/playable/tweyen/

数值口径不一致的地方：

- Depravity 的防御下降：relink.gbf.wiki 和 Game8 日文站写 10%，Game8 英文站、ゲームライン、游民星空写 30%。攻击下降各家都是 30%。
- Merculight 的攻击上升：relink.gbf.wiki 和 Game8 日文站写 30%，Game8 英文站、ゲームライン、ameblo 写 40%。
- 可能是版本差异，未能确认哪个是现行值。

玩家对技能的使用评价（做技能定位时有用）：

- Depravity + Clincher 是固定搭配：先挂满 5 个弱体再放 Clincher。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421
- Clincher 命中有较高概率重置 Depravity 的冷却（Ver2.0 文章）。【玩】https://www.gamersky.com/handbook/202608/2187773.shtml
- Lethal Rain 总伤约为 Clincher 的一半；是放置型，目标一动就打空。【玩】https://home.gamer.com.tw/artwork.php?sn=5929050 ，https://note.com/firm_lupine699/n/n6077f2e620b3
- Valiant Weave 的固定后跳在想贴脸输出时很难受，两位作者都不推荐。【玩】https://www.gamersky.com/handbook/202404/1738939.shtml ，https://note.com/firm_lupine699/n/n6077f2e620b3
- 灼热 / 中毒的持续伤害：一说只跟目标难度有关（木桩上 58 跳、每跳约 3 万），一说按面板攻击力 ×2 计算且上限为目标最大生命的 1.5%。两种说法出自同一站点不同作者，互相矛盾，未能确认。【玩】https://www.gamersky.com/handbook/202404/1738939.shtml ，https://www.gamersky.com/handbook/202405/1740526.shtml

### 1.7 奥义与连携

- 奥义名：**Asteroid Jaeger / アステロイド・イェーガー**。只在搜索结果摘要里看到 Fextralife 和アルテマ这样写，Fextralife 原页打不开，没能复核。https://granbluefantasyrelink.wiki.fextralife.com/Tweyen
- 官方中文名：未查到（任务里猜的「猎星神矢」无法证实）。
- 奥义的倍率、命中段数、演出分镜的文字资料：未查到。通用的奥义演出结构见 4.5。
- 奥义后获得 1.2 第 2 条的强化窗口。从奥义接 Two-Crown's Strife 打未麻痹的敌人，麻痹约 19 秒；麻痹时长随该敌人被上异常的次数递减，实战最少约 8~10 秒。【库】https://gameline.jp/grablu-relink/playable/tweyen/
- Link Attack 的专属追加效果：未查到。Link Time 效果见 1.5。

### 1.8 专属因子与大师风格（相当于官方给出的「手感旋钮」）

专属因子【库】https://relink.gbf.wiki/Tweyen

| 因子 | 效果 |
|---|---|
| Dark Huntress's Volley / 魔眼の万箭 | 满魔眼时把蓄满的多重锁定全弹放完：增伤（wiki 写 15%，日文站写 10%）30 秒 + 30% 概率追击 30 秒 |
| Dark Huntress's Surge / 魔眼の凛翔 | 普攻连射速度 +10%，射击时移动速度 +15% |
| Dark Huntress's Warpath / 魔眼の戦気 | 蓄力时间 −20%，增伤 +20%，眩晕值 +30%；蓄力攻击 20% 概率随机挂 攻击下降 / 防御下降 / 灼热 / 中毒 |

Ver2.0 大师风格「觉醒：多重锁定特化 / Hail to Multilock」的核心三级【库】https://relink.gbf.wiki/Tweyen ，https://game8.jp/gbf-relink/594793

1. 满魔眼时蓄满的多重锁定伤害上限 +20%。
2. Power Finisher（派生终结技）命中获得「煌矢 / Piercing Gleam」层数（最高 5），每层魔眼增量 +10%、多重锁定增伤 +1%；Peerless Eye 改为直接给 5 层煌矢。
3. 煌矢上限变 10 但持续变短，6 层以上每层多重锁定增伤 +2%，10 层时附带 10% 追击；Peerless Eye 改为直接给 10 层。

另两条风格：「真髓：Clincher 强化」每给敌人上一次弱体叠一层（最高 5），提高下一发 Clincher 的攻击力；「极意：二王特化」二王冷却 −10%，带着二王时 □ / △ 攻击附带吸血。【库】https://game8.jp/gbf-relink/594793

### 1.9 推荐循环

- Ver1.2：有技能放技能，没技能按距离选 C2 或 C3，魔眼满 10 就按住 △ 放掉。没有固定套路。【玩】https://home.gamer.com.tw/artwork.php?sn=5929050
- 快速充魔眼：□□□ → 蓄 Combo Finisher → Power Finisher → 立刻闪避取消，重复到 10 级，再把多重锁定蓄满放出。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/607421
- Ver2.0（8 步）：Merculight → Depravity → Lethal Rain → Clincher → 满魔眼放多重锁定 → 用不蓄力的 Combo A 快速叠到 10 层煌矢 → 用蓄力的 Combo C 把魔眼打到接近满 → 用不蓄力 Combo A 补满或续煌矢 → 再放多重锁定，如此往复；技能转好就回到开头。【库】同上
- Link Time：先开 Merculight，然后在魔眼锁满的状态下反复按住 △ 放多重锁定，不用躲后摇；Lethal Rain 脱手快，适合穿插在两次齐射之间。【玩】https://www.gamersky.com/handbook/202608/2187773.shtml ，https://www.gamersky.com/handbook/202404/1738939.shtml

---

## 2. Seofon（希耶提）

先说清楚定位：他在 Relink 里是**带召唤体的近战剑士**，不是远程。对雷神有参考价值的是「飞剑 / 剑神协同」这套资源结构，以及技能 Infinito Creare 的剑雨。

### 2.1 基础数值与两条资源

- 风属性，武器剑；基础 HP 3530 / ATK 709 / 暴击率 5% / 眩晕值 80。【库】https://relink.gbf.wiki/Seofon
- 被动「Star Sword Sovereign / 天星剣王」：连段终结技命中涨**剑神槽（Avatar gauge）**；按 △ 消耗剑神槽召唤剑神（一个跟自己同步出手的分身），召唤期间槽持续下降。【库】同上
- 被动「Spirit Swords / 剣海」：剑神在场时终结技命中涨**剑光等级（Swordshine Lv）**；按剑光等级出现**追加攻击**。【库】同上
- UI 上左半是剑神槽，右半（天蓝色）是剑光槽。【库】https://gameline.jp/grablu-relink/playable/sefon/

节奏数据【库】https://gameline.jp/grablu-relink/playable/sefon/ ，https://game8.co/games/Granblue-Fantasy-Relink/archives/609343

- 剑神槽不满也能召唤；归零自动解除。
- 以 Combo C 为主约 6 次终结技充满剑神槽，只用 Combo A 约 12 次。
- 剑神在场时，约 3 次 Combo C 终结技把剑光充满；用 3 个技能大约到 2 级，再打几次 Combo B 到 3 级（最高 3 级）。
- 剑神在场时剑神槽不再靠普通终结技回复，只有 Link Attack 能回（Ver2.0 的大师风格改了这一点，见 2.4）。
- Link Time 期间两条槽都锁满。

### 2.2 普攻连段表

带 ↑ 的那一下命中会涨剑神槽。【库】https://game8.jp/gbf-relink/594850 ，https://altema.jp/grablurelink/chara27

| 名称 | 输入 | 备注 |
|---|---|---|
| Combo A | □ → △ → △↑ | 充槽量最少 |
| Combo B | □ → □ → △ → △↑ | Game8 英文站推荐的主力循环，可在段间闪避而不断连 |
| Combo C | □ → □ → □ → △ → △↑ | ゲームライン推荐的基本连 |
| Combo D | □ → □ → □ → □↑ → △↑ | |
| Combo E | □ → □ → □ → □↑ → △↑ → △ | 最后一下是「剑神终结技 / avatar finisher」，会把剑神送还 |
| 剑神切换 | △（非连段中） | 召唤 / 收回 |
| 打上げ攻击 | 起跳后立刻 □ | |
| 空中连段 | 空中 □ → □ → □ →（□）→ △↑ | 两个日文站写的 □ 次数差一下（3 或 4） |
| 落下攻击 | 空中 △ | |

- 每升一级剑光，所有攻击和技能都增加命中数和伤害。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/609343
- 追加攻击（飞剑）的具体数量、每级倍率：未查到。

### 2.3 技能表（8 个）

冷却秒数：未查到（唯一有数的是七星的可用时间）。倍率来自【库】https://relink.gbf.wiki/Seofon/Skill_Data ，效果来自【库】https://relink.gbf.wiki/Seofon 与 https://game8.jp/gbf-relink/594850

| 技能（英 / 日） | 效果 | 倍率 / 上限 | 剑光等级的加成 |
|---|---|---|---|
| Barrido / バリード | 快速突进。冷却短，接近手段 | 每 hit 130 / 9,999 | 剑神同时攻击，hit 数增加 |
| Infinito Creare / インフィニート・クレアーレ | **向前方敌人射出无数灵剑**的弹幕。出手慢、伤害高，主力技能 | 每发 210 / 19,999 | **剑的数量增加** |
| Despedazar / デスペダザール | 快速连斩，动作短 | 每 hit 330 / 34,999 | 剑神同时攻击，hit 数增加 |
| Rotura / ロンピエンド | 先向后回避，再跃向前方斩击，眩晕值高 | 495 / 44,999 | 剑神同时攻击，hit 数增加 |
| Prisión de Armas / プリジオン・デ・アルマス | 把剑插地，攻击前方扇形并上缓速 | 140 / 29,999 | 剑神同时攻击，伤害增加 |
| Tempesta / テンペスターレ | 自身暴击率上升 30%~50%、攻击上升 20%~30%，并**把剑神槽直接充满** | 无 | 效果量提高 |
| Ispirazione / イスピラツィオーネ | 自身仇恨上升 + 防御上升 30% | 无 | 追加弱体无效 |
| Seven-Star's Brilliance / 七星の煌めき | 全队奥义槽充满。全场一次，开战约 6 分 20 秒后才可用，不吃减冷却，濒死重置；发动动作很长，被取消要重来 | 无 | 无 |

七星的可用时间来自【库】https://gameline.jp/grablu-relink/playable/sefon/

### 2.4 专属因子与大师风格

专属因子【库】https://relink.gbf.wiki/Seofon

| 因子 | 效果 |
|---|---|
| Spirit Edge's Rally / 剣聖の練気 | 剑神在场时每放一个技能，剑光 +12.5% |
| Spirit Edge's Fury / 剣聖の閃刃 | 剑神在场时攻击 +30%、眩晕值 +30%、伤害上限 +15% |
| Spirit Edge's Warpath / 剣聖の戦気 | 剑神终结技命中后 30 秒：增伤 20%、霸体、弱体无效、吸血 |

Ver2.0 大师风格【库】https://relink.gbf.wiki/Seofon ，https://game8.jp/gbf-relink/594850

- **觉醒：剑神槽强化**。终结技 / 伤害技能 / Link Attack 命中额外回 5% 剑神槽，但剑神在场时槽消耗 +30%。剑光 2 级以上获得「集諦」层数（最高 5），每 7 秒升一层，1 层增伤 5%，之后每层 +10%（5 层共 +45%）；剑神离场清空。用剑神终结技主动送还的话，下次召唤剑光直接从 2 级开始。
- **真髓：剑之雨**。剑光满级时**按住技能键可以持续发射 Infinito Creare，直到剑神槽打空**；打空后自动派生跳斩，再按 △ 出派生终结技。Link Time 里剑光锁满、剑神槽锁满，所以可以一直射。
- **极意：剑神切换特化**。召唤或送还时给霸体并回复 10% 最大 HP（30 秒一次）；剑光 1 级以上自带追击。

### 2.5 奥义、连携、循环

- 奥义名：**Cien Mil Espadas**。只在搜索结果摘要里看到 Fextralife 这样写，原页打不开，没能复核。https://granbluefantasyrelink.wiki.fextralife.com/Seofon
- 奥义倍率、演出分镜的文字资料：未查到。
- Link Attack 会大量回复剑神槽和剑光。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/609343
- 核心规则：**只在剑神在场时放技能**；剑神不在时用 Tempesta 或终结技攒槽，槽过半就可以召。【库】同上
- Ver2.0 循环：开场立刻召唤（没槽也召）→ Barrido 贴近 → Infinito Creare、Despedazar 回槽 → 打 Combo B 到剑光 3 级 → Tempesta 回满槽 → 继续 Combo B，技能好了就放 → 技能全在冷却且槽快空时用 Combo E 以终结技送还 → 技能一好马上再召。【库】同上

---

## 3. 其它远程 / 法师角色的普攻设计

冷却来自【库】https://al-gest.com/gbf-relink/gbf-relink-cooldown/ （2024-02 页面，带「约」）；被动文本来自【库】https://game8.jp/gbf-relink/587450

### 3.1 Rackam（拉卡姆）：蓄热 + 节奏连射

- 被动 1：□ 攻击和 Link Attack 命中涨**热量槽**；热量越高，△ 的蓄力时间越短。
- 被动 2：按住 □ 一次打出最多 3 发；**按固定节奏连续输入 □ 会提高威力**，踩中节奏时角色身上出十字闪光。
- △ 长按是可蓄 4 档的重击（ブルスナイプ），只有热量槽在红区时才是高伤害。基本循环：□（稍微按住）反复 → △ 长按。【库】https://altema.jp/grablurelink/chara6
- 技能里和资源挂钩的两个：荒野の硝煙（攻击 +30%、暴击 +30%、自身防御 −30%，热量立刻满且一段时间不衰减，约 85s）；デュレーション（滑步回避，约 30s，回避成功热量直接满）。コフィンメーカー（按住延长的连续射击，约 65s，可以不等冷却结束再次使用）。
- 开发者提到过一次平衡事故：拉卡姆一度过强，于是调整了火力，并让敌人**优先瞄准远程角色**、定期放全屏攻击。【官】https://www.famitsu.com/news/202308/23313289.html

### 3.2 Io（伊欧）：蓄力咏唱分档

- 被动 1：□ 攻击蓄力后放出会涨**魔力涡 Lv**（最高 3）；魔力涡 Lv 决定 △（Stargaze）的最大蓄力档数，最多 4 档。
- 被动 2（高速咏唱）：魔力涡 Lv 刚上升后马上按住 △，蓄力时间大幅缩短。
- Stargaze 蓄满约等于奥义 4 倍的伤害；放出后魔力涡归 0。**蓄力途中闪避不会丢失蓄力状态**。【库】https://altema.jp/grablurelink/chara7
- □ 连段是 3 段、每段都可蓄。短冷却技能 Fire（约 20s）和 Ice（约 20s，边后跳边射）发动时也涨魔力涡，所以技能本身就是蓄力循环的一环。
- 高难度下的实用打法是「不蓄力 △ → 闪避 → △ → 闪避」连发，因为蓄力时不能移动。【库】同上；【玩】https://rhbiyori.hatenadiary.jp/entry/2026/03/10/000000

### 3.3 Eugen（欧根）：瞄准模式 + 可引爆的放置物

- 被动 1：按住 □ 进入**瞄准模式**，自己操作准星；瞄准中不能移动，但攻击威力上升（实测约 1.5 倍：1195 对 821）。
- 被动 2：贴近敌人时 □ 变成近身格斗三连。
- △ 是手雷：后撤一步放在身前；按住 △ 指定落点放高威力版；瞄准模式下 △ 把高威力版放到前方远处。最多放 3 个，**用射击引爆**，手雷伤害约为射击的 3 倍，眩晕值很高。瞄准模式下按住 □ 是贯通弹，大体型能吃 3 hit。基本连：按住 □ → △ → △ → △ → 按住 □。【库】https://altema.jp/grablurelink/chara15
- 开发者的说法：欧根是「重视狙击」的另一种玩法，把扔出去的炸弹打爆造成大伤害。【官】https://blog.ja.playstation.com/2024/01/31/20240131-granblue/
- インターセプト（约 12s）：快速后闪再射击；卡着敌人攻击的时机用会得到霸体并提高这一枪的威力。

### 3.4 Rosetta（罗赛塔）：放置炮台

- △ 在地上种蔷薇，蔷薇自动攻击范围内敌人，命中涨蔷薇 Lv；有蔷薇在场时打出终结技给全队加 buff，效果随最高蔷薇 Lv 提升。
- 玩家评价：对机动高或会飞的敌人很弱，是全角色里最需要重做的一个。放置物打不到移动目标是这类设计的通病。【玩】https://rhbiyori.hatenadiary.jp/entry/2026/03/10/000000

### 3.5 Eustace（尤斯提斯，Ver2.0 新增）：弹药 + 装填

- X 消耗子弹射击，Y 装填；**距离越远伤害越低**（Relink 里少见的衰减设计）。
- X 命中涨充填槽；Link Attack 之后或充填槽满时装填，会装入强化弹。技能 プレイウィズファイア 让一段时间内衰减无效。【库】https://game8.jp/gbf-relink/587450

---

## 4. Relink 通用战斗系统

### 4.1 设计方针（官方原话级）

- 概念是「最高的角色游戏」。两根支柱：通过动作体验角色魅力；不擅长动作游戏的人也能玩得开心。
- 基本方针：「重视进攻爽感、谁都能打得帅的战斗」。落地为两条规则：① **只连打普攻键也能不断打出帅气动作**；② **降低攻击动作的风险：闪避的插入最优先，允许防御与攻击同时输入**。
- 28 个角色 × 3 种大师风格 = 84 种玩法。
- 来源：【官】CEDEC2026 讲演幻灯片第 6~15 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10 ；报道 https://www.4gamer.net/games/982/G098219/20260728036/
- 攻击中任何时候都能用闪避取消；重视按键响应；速度不是「刻意做快」，而是「让角色帅气地动起来」自然得到的结果，太慢不爽、太快太忙。【官】https://blog.ja.playstation.com/2024/01/31/20240131-granblue/

### 4.2 连段与终结技

- □ 连打若干下后按 △ 派生终结技；多数角色的终结技命中会推进自己的专属资源（主角涨 Class Lv、希耶提涨剑神槽、罗赛塔触发全队 buff）。【库】https://game8.jp/gbf-relink/587450
- 闪避不会打断连段计数；防御会。【库】https://altema.jp/grablurelink/kaihi ，https://altema.jp/grablurelink/guard
- 角色动作数据按「控制方法」拆分：单发攻击、蓄力攻击、按键连打攻击、位置指定、瞄准控制等；每条动作数据包含控制方法、动作、状态效果、飞行道具设定、连段派生目标。不同角色的「落点指定类」技能共用同一套标记操作控制。【官】幻灯片第 32~34 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10

### 4.3 眩晕槽、Link Attack、Link Time

- 敌人头顶的蓝色眩晕槽靠攻击（伤害越高涨得越多）和完美防御来涨；**停手会随时间回落**，所以能持续命中的远程角色充槽最稳。奥义和奥义连锁不涨眩晕槽。【库】https://altema.jp/grablurelink/stungauge
- 槽满出现「Link Chance」，持续约 2.5 秒，在蓝色圆圈范围内按 ○ 发动 Link Attack；之后槽变紫色约 15 秒不能再涨。【库】同上，https://altema.jp/grablurelink/linkattack
- Link Attack 伤害约为普通攻击的 4 倍（体验版测试）；近战角色会飞扑过去，等于一次免费突进；并触发角色专属追加效果（缩短连段、涨专属槽、强化技能等）。【库】https://altema.jp/grablurelink/linkattack
- Link 等级靠这些行为涨：Link Attack、奥义（+10%）、奥义连锁、蓝药、救起队友。到 100% 后全员一起做 Link Attack 进入 Link Time。【库】https://game8.co/games/Granblue-Fantasy-Relink/archives/612020 ，https://altema.jp/grablurelink/ougi
- **Link Time 效果**：敌人进入慢动作；攻击约 ×1.4；暴击率约 10% → 18%；技能冷却大幅缩短（实测 22 秒的技能变约 6 秒）；**角色专属槽全程锁满**；HP 持续回复。时长没人打约 8 秒，四人持续命中可延长到约 15 秒。【库】https://altema.jp/grablurelink/linktime
- 官方对四种连携的定位（按频度从高到低）：Link Attack = 一齐攻击带来的瞬间攻守逆转；奥义连锁 = 连续奥义叠出强力追击；Link Time = 敌人变慢、玩家性能也提升的奖励时间；Ascend Chain（Ver2.0 新增）= 奥义连锁的扩展。【官】幻灯片第 40 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10

### 4.4 奥义、奥义连锁、Overdrive 与 Break

- 奥义槽 100% 时 L3 + R3 发动；攻击命中和受击都涨槽；**队友放奥义时其他人各 +10%**，所以四人槽为 100 / 90 / 80 / 70 就能连放四个。【库】https://altema.jp/grablurelink/ougi
- 两人以上连续放奥义触发 Chain Burst，人数越多越强，四人为 Full Burst；连锁属性取第一个发动者的属性。【库】https://altema.jp/grablurelink/chainburst
- Boss 进入 Overdrive 时 HP 下面出现模式槽，打空进入 Break，Boss 暂时不能行动；奥义连锁削模式槽很有效。【库】https://altema.jp/grablurelink/break

### 4.5 奥义的演出结构与站位处理

- 奥义的数据结构全角色统一为三段：**始动攻击 → cut-in → 奥义演出**。【官】幻灯片第 31 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10
- 制作顺序：动作组先做角色动作和镜头，再交给特效等其它组完成；奥义和开场演出由横跨全角色的专职人员负责，因为涉及语音和灯光。【官】https://cgworld.jp/article/202405-cgw309-relink03.html
- 目标：「不妨碍队友战斗的同时做出大规模的帅气演出」。不切到专用场地，当场无缝发动：预先规定每个奥义需要的空间，在**以敌人为圆心、固定半径的圆周上搜索可发动的位置**。
- 为了每次发动奥义时**敌人朝向不变**，宁可让玩家位置跳一下：**把发动者传送到敌人正面**，以减轻对队友的影响。
- 来源：【官】幻灯片第 48~51 页，同上链接。
- 副作用（玩家反馈）：多人时别人的奥义 cut-in 会打断靠节奏输入的角色，有人希望能把它缩到屏幕角落。【玩】https://steamcommunity.com/app/881020/discussions/0/4208119778370444605

### 4.6 完美闪避、完美防御

- 闪避（R2）：被打中前一瞬闪避触发完美闪避，获得无敌时间。**连续第 3 次闪避会有一段不能操作的大硬直**。【库】https://altema.jp/grablurelink/kaihi
- 防御（L1，地面和空中都能用）：被打中前一瞬防御触发完美防御，没有击退并且涨敌人眩晕槽。防御特效颜色 蓝 → 黄 → 红，红色时再挡会破防。防御期间不能攻击和闪避。【库】https://altema.jp/grablurelink/guard
- 完美防御成功时手柄给更强的震动，让玩家感到成败。【官】https://blog.ja.playstation.com/2024/01/31/20240131-granblue/
- 完美闪避 / 完美防御的判定帧数：未查到。

### 4.7 锁定与镜头

- L2 锁定，右摇杆切换目标或部位，被锁目标上有橙色指示。锁定后**镜头和角色朝向都固定朝向目标**，镜头始终跟随目标，自由度下降。目标死亡自动解除，可开「自动切换目标」。【库】https://altema.jp/grablurelink/rockon
- 选项里和镜头有关的开关：镜头灵敏度、上下 / 左右反转、**行进方向补正**（自动转到背后）、**攻击方向补正**（自动转到背后）、地形补正、**镜头振动**（是否让画面演出和振动联动）。【库】https://altema.jp/grablurelink/osusumesettei
- Link Attack 的镜头（官方做法）：定位是「战斗中无缝发生的高频度、小规模连携」，所以**不做大演出，靠镜头控制来给爽感**。三个问题和对策：
  1. 操作中镜头位置不同，可能拍不到玩家，或者切到演出镜头的移动量太大 → 准备 **4 个演出机位，按当前镜头位置选最近的一个**。
  2. 打大型敌人时每次 Link Attack 镜头都贴得太近、没法玩 → **按敌人体型混合镜头数据**。
  3. 每个角色的 Link Attack 方式都不一样 → 只分**近战型 / 远程型**两类镜头数据来覆盖全部。
- 来源：【官】幻灯片第 43~46、51 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10
- 玩家负面反馈：镜头在战斗中会被拉来拉去，即使关掉补正选项也会自己复位。【玩】https://steamcommunity.com/app/881020/discussions/0/4208119778370444605
- 普通技能释放时镜头是否推拉、震动幅度、特写规则：未查到文字资料。

---

## 5. 官方技术资料：特效、动作、打击感

### 5.1 CEDEC2026「连接美术与游戏设计的 VFX 设计」（蔦 直樹，Cygames）

幻灯片 125 页，以下是我逐页看图整理的要点（页码为幻灯片页码）。https://speakerdeck.com/cygames/cygames_202607_cedec2026_11 ；会议页 https://cedil.cesa.or.jp/cedil_sessions/view/3355 ；第三方听讲笔记 https://zenn.dev/kurie/articles/e90506f98cd5f9

**总原则（第 5~31 页）**

- VFX 的职责是「把玩家做判断所需的信息传达出去」：发生了什么、范围多大、是什么性质、持续多久、什么时机。
- 两个要同时成立的目标：作为信息成立；在世界里看起来自然。「信息性强」和「融入世界」天然对立。
- 凭感觉提「太花了、压一压」会让修改来回摇摆；把 VFX 当信息来整理，评审才有依据。
- 四人同屏时画面极度拥挤，只把单个特效做好仍然会崩，所以分两层处理：单个 VFX 的设计 + 画面整体的整理。

**单个 VFX 的三条设计规则（第 33~79 页）**

1. **硬边 / 软边**。硬边 = 止住视线、让信息的「芯」立得住；软边 = 让视线流过去、容易融入环境。要提高辨识度时在中心放强硬边；不想显眼的部分用软边。不整理就做的后果：主次消失、从画面里浮出来、信息的芯读不出。听讲笔记补充：目标比例约 **硬 3 : 软 7（按元素数量算，不按面积）**，硬边只留给发生源和能量核心；镜头拉远时关键硬边部件会放大。
2. **锚点（位置 / 方向 / 时机）**。
   - 位置：把模糊的立体现象变成玩家能读准的线索。改前「看得出面积但进深不明」；改后加带透视变形的部件让人能推出进深，并且与引擎里的实际判定一致。飞行物的距离难读时，**在它下方的地面打一盏点光**作为位置线索。
   - 方向：加沿移动方向拉伸的部件，让行进方向一眼可读。
   - 时机：把模糊的预兆做成明确的发生时机线索（例：落点处先出地面裂纹 / 火光）。
   - 锚点弱：玩家要自己补全意义，位置 / 方向 / 时机的判断会犹豫，累积成「不讲理」的压力。锚点强：一眼看懂，注意力可以放在判断和输入上，得到「我读懂了所以我应对了」的认同感。
3. **亮度分配**。全部一样亮，视线会散；给亮度差，视线才会聚。把亮度集中在想让人读的地方，做出起点和余波的主从关系。没做亮度设计的后果：视线停留点太多、主体和余波分不清、信息入口模糊。

**画面整体的三条整理规则（第 80~115 页）**

1. **显示时间**。攻击特效的余韵叠起来会让画面浑浊。先确认攻击模式（单发 / 连续 / 多个重叠），再按模式重新定寿命；连续命中类要更短。
2. **画面的压**。镜头靠近特效时会非常刺眼；用镜头淡出把部件消掉观感不好。实际做法是在材质里加一套**随距离联动的亮度钳制**，参数为「亮度钳制值、开始距离、插值距离」。光束类攻击整体降亮度。刺眼程度的检查分三级：组内 → 美术总监 → 总监。
3. **空间密度**。优先级从高到低：**危险范围和技能效果范围 > 自己的攻击 > 别人的 VFX**。间引（削减）的对象是别的玩家的攻击余波和装饰粒子；必须保留的是敌人攻击、危险范围、自己的攻击、buff、屏障、治疗区域。游戏里给了「特效显示量」选项：通常 / 稍少 / 少。

**流程建议（第 117~124 页）**：从原型阶段就把 VFX 当信息来设计，不要留到后工序补。

### 5.2 CEDEC2026「战斗制作事例」（平手 智、三木 達，Cygames）

- 设计方针、动作数据结构、连携镜头、奥义站位：已写在 4.1、4.2、4.5、4.7。
- 迭代方法：点子 → 仮实装 → 正式实装。仮实装按会议记录直接做，2~3 天出一版；动作只要看得出大致 pose，VFX 最低限度或没有；「不追求 80 分，用最快速度打出 30 分」。每个角色的「好玩点在哪」要先写下来。【官】幻灯片第 17~22 页 https://speakerdeck.com/cygames/cygames_202607_cedec2026_10
- 同伴 AI 的一个可借鉴做法：AI 太积极会把敌人先打死，于是加入「架势走路」（移动中短暂停顿）给玩家留出手机会。【官】https://www.4gamer.net/games/982/G098219/20260728036/
- 该讲演没有讲命中停顿、镜头震动的参数。

### 5.3 CGWORLD vol.309 特集第 3 回「动作篇」

【官】https://cgworld.jp/article/202405-cgw309-relink03.html

- 连段第一击从输入到命中的帧数：**古兰 17 帧、兰斯洛特 12 帧、齐格飞 27 帧、韦恩 25 帧**（文章没写帧率基准）。
- 跨角色**统一**的量：跳跃高度、跑速、**连段第一击的踏步距离、击退距离**。差异化靠 pose 和连段构成来做。
- 流程：总监、策划、程序、动作师一起边画连段表边定方针；仮动作阶段 2 个月到半年，正式打磨 5~7 个月。
- 同一期纸质版有敌人动作和特效的解说，网络版没有；第 4 回「过场篇」当时未公开。

### 5.4 其它官方资料

- CEDEC2024 过场制作讲演：过场、对话、过渡场景用同一工具，过场到战斗不用黑屏而是专门的过渡场景；过场专用的灯光和后处理在切回可操作状态时必须同帧关掉。没有讲战斗中的奥义镜头。【官】https://www.4gamer.net/games/609/G060981/20240827030/
- CEDEC2024 音效讲演：20 多个可操作角色每人有一套音效概念，重点是角色间差异化与全作一致性。公开摘要没有命中音、混音优先级的细节。【官】https://cedil.cesa.or.jp/cedil_sessions/view/3016
- 手柄触觉：大剑、重拳、双刀等武器的振动手感各不相同。【官】https://blog.ja.playstation.com/2024/01/31/20240131-granblue/

### 5.5 这一项里没查到的

- **命中停顿（hitstop）的帧数或实现方式**：官方讲演、访谈、攻略站都没有。
- **镜头震动的幅度、时长、触发规则**：只知道选项里有「镜头振动」开关。
- **压暗背景 / 降曝光来衬托特效的做法**：VFX 讲演讲的是反方向（给特效自身做亮度钳制、整体降亮度），没有提到压暗场景。
- **粒子形状语言**（针状放射线、星芒、晶体碎片）的官方说明：没有。讲演只有「硬边留给发生源和能量核心」这一层抽象规则。
- GDC 讲演、Cygames 技术博客上的 Relink 战斗 / 特效专文：没找到。

---

## 6. 把远程角色做爽：12 条可执行要点

每条先写 Relink 的事实依据，再写落到雷神的建议。建议部分都是【推】。

1. **同一个键做「短按快射 / 按住蓄力」两档，蓄力档给实打实的差距**。
   依据：索恩所有 □ 和第一段 △ 都可蓄；蓄力抬高伤害上限约 3~4 倍、眩晕更高、资源增量翻倍（1.2、1.4）。
   建议：雷矛普攻短按 = 小雷矢快投，按住 = 蓄一支粗雷矛。蓄力时间要短（索恩配装后接近秒蓄），差距放在伤害、硬直和资源上，不要放在「等很久」上。

2. **用「按了几下普攻再按派生键」来选终结技的功能**。
   依据：索恩 1 下 □ = 位移射击，2 下 = 扇形多段，3 下 = 单发重狙（1.3）。
   建议：雷神可以照搬这三档：1 段后派生 = 后撤 / 侧移投掷；2 段后派生 = 扇形多矛；3 段后派生 = 贯穿重矛。玩家不用记招，只要记「近了按两下、远了按三下、要跑按一下」。

3. **给每个终结技配资源增量，重的给得多；资源满了有一个按住就放的大齐射**。
   依据：魔眼增量 0.1 / 0.2 / 0.3（□）对 0.45 / 0.5 / 0.725（△），蓄力翻倍，10 层满；多重锁定的箭数 = 层数，单体时全部汇聚到一个目标（1.4、1.5）。
   建议：雷神做一条 0~10 的「雷印」层数，满层后按住派生键放 10 支追踪雷矛。单体时全部打同一个目标，保证打 Boss 不亏。

4. **多段、每发独立判定的扇形和环形弹幕，是给远程角色的「贴脸奖励」**。
   依据：C2 扇形箭和 Wheel of Death 的每支箭独立算伤害，贴大体型能中 10~26 支，是理论最高 DPS 和最快充能手段（1.3、1.6）。
   建议：全远程不等于站桩。留一两个「越近中得越多」的招式，让高手有往前压的理由；数值上单发低、总量高。

5. **位移要长在招式里，但别让后坐把人推出站位**。
   依据：C1 边射边位移；Valiant Weave 跳起三连射后跳（10 秒冷却）；伊欧的 Ice 后跳射击；欧根的 Intercept 后闪并在卡准时机时强化反击（3.2、3.3）。反面教材：索恩的后坐会把人推进危险区，固定后跳的技能被两位作者差评（1.1、1.6）。
   建议：后跳方向可用摇杆改（Valiant Weave 就能改）；带后坐的重招允许闪避取消后摇。项目既有约束是战斗中镜头不跟招式位移晃动，所以后坐位移只动角色、不带镜头。

6. **蓄力要分档、要看得见、要保得住；再给一个节奏输入的小奖励**。
   依据：伊欧和拉卡姆的 △ 都是 4 档蓄力；伊欧闪避不丢蓄力，刚涨完资源立刻蓄会大幅加速；拉卡姆热量越高蓄得越快，按节奏连射增伤并出十字闪光（3.1、3.2）。
   建议：雷神的大招蓄力做 3~4 档，每档有清楚的视觉和音效台阶；蓄力中闪避保留档位；普攻踩中节奏给一个小闪光和少量增伤。

7. **做一个「召唤体协同」的强化期，期间所有技能加段数、加投射物数量**。
   依据：希耶提终结技充剑神槽 → 召唤 → 在场期间终结技涨剑光等级 → 每个技能命中数或飞剑数量增加；用终结技主动收回还有奖励；Tempesta 一键回满槽（2.1~2.4）。
   建议：雷神可以做「雷矛阵」：身后悬浮若干雷矛，强化期内每次投掷和技能都有悬浮矛跟射。强化期用专属终结技主动结束，给下一轮开局加成。

8. **技能组按功能分工，冷却拉开量级**。
   依据（索恩，玩家实测冷却）：位移射击 10 秒；落点指定的范围高眩晕 30 秒；随弱体数增伤的单发重击 45 秒；按住持续射击并依次挂 5 种弱体 180 秒；自 buff 约 80~120 秒；全场一次的大招开战 180 秒后才能用（1.6）。
   建议：雷神的技能也按「一个保命位移、一个范围控场、一个单体爆发、一个持续压制 / 挂状态、一个长冷却大招」配，冷却分别落在约 10 / 30 / 45 / 120+ 秒几个量级，避免四个技能同质。

9. **让技能之间有顺序关系**。
   依据：先 Depravity 挂满弱体再 Clincher；Clincher 命中有概率重置 Depravity 冷却；奥义后下一个伤害技能强化并附带麻痹；奥义接二王可麻痹约 19 秒（1.6、1.7）。
   建议：雷神的「挂雷印 → 引爆」至少做一组；奥义后给一个只对下一个技能生效的强化，让玩家自己选拿它去打伤害还是打控制。

10. **奥义三段式，发动位置由系统选，不改敌人朝向**。
    依据：奥义 = 始动攻击 → cut-in → 演出；在以敌人为圆心的固定半径圆周上找可发动位置；把发动者传送到敌人正面以保持敌人朝向不变（4.5）。
    建议：雷神奥义也拆成这三段数据；远程角色的发动距离取圆周半径，不要把人拉到贴脸。

11. **高频的小演出只靠镜头，不做大过场；低频的奖励时间把资源锁满**。
    依据：Link Attack 不做大演出，用 4 个机位按当前镜头就近选、按敌人体型混合、近战 / 远程两套数据（4.7）。Link Time 里敌人慢动作、冷却缩到约四分之一、专属槽锁满，持续 8~15 秒，索恩可以无限放齐射、希耶提可以一直射剑雨（4.3、1.5、2.4）。
    建议：雷神的终结技和处决类动作用「就近机位 + 按体型调距离」的短镜头，时长控制在不打断输入的范围；觉醒或合击窗口里把雷印锁满，让玩家连放大齐射。

12. **投射物特效按「信息」来做，并遵守手感底线**。
    依据（特效）：硬边约 3 成、只留给发生源和核心；位置 / 方向 / 时机三个锚点，飞行物下方打地面点光、沿飞行方向拉伸部件、落点先给预兆；亮度做主从；连续命中的特效寿命要短；近镜头用亮度钳制而不是淡出；别人的余波和装饰粒子优先削（5.1）。
    依据（手感）：任何攻击可被闪避取消，闪避不断连段；连段第一击 12~27 帧命中；第一击踏步距离和击退距离全角色统一（4.1、4.2、5.3）。
    建议：雷矛 = 硬边的矛尖和落点核心 + 软边的电弧余波；每支矛飞行时在地面投一小块光；多段命中的电弧寿命压短。这和项目「不要大色块」的特效标杆方向一致。

---

## 7. 未查到清单

| 项目 | 状态 |
|---|---|
| 索恩奥义的官方中文名、倍率、段数、演出分镜文字描述 | 未查到。英文名 Asteroid Jaeger 只见于搜索摘要，原页没能打开 |
| 希耶提奥义的倍率、演出；英文名 Cien Mil Espadas 的原页复核 | 未查到 / 未复核 |
| 希耶提各技能的冷却秒数 | 未查到（只有七星约 6 分 20 秒后可用） |
| 索恩技能冷却的官方数值 | 未查到，文中全部是玩家秒表实测；Wheel of Death 两份实测冲突（10 秒对约 32 秒） |
| 多重锁定每支箭的倍率、箭数上限 | 未查到 |
| 希耶提追加攻击（飞剑）的数量与每级倍率 | 未查到 |
| 索恩、希耶提 Link Attack 的专属追加效果细节 | 索恩未查到；希耶提只知道大量回复两条槽 |
| 普攻各段的动作值（motion value）和帧数据 | 未查到。relink.gbf.wiki 只有技能倍率，没有普攻数据 |
| 命中停顿帧数、镜头震动参数、普通技能的镜头推拉规则 | 未查到 |
| 完美闪避 / 完美防御的判定帧 | 未查到 |
| 压暗背景衬托特效、粒子形状语言的官方说明 | 未查到 |
| GDC 讲演、Cygames 技术博客的 Relink 战斗或特效专文 | 没找到 |
| Depravity 防御下降是 10% 还是 30%、Merculight 是 30% 还是 40% | 来源互相矛盾，未能确认现行值 |

打不开的来源：Fextralife（连接失败）、GameFAQs（Cloudflare 人机验证，没有绕过）、Internet Archive（工具不支持）。

---

## 8. 来源列表

官方 / 一手

- 官网玩法页：https://relink.granbluefantasy.jp/en/gameplay
- CEDEC2026 战斗制作事例（幻灯片 100 页）：https://speakerdeck.com/cygames/cygames_202607_cedec2026_10
- 同上，4Gamer 报道：https://www.4gamer.net/games/982/G098219/20260728036/
- CEDEC2026 VFX 设计（幻灯片 125 页）：https://speakerdeck.com/cygames/cygames_202607_cedec2026_11
- 同上，CEDiL 页：https://cedil.cesa.or.jp/cedil_sessions/view/3355
- 同上，第三方听讲笔记：https://zenn.dev/kurie/articles/e90506f98cd5f9
- CGWORLD vol.309 特集第 3 回（动作篇）：https://cgworld.jp/article/202405-cgw309-relink03.html
- CEDEC2024 过场制作，4Gamer 报道：https://www.4gamer.net/games/609/G060981/20240827030/
- CEDEC2024 音效讲演摘要：https://cedil.cesa.or.jp/cedil_sessions/view/3016
- PlayStation Blog 开发访谈（2024-01-31）：https://blog.ja.playstation.com/2024/01/31/20240131-granblue/
- Fami 通双总监访谈（2023-08-23）：https://www.famitsu.com/news/202308/23313289.html
- GAME Watch 试玩与访谈：https://game.watch.impress.co.jp/docs/kikaku/1523799.html

攻略站 / wiki

- relink.gbf.wiki：https://relink.gbf.wiki/Tweyen ，https://relink.gbf.wiki/Tweyen/Skill_Data ，https://relink.gbf.wiki/Seofon ，https://relink.gbf.wiki/Seofon/Skill_Data
- Game8 英文：索恩 https://game8.co/games/Granblue-Fantasy-Relink/archives/607421 ，https://game8.co/games/Granblue-Fantasy-Relink/archives/606702 ；希耶提 https://game8.co/games/Granblue-Fantasy-Relink/archives/609343 ；Link Time https://game8.co/games/Granblue-Fantasy-Relink/archives/612020
- Game8 日文：索恩 https://game8.jp/gbf-relink/594793 ；希耶提 https://game8.jp/gbf-relink/594850 ；全角色技能与被动 https://game8.jp/gbf-relink/587450
- アルテマ：索恩 https://altema.jp/grablurelink/chara28 ；希耶提 https://altema.jp/grablurelink/chara27 ；拉卡姆 https://altema.jp/grablurelink/chara6 ；伊欧 https://altema.jp/grablurelink/chara7 ；欧根 https://altema.jp/grablurelink/chara15
- アルテマ系统页：https://altema.jp/grablurelink/linktime ，https://altema.jp/grablurelink/linkattack ，https://altema.jp/grablurelink/stungauge ，https://altema.jp/grablurelink/chainburst ，https://altema.jp/grablurelink/ougi ，https://altema.jp/grablurelink/break ，https://altema.jp/grablurelink/kaihi ，https://altema.jp/grablurelink/guard ，https://altema.jp/grablurelink/rockon ，https://altema.jp/grablurelink/osusumesettei
- ゲームライン：索恩 https://gameline.jp/grablu-relink/playable/tweyen/ ；希耶提 https://gameline.jp/grablu-relink/playable/sefon/
- al-gest 冷却一览：https://al-gest.com/gbf-relink/gbf-relink-cooldown/
- relink.martyw.dev（转述 Game8）：https://relink.martyw.dev/characters/tweyen/ ，https://relink.martyw.dev/characters/seofon/

玩家攻略 / 实测

- 游民星空：连段与魔眼数值 https://www.gamersky.com/handbook/202404/1739132.shtml ；强度与技能冷却 https://www.gamersky.com/handbook/202404/1738939.shtml ；操作技巧 https://www.gamersky.com/handbook/202405/1740526.shtml ；Ver2.0 玩法 https://www.gamersky.com/handbook/202608/2187773.shtml
- 巴哈姆特达人专栏：https://home.gamer.com.tw/artwork.php?sn=5929050
- ameblo 技能实测：https://ameblo.jp/hetarerimuru/entry-12852504608.html
- note 技能评价：https://note.com/firm_lupine699/n/n6077f2e620b3
- 全角色使用笔记：https://rhbiyori.hatenadiary.jp/entry/2026/03/10/000000
- Steam 讨论（奥义 cut-in 与镜头）：https://steamcommunity.com/app/881020/discussions/0/4208119778370444605
