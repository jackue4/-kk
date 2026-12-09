# -*- coding: utf-8 -*-
"""美术需求清单：一份数据 → 网页（给美术看，带现状截图）+ 仓库里的 md（多一节程序接入点，给以后换图用）。
用法：python -I gen_brief.py <页面目录> <md 路径>"""
import html, sys

PAGE, MD = sys.argv[1], sys.argv[2]

# 每组：key, 优先级, 标题（写结论）, 现状图, 现状说明, 规格（列表）, 条目 [(文件名, 名字, 画什么)], 程序接入点
G = []

touch_common = [
    ("guard.png", "御", "护体格挡：举臂 / 护盾挡在身前，按住一直挡"),
    ("dash.png", "闪", "瞬身冲刺：一道残影往前闪"),
    ("fly.png", "飞（遁）", "起飞 / 遁光；低境界点一下是跳。画「往上腾起的人形或遁光」"),
    ("awaken.png", "觉", "觉醒：槽满了才亮，按下进入觉醒形态。要最醒目的一颗"),
    ("weapon_fist.png", "武器 · 拳", "拳头（鎏金拳套感）。放在「攻」键中间、「换」键、长按出的武器轮盘里"),
    ("weapon_sword.png", "武器 · 剑", "悬浮的长刀 / 剑（主角肩后那把时空裂隙刀）"),
    ("weapon_fajue.png", "武器 · 法诀", "掐诀的手 + 一道符光 / 风火轮"),
]
fist = [
    ("fist_e.png", "崩山", "沉身蓄势，一拳崩出去，冲到对手身前把人轰飞"),
    ("fist_z.png", "连环", "贴身八连拳，最后双掌推飞"),
    ("fist_q.png", "靠山", "侧身一肩撞过去，护体挡不住"),
    ("fist_r.png", "震岳", "双拳砸地，身周一圈震波把人掀上天"),
    ("fist_e_aw.png", "碎星（觉醒）", "一拳打穿面前 26 米，地上犁出一道沟。觉醒版通体鎏金"),
    ("fist_z_aw.png", "千臂（觉醒）", "原地十拳，千臂幻影打一大片"),
    ("fist_q_aw.png", "撞山（觉醒）", "18 米一肩撞穿，连身边的一起轰飞"),
    ("fist_r_aw.png", "镇世（觉醒终结）", "天上一只山一样的拳印砸下来，砸出大坑"),
]
sword = [
    ("sword_e.png", "飞光", "挥剑放出刀光，可连按三下：横 → 逆 → 纵"),
    ("sword_z.png", "听风", "收剑听风的架势，被近身就闪到背后反斩"),
    ("sword_q.png", "裂空", "隔空一挑，对手脚下凭空裂开三道斩痕"),
    ("sword_r.png", "落英", "绕着对手五次闪身斩，最后五道剑痕齐爆"),
    ("sword_e_aw.png", "赤霄（觉醒）", "赤红刀光六连，贯穿一路上的人。觉醒版剑光转赤"),
    ("sword_z_aw.png", "剑域（觉醒）", "身周一圈招架剑域，来犯者一律反斩"),
    ("sword_q_aw.png", "天裂（觉醒）", "更大范围裂开五道斩痕"),
    ("sword_r_aw.png", "一线天（觉醒终结）", "横抹一剑，18 米宽的赤红刀光飞出 70 米"),
]
G.append(dict(
    key="touch", pri="P0", title="触屏按钮：23 个图标，现在每颗按钮只写一个字",
    img="now_touch.jpg", now="右下角这一簇就是手机上的操作键：白底彩边圆钮 + 一个汉字。字认起来慢，也最显得粗糙。",
    spec=["256×256 透明 PNG，<b>只画图标本体</b>：不要圆底、外圈、冷却遮罩（按钮底、冷却扫圈、按下回弹程序来画）",
          "主体放在正中 200×200 以内；缩到 48 像素也要一眼认出",
          "按钮底是白的，图标用深色描边 + 饱和色，别用纯白",
          "拳系用鎏金 / 琥珀，剑系用青蓝，<b>觉醒版换色</b>（拳 → 更亮的金，剑 → 赤红），和普通版一眼分开",
          "「果」键（传承）用传承自己的图标，不用新画"],
    groups=[("通用 + 武器（7）", touch_common), ("拳的四招 + 觉醒（8）", fist), ("剑的四招 + 觉醒（8）", sword)],
    path="assets/ui/touch/",
    hook=["scripts/touch_controls.gd 的 _draw_btn（BtnView）：有图画图、没图退回字；字表在 heroes/def_zhenyue.gd / def_canghong.gd 的 touch / touch_awake",
          "武器图同时给 _draw 武器轮盘和「换」键；桌面技能格（hud.gd）也可共用"],
))

spells = [("sword.png", "飞剑", "法术本体：一柄飞剑（快、准、省）"),
          ("ice.png", "玄冰锥", "法术本体：一枚玄冰锥（重、慢、带寒意）")]
xinfa = [
    ("chain.png", "连环", "通用 · 一轮里每放一发，后面的伤害越来越高"),
    ("charge.png", "蓄势", "通用 · 歇手两息后第一发伤害 ×2.5"),
    ("echo.png", "回响", "通用 · 一轮最后一发再放一遍"),
    ("pure.png", "返璞", "通用 · 修饰不重样时全部增强"),
    ("third.png", "三才剑意", "剑系 · 每第三道飞剑必成碎冰之势"),
    ("sun.png", "贯日", "剑系 · 穿云每穿一个目标伤害更高"),
    ("flow.png", "周流", "剑系 · 回旋每接住一次伤害叠加"),
    ("cold.png", "寒髓", "冰系 · 玄冰锥多叠一层寒意"),
    ("frost.png", "冰魄", "冰系 · 冻住的目标受法术伤害更高"),
    ("heart.png", "剑心", "冰系 · 碎冰之后目标马上能再冻"),
    ("surge.png", "灵涌", "灵力系 · 灵力满时伤害高、见底时出手快"),
    ("hollow.png", "空明", "灵力系 · 空着的诀位越多越省灵力"),
]
canpu = [
    ("wanjian.png", "万剑归宗", "身后拼成剑伞，齐发追魂"),
    ("tianjian.png", "天剑", "天门里落下一柄擎天巨剑"),
    ("jianlun.png", "回风剑轮", "巨剑抡成一面剑轮，去回连斩"),
    ("zhoutian.png", "周天剑阵", "六剑绕身护体，散阵时齐射"),
    ("bingyu.png", "玄冰狱", "落地成狱，阵里的敌人当场冻住"),
    ("shenzhen.png", "冰魄神针", "五枚冰针一线穿空"),
    ("jiuxiao.png", "九霄冰陨", "九枚玄冰接连砸下"),
    ("hebi.png", "剑冰合璧", "剑裹玄冰同出，中者即冻即碎"),
]
G.append(dict(
    key="fajue", pri="P0", title="法诀：22 张，和你给的修饰图标摆在一起画风不统一",
    img="now_fajue.jpg", now="上面三排是程序画的（方牌 / 六角印 / 卷轴 + 一个字），最下一排是你之前给的修饰图标。它们在法诀页、掉落、功法卡上挨着出现。",
    spec=["1024×1024 透明 PNG，<b>照修饰图标同一套画风</b>（金 + 奶白 + 青玉的立体器物，见文末风格参考）",
          "法术：画法术本体（飞剑 / 冰锥），是诀链的主角，可以比修饰更大气",
          "心法：要和修饰（器物）一眼区分开，建议做成「印 / 徽 / 符」一类；按系分色：通用金、剑系紫、冰系青、灵力系翠",
          "神通残谱：一卷残缺的古卷 + 卷上透出这门神通的画面（剑伞、巨剑、冰狱…）",
          "图里不写字（名字界面另写）"],
    groups=[("法术（2）", spells), ("心法（12）", xinfa), ("神通残谱（8）", canpu)],
    path="assets/fajue/drops/",
    hook=["直接覆盖同名文件即可：fj_world.tex / fj_page._token 读这里；裁透明边 → 补方 → 256，.import 开多级渐远（同 12-03 修饰那批）",
          "fj_card.gd 有「占位图上压一个字」的逻辑，换图后同名就自动不压"],
))

realms = ["炼气", "筑基", "结丹", "元婴", "化神", "炼虚", "合体", "大乘"]
rg = [("realm_%d.png" % (i + 1), r + "期", "第 %d 档" % (i + 1) + ("：最朴素" if i == 0 else "：最华丽" if i == 7 else "")) for i, r in enumerate(realms)]
G.append(dict(
    key="realm", pri="P0", title="境界徽章：8 枚，现在是圆里一个字",
    img="now_realm_badge.jpg", img2="now_realm_chips.jpg",
    now="境界页的大徽章（上）和八档小签（下）都是程序画的紫圆 + 一个字。左上角玩家牌、突破定阶转轮里也用。",
    spec=["512×512 透明 PNG，风格参考你给的主城入口徽章（漫画徽章、粗描边、高饱和）",
          "一档比一档华丽：颜色、层数、光芒逐档升级，八枚排在一起要看得出高低",
          "可以带一个大字（炼 / 筑 / 丹 / 婴 / 神 / 虚 / 合 / 乘），不要写全名和英文（界面另写）",
          "最小会缩到 40 像素（境界条小签），轮廓要清楚"],
    groups=[("境界（8）", rg)],
    path="assets/ui/realm/",
    hook=["scripts/ex/meta_rank.gd（大徽章 _draw_ring 一带 + 八档小签）、左上玩家牌的境界签、scripts/break_reel.gd 定阶转轮"],
))

G.append(dict(
    key="brand", pri="P0", title="游戏图标和启动页：现在还是 Godot 默认的",
    img="now_web.jpg", now="手机浏览器标签 / 加到桌面的图标（左）和网页启动页（右）都还是 Godot 引擎的默认图。",
    spec=["<b>先定游戏名</b>（工程里叫「修仙3C测试」，宣传片片名还是占位「修仙」）",
          "App 图标：1024×1024，<b>不透明</b>、方形铺满（手机会自己切圆角），主体离边 10% 以上",
          "Logo：透明 PNG，约 1600×700，放在启动页和载入页正中；同时告诉我启动页底色",
          "缩到 32 像素（浏览器标签）还认得出"],
    groups=[("品牌（2）", [("app_icon.png", "App 图标", "网页图标 / 加到桌面的图标 / 浏览器标签图标都从它缩"),
                          ("logo.png", "游戏 Logo", "启动页 + 载入页用，透明底")])],
    path="assets/ui/app/",
    hook=["project.godot 加 config/icon + application/boot_splash/image / bg_color；export_presets.cfg 的 html/export_icon 已开；scripts/load_veil.gd 载入页可放 Logo"],
))

G.append(dict(
    key="coin", pri="P1", title="货币和战力：2 个，到处都在用",
    img="now_coin.jpg", now="右上角的灵石（黄色小方块）和战力（闪电）是程序画的扁平小图，挨着精致的物品图很单薄。坊市价签、出售、备战战力、境界页都用。",
    spec=["256×256 透明 PNG，常用尺寸 28–40 像素，要压得住",
          "灵石：一小堆 / 一块发光的灵石；战力：一道带气势的闪电或拳印，和灵石不同色"],
    groups=[("数值（2）", [("lingshi.png", "灵石", "唯一货币，价签、余额、出售都用"),
                          ("power.png", "战力", "备战页大数字旁、境界页")])],
    path="assets/ui/currency/",
    hook=["VKIcons 的 \"lingshi\" / \"power\" 调用点：vivid/meta_pages_kit.gd 236/256、vk_meta.gd 306、ex/meta_prep.gd 373、ex/meta_rank.gd 154/170"],
))

G.append(dict(
    key="shop", pri="P1", title="坊市分类和备战空槽：10 个小图标",
    img="now_shop_nav.jpg", img2="now_prep_slots.jpg",
    now="坊市左边的分类（上）是程序画的小圆标；备战页的空格子（下）只写了「法宝 / 破境 / 符箓」几个字。",
    spec=["256×256 透明 PNG",
          "分类图标显示约 40 像素，彩色",
          "空槽剪影：单色、简单，程序会染成淡色放在空格子里（像「这里放什么」的水印）"],
    groups=[("坊市分类（6）", [("shop/tool.png", "符箓", "一张符"), ("shop/gear.png", "法宝", "一件法宝（剑 / 鼎）"),
                               ("shop/key.png", "破境丹", "一颗破境丹"), ("shop/alchemy.png", "丹房", "丹炉 + 火"),
                               ("shop/ring.png", "储物戒", "一枚戒指"), ("shop/sell.png", "出售", "灵石 + 往外推的手 / 秤")]),
            ("备战空槽剪影（4）", [("slot/gear.png", "法宝槽", "法宝剪影"), ("slot/break.png", "破境丹槽", "丹药剪影"),
                                 ("slot/tool.png", "符箓槽", "符纸剪影"), ("slot/seal.png", "本命传承印槽", "圆形印章剪影")])],
    path="assets/ui/",
    hook=["ex/meta_shop.gd 的 CATS（第三列现在是 VKIcons 名）；ex/meta_prep.gd 空格子的占位字 + 本命印槽 InhSeal"],
))

inh = ["化龙", "金刚佛掌", "雷神宙斯", "熔岩崩拳", "白枭驭风", "白幽遁形", "沧海明珠", "赤棘血池", "飞花遁影", "飞瀑凝霜", "红线同心",
       "金芒破邪", "枯木回春印", "离火葫芦", "琉璃护体", "流霞缚仙绫", "落英回风", "踏云步", "天罗银丝", "天羽剑诀", "旋风破罡",
       "玄铁奔雷拳", "虚空摄石", "引魂铃", "幽瘴噬魂", "镇岳山印", "朱砂霹雳弹", "逐影飞星", "紫电双斩"]
demo = [("化龙", "龙息 / 龙爪 / 神龙摆尾 / 召龙", "焚天 / 裂空爪 / 龙卷 / 神龙降世"),
        ("金刚佛掌", "佛光掌 / 金刚伏魔 / 不动明王 / 金刚法相", "伏魔印 / 伏魔金刚 / 金钟罩 / 如来神掌"),
        ("雷神宙斯", "掣电·引雷 / 神速·雷光步 / 雷返·埃癸斯 / 雷霆万钧", "万钧·天罚 / 千雷·瞬狱 / 天穹·雷返 / 神王裁决"),
        ("熔岩崩拳", "熔岩崩拳 / 地脉崩 / 熔遁 / 火山崩", "熔岩流星 / 熔河决 / 地涌巨拳 / 火山降世")]
G.append(dict(
    key="inherit", pri="P2", title="传承技能键：可玩的 29 枚 × 8 = 232 个，建议先做 4 枚示范",
    img=None, now="吃下传承后四颗技能键换成这枚传承的招式，现在同样是一个字（上面截图里的「龙」就是化龙）。量大，等触屏按钮那批定了画风再做。",
    spec=["规格同触屏按钮（256 透明、只画图标本体、觉醒版换色）",
          "先做 4 枚示范（32 个）：" + "、".join(d[0] for d in demo),
          "其余 25 枚：" + "、".join(inh[4:])],
    groups=[("示范 4 枚（每枚 4 招 + 觉醒 4 招）", [("inherit/<传承 id>_e.png 等", d[0], "普通：" + d[1] + "｜觉醒：" + d[2]) for d in demo])],
    path="assets/ui/touch/",
    hook=["各传承 kit 的 touch_text(i) 给字；按传承 id + 槽位找图，没图退回字"],
))

NOT_NEEDED = ["主城七颗入口（已换成你给的漫画徽章）", "法诀的 23 张修饰图标（你 12-03 给的那批）", "传承卡面、传承图标、启灵 / 图鉴",
              "物品图标（法宝、丹药、符箓、灵材都已有图）",
              "返回 / 关闭 / 勾 / 锁 / 箭头这类通用小图标（程序画，任意缩放都清楚）"]
STYLE_POS = "「超能学院」：异世界来的觉醒者聚在一所学院里，用各自的异能格斗。画面要像一本<b>明亮的热血少年漫画</b>，配上现在这套二游界面（晴空、高饱和、粗墨线、斜切色块、速度感）。境界、法诀、丹药、符箓这些修仙词只是异能体系的名字，造型往<b>现代异能 / 学院徽章 / 能量光效</b>靠，不走古风水墨。"
STYLE_KEYS = ["明亮", "热血", "异能光效", "学院徽章感", "漫画分格的冲击力"]
STYLE = [
    ("线条", "统一用深墨色描边（#14182B），外轮廓粗、内线细（约 2 : 1）；线要干净利落。不要素描线、毛笔飞白、纯黑虚边"),
    ("色彩", "底色明亮、高饱和。主色板：樱粉 #FF3D8B、电光蓝 #2F6BFF、荧光黄绿 #B9E82A、天青 #3CC8FF、明黄 #FFD23F，加墨色和白。每张图一个主色 + 一个撞色点缀；不要灰暗、发脏、写实的棕褐"),
    ("光影", "赛璐璐式 2–3 阶硬边阴影，光从左上来；一侧硬边高光。发光用实心色块 + 白芯，不要大片半透明的雾和柔光"),
    ("质感", "立体但干净，像有厚度的徽章 / 亚克力牌：表面一道釉光高光、底下一点厚度。不要写实金属噪点、做旧划痕、颗粒、细碎描金花纹"),
    ("造型", "剪影优先：缩到 48 像素先看轮廓认不认得出。动势要足：斜切、速度线、冲击星芒、夸张透视"),
    ("异能颜色记号", "每类能力固定一个颜色，全游戏通用：拳 / 体修 = 金琥珀，剑 = 青蓝，冰 = 冰青，雷 = 电紫 + 白，火 / 熔岩 = 赤橙，灵力 = 翠绿；觉醒版 = 同色更亮更饱和，剑转赤红、拳转亮金"),
    ("人物", "游戏里的角色是 Q 版粗壮方块人（3D），图标里出现人或手时按这个比例：大头、短手、厚实，不画写实比例"),
    ("文字", "图里不写字（主城徽章那种自带字签的除外）；要英文字签时用粗斜体无衬线，和界面一致"),
]
STYLE_APPLY = [
    ("图标（按钮 / 法诀 / 货币 / 分类）", "一个主体 + 粗描边 + 2 阶阴影 + 一点能量特效，透明底，不加圆底"),
    ("徽章（境界 / 主城入口）", "学院徽章、段位牌的感觉：盾 / 圆 / 星形外框，按档升级材质、层数和光芒"),
    ("Logo / App 图标", "漫画标题字 + 异能光效，可以带主角剪影；要像一部热血漫画的封面"),
]
STYLE_NO = ["古风水墨、宣纸做旧、印章朱砂", "写实 3D 渲染、照片质感", "低饱和莫兰迪色、灰蒙蒙", "黑底大面积霓虹、赛博朋克", "模糊发光糊成一片", "每张图各画各的光源和描边粗细"]
# 设计稿参考（12-09 用户补的三张，来自小红书的公开分享，只借画法、不照抄内容）
REFS = [
    ("ref_trial.jpg", "角色试用页：最接近我们要的整体感觉",
     ["明亮的天蓝 / 樱粉 / 荧光黄绿撞色，底下是虚化的城市，和我们的晴空界面同一个调子",
      "立绘背后一大片漫画爆炸星形 + 网点 + 涂鸦字（ERROR）托住人物：徽章、Logo、启动页的冲击感照这个",
      "左侧页签 = 墨色斜切块 + 图标 + 中英双行字；选中的那条换成黄粉渐变块。图标都是「白色图形 + 墨色描边 + 一点彩色」，触屏按钮、坊市分类照这个简洁度",
      "「开始试用」主按钮：斜切黄绿大块 + 墨边 + 圆形箭头，最醒目的那颗（觉醒键）照这个分量"]),
    ("ref_gift.jpg", "签到奖励页：先看黑白稿，再看上色稿",
     ["上面是只有灰度的稿子，下面是上色版：先保证黑白时剪影、层次就清楚，再上色。交图前把你的图转成灰度看一眼",
      "六边形 / 斜切外框 + 粗墨边 + 一层白描边，奖励物从框里探出来：境界徽章、货币、空槽的外框照这个做法",
      "每格一个高饱和底色（蓝 / 黄 / 橙 / 粉），当前那格最大、有闪电和速度线；领过的打大勾",
      "网点、闪电、星芒都是实心色块，没有半透明光雾"]),
    ("ref_mood.jpg", "情绪板：漫画拟声字、网点、高饱和海报",
     ["BOOM / POW 这类漫画拟声字 + 分格 + 网点，是我们打击感和特效字（游戏里已经有 BUMP!）的来源",
      "大块纯色底 + 粗字标题 + 斜切构图的运动海报，Logo 和 App 图标往这个方向走",
      "只取明亮的那半边：右上那种整片黑底霓虹不要（见「不要」第 4 条）"]),
]
STYLE_CHECK = ["放进游戏截图里，和界面摆在一起不跳", "缩到 48 像素还认得出", "和同组的图、文末参考图排成一排，描边粗细、光源、饱和度一致"]

RULES = ["PNG（App 图标以外一律透明底），sRGB；原图给大，裁边、缩放、压缩我来做",
         "按下面的文件名命名，打一个 zip 给我；文件名对上我就能直接换，不用一张张认",
         "手机横屏为主：常用尺寸 40–60 像素，缩小后轮廓要清楚、别靠细节",
         "图里不写字（主城徽章那种本身带字签的除外），名字界面另写",
         "画风统一按上面「整体美术风格」一节，每组另有细则"]

def esc(s):
    return html.escape(s, quote=True)

def count(g):
    return sum(len(x[1]) for x in g["groups"])

TOTAL = {p: sum(count(g) for g in G if g["pri"] == p) for p in ("P0", "P1", "P2")}
TOTAL["P2"] = 232
LABEL = {"P0": "先做", "P1": "接着做", "P2": "以后成批做"}
COL = {"P0": "var(--pink)", "P1": "var(--blue)", "P2": "var(--mute)"}

# ---------- 网页 ----------
tally = []
for g in G:
    n = 232 if g["key"] == "inherit" else count(g)
    shown = 32 if g["key"] == "inherit" else n
    cells = "".join('<i class="c %s%s"></i>' % (g["pri"].lower(), " ghost" if g["key"] == "inherit" and i >= 32 else "") for i in range(shown))
    more = '<span class="more">+200 以后</span>' if g["key"] == "inherit" else ""
    tally.append('<div class="trow"><a class="tname" href="#%s">%s</a><span class="tn">%d</span><div class="cells">%s%s</div></div>'
                 % (g["key"], esc(g["title"].split("：")[0]), n, cells, more))

secs = []
for g in G:
    rows = []
    for gname, items in g["groups"]:
        rows.append('<tr class="gh"><td colspan="3">%s</td></tr>' % esc(gname))
        for f, n, d in items:
            rows.append('<tr><td class="fn"><code>%s</code></td><td class="nm">%s</td><td>%s</td></tr>' % (esc(f), esc(n), esc(d)))
    pics = ""
    if g.get("img"):
        pics = '<figure><img src="%s" alt="现在的样子：%s" loading="lazy">' % (g["img"], esc(g["title"].split("：")[0]))
        if g.get("img2"):
            pics += '<img src="%s" alt="" loading="lazy">' % g["img2"]
        pics += '<figcaption>现在的样子</figcaption></figure>'
    spec = "".join("<li>%s</li>" % s for s in g["spec"])
    secs.append('''<section class="band g" id="%s"><div class="wrap">
<div class="gt"><span class="pri %s">%s · %s</span><h2>%s</h2></div>
<div class="gb%s">%s<div class="side"><p class="now">%s</p><ul class="spec">%s</ul><p class="path">放到 <code>%s</code></p></div></div>
<div class="scroll"><table class="stack"><thead><tr><th>文件名</th><th>名字</th><th>画什么</th></tr></thead><tbody>%s</tbody></table></div>
</div></section>''' % (g["key"], g["pri"].lower(), g["pri"], LABEL[g["pri"]], esc(g["title"]), "" if pics else " nopic", pics,
                         esc(g["now"]), spec, esc(g["path"]), "".join(rows)))

nav = '<a href="#style">整体风格</a><a href="#refs">设计稿参考</a>' + "".join('<a href="#%s">%s</a>' % (g["key"], esc(g["title"].split("：")[0])) for g in G) + '<a href="#ref">风格参考</a>'

page = '''<!DOCTYPE html>
<html lang="zh-CN"><head><meta charset="utf-8">
<title>修仙游戏美术需求清单</title>
<meta name="claude:search" content="一份给美术的图片需求清单：列出游戏里还在用程序画的占位图标、每张要画什么、尺寸格式和交付文件名，配现状截图和风格参考。像外包制作单 / 美术需求单，按先做、接着做、以后做分组。">
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+SC:wght@400;700;900&display=swap" rel="stylesheet">
<style>
/* VOICE 工作单：给美术照着画，先给总数和规矩，再逐组列
   IDEA 游戏外包的「美术制作单」：每张图一个格子，交付时一格格勾掉
   PICTURE 顶部一排排小方格 = 每一张要画的图，按组排、按优先级上色，以后做的那批是虚格
   COLOUR 白底 + 墨色字，游戏里的粉（先做）/ 蓝（接着做）/ 黄绿点缀，夜间换深墨底
   TYPE Noto Sans SC 900 标题 + 400 正文
   LAYOUT 标题和规矩在上、方格图满宽；每组左图右说明、下面一张表；手机上全部竖排 */
:root{color-scheme:light dark;--bg:light-dark(#ffffff,#11131c);--ink:light-dark(#14182b,#eef0f6);--sub:light-dark(#4a5068,#aab0c4);--line:light-dark(#e3e6ee,#2a2e3d);--tile:light-dark(#f3f5f9,#1a1d29);--pink:#ff3d8b;--blue:#2f6bff;--lime:#b9e82a;--mute:light-dark(#c9cede,#3a3f52)}
:root[data-theme=light]{color-scheme:light}:root[data-theme=dark]{color-scheme:dark}
*{box-sizing:border-box;min-width:0}
html{scroll-padding-top:64px}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.6 "Noto Sans SC","PingFang SC","Microsoft YaHei",sans-serif;overflow-x:clip}
.band{padding:clamp(24px,4vw,52px) max(5vw,16px)}
.wrap{max-width:1180px;margin:0 auto}
h1{font-weight:900;font-size:clamp(30px,4.6vw,48px);line-height:1.08;letter-spacing:-.02em;margin:0 0 12px;text-wrap:balance}
h2{font-weight:900;font-size:clamp(21px,2.6vw,28px);line-height:1.2;margin:6px 0 0;text-wrap:balance}
.lead{font-size:17px;color:var(--sub);max-width:62ch;margin:0}
.lead b{color:var(--ink)}
.top{display:grid;grid-template-columns:minmax(0,1.25fr) minmax(0,1fr);gap:clamp(20px,4vw,48px);align-items:start;margin-top:22px}
.sum{display:flex;gap:10px;flex-wrap:wrap;margin:18px 0 0}
.chip{display:flex;align-items:baseline;gap:8px;padding:8px 14px;border-radius:14px;background:var(--tile)}
.chip b{font-size:26px;font-weight:900;font-variant-numeric:tabular-nums}
.chip.p0 b{color:var(--pink)}.chip.p1 b{color:var(--blue)}
.ask{border-radius:18px;background:var(--ink);color:var(--bg);padding:18px 20px}
.ask h3{margin:0 0 8px;font-size:18px;font-weight:900}
.ask ol{margin:0;padding-left:1.3em}.ask li{margin:6px 0}
.ask em{font-style:normal;color:var(--lime)}
.tally{margin-top:26px;display:grid;gap:10px}
.trow{display:grid;grid-template-columns:9.5em 2.6em minmax(0,1fr);gap:10px;align-items:center}
.tname{color:var(--ink);text-decoration:none;font-weight:700;font-size:15px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tname:hover{color:var(--pink)}
.tn{font-weight:900;text-align:right;font-variant-numeric:tabular-nums}
.cells{display:flex;flex-wrap:wrap;gap:4px;align-items:center}
.c{width:16px;height:16px;border-radius:5px;display:block}
.c.p0{background:var(--pink)}.c.p1{background:var(--blue)}.c.p2{background:var(--lime)}
.c.ghost{background:transparent;box-shadow:inset 0 0 0 1.5px var(--mute)}
.more{font-size:13px;color:var(--sub);margin-left:4px;white-space:nowrap}
.style{background:var(--ink);color:var(--bg)}
.style h2{color:var(--bg)}.style h3{margin:0 0 8px;font-size:17px;font-weight:900;color:var(--lime)}
.style .pos{font-size:17px;max-width:72ch;margin:12px 0}.style .pos b{color:var(--lime)}
.keys{display:flex;flex-wrap:wrap;gap:8px;margin:0 0 18px}.keys span{background:var(--pink);color:#fff;font-weight:700;padding:4px 12px;border-radius:999px;font-size:14px}
.style table{color:var(--bg)}.style th{color:color-mix(in srgb,var(--bg) 70%,transparent);border-bottom-color:var(--bg)}.style td{border-bottom-color:color-mix(in srgb,var(--bg) 18%,transparent)}.style td:first-child{font-weight:900;white-space:nowrap;color:var(--lime)}
.cols{display:grid;grid-template-columns:repeat(auto-fit,minmax(16em,1fr));gap:24px;margin-top:22px}.cols ul{margin:0;padding-left:1.2em}.cols li{margin:0 0 6px}
.rules{background:var(--tile)}
.rules ul{margin:10px 0 0;padding-left:1.2em;columns:2 320px;column-gap:40px}
.rules li{margin:0 0 8px;break-inside:avoid}
.nav{position:sticky;top:0;z-index:5;background:color-mix(in srgb,var(--bg) 92%,transparent);backdrop-filter:blur(8px);border-bottom:1px solid var(--line);padding:10px max(5vw,16px);display:flex;gap:6px;overflow-x:auto}
.nav a{flex:none;color:var(--ink);text-decoration:none;font-size:14px;padding:6px 12px;border-radius:999px;background:var(--tile);white-space:nowrap}
.nav a:hover{background:var(--pink);color:#fff}
.g+.g{border-top:1px solid var(--line)}
.pri{display:inline-block;font-size:13px;font-weight:700;padding:3px 10px;border-radius:999px;color:#fff}
.pri.p0{background:var(--pink)}.pri.p1{background:var(--blue)}.pri.p2{background:var(--mute);color:var(--ink)}
.gb{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.1fr);gap:clamp(16px,3vw,36px);margin:18px 0 20px;align-items:start}
.gb.nopic{grid-template-columns:minmax(0,1fr)}
figure{margin:0;display:grid;gap:8px}
figure img{width:100%;height:auto;border-radius:14px;display:block;box-shadow:0 0 0 1px var(--line)}
figcaption{font-size:13px;color:var(--sub)}
.now{margin:0 0 10px;font-size:16px}
.spec{margin:0;padding-left:1.2em}.spec li{margin:0 0 7px}
.path{margin:12px 0 0;font-size:14px;color:var(--sub)}
code{font-family:ui-monospace,Consolas,monospace;font-size:13.5px;overflow-wrap:anywhere}
.scroll{overflow-x:auto}
table{width:100%;border-collapse:collapse;font-size:15px}
th{text-align:left;font-size:13px;color:var(--sub);font-weight:700;padding:8px 10px;border-bottom:2px solid var(--ink)}
td{padding:8px 10px;border-bottom:1px solid var(--line);vertical-align:top}
td.fn{white-space:nowrap}td.nm{font-weight:700;white-space:nowrap}
tr.gh td{background:var(--tile);font-weight:900;font-size:14px;border-bottom:0}
.rf{display:grid;grid-template-columns:minmax(0,1.25fr) minmax(0,1fr);gap:clamp(16px,3vw,36px);align-items:start;margin:22px 0 0}.rf+.rf{border-top:1px solid var(--line);padding-top:22px}.rf h3{margin:0 0 8px;font-size:18px;font-weight:900}.rf ul{margin:0;padding-left:1.2em}.rf li{margin:0 0 7px}
.ref img{max-width:100%;border-radius:14px;box-shadow:0 0 0 1px var(--line)}
.no{margin:10px 0 0;padding-left:1.2em}.no li{margin:0 0 6px}
.foot{font-size:14px;color:var(--sub)}
@media(max-width:860px){.top,.gb,.rf{grid-template-columns:minmax(0,1fr)}}
@media(max-width:600px){.trow{grid-template-columns:7.5em 2.2em minmax(0,1fr)}.c{width:12px;height:12px;border-radius:4px}table{font-size:14px}.stack thead{display:none}.stack tr{display:grid;padding-block:8px;border-bottom:1px solid var(--line)}.stack td{display:block;border:0;padding:2px 4px}.stack td.fn{white-space:normal}tr.gh td{padding:8px}}
</style></head><body>
<header class="band"><div class="wrap">
<h1>美术需求清单：还有 @@p0p1@@ 张图要画，其中 @@p0@@ 张先做</h1>
<p class="lead">界面换成晴空漫画风之后，下面这些地方还是<b>程序画的占位</b>（一个字、几何小图标、引擎默认图）。按文件名交给我，我直接替换上线。</p>
<div class="top">
<div><div class="sum"><span class="chip p0"><b>@@p0@@</b>先做</span><span class="chip p1"><b>@@p1@@</b>接着做</span><span class="chip"><b>232</b>以后成批做（先 32 张示范）</span></div>
<div class="tally">@@tally@@</div></div>
<div class="ask"><h3>开画前要你先定的两件事</h3><ol>
<li><em>游戏名</em>：App 图标和 Logo 要用。工程里叫「修仙3C测试」，宣传片片名还是占位「修仙」。</li>
<li><em>触屏按钮怎么交</em>：我建议美术<b>只画图标本体</b>，圆底、彩边、冷却扫圈、按下回弹我用程序画，这样冷却和觉醒变色都不用另出图。要整颗按钮出图也行，但每颗要多出普通 / 冷却 / 禁用三态。</li>
</ol></div>
</div></div></header>
<nav class="nav" aria-label="分组">@@nav@@</nav>
<section class="band style" id="style"><div class="wrap">
<h2>整体美术风格：二次元异能学院漫画</h2>
<p class="pos">@@spos@@</p>
<p class="keys">@@skeys@@</p>
<div class="scroll"><table class="stack"><thead><tr><th>方面</th><th>要求</th></tr></thead><tbody>@@srows@@</tbody></table></div>
<div class="cols"><div><h3>各类图怎么落地</h3><ul>@@sapply@@</ul></div><div><h3>不要</h3><ul>@@sno@@</ul></div><div><h3>交图前自检</h3><ul>@@scheck@@</ul></div></div>
</div></section>
<section class="band g" id="refs"><div class="wrap">
<h2>设计稿参考：画面照这三张的感觉走</h2>
<p class="now">都是网上公开的设计稿，<b>只借画法和气质</b>（配色、外框、冲击感、图标简洁度），不照抄里面的角色、文字和内容。</p>
@@refs@@
</div></section>
<section class="band rules"><div class="wrap"><h2>交付规矩（所有图通用）</h2><ul>@@rules@@</ul></div></section>
@@secs@@
<section class="band g" id="ref"><div class="wrap">
<h2>风格参考：照这两套画（都要落在上面的整体风格里）</h2>
<p class="now">左三张是你给的主城入口徽章（境界徽章、货币、坊市分类照它）；右三张是你给的法诀修饰图标（法术、心法、神通残谱照它）。触屏按钮取两者之间：漫画的粗描边 + 立体感，但要更简洁，48 像素能认。</p>
<p class="ref"><img src="style_ref.jpg" alt="风格参考：主城入口徽章三张和法诀修饰图标三张" loading="lazy"></p>
<h2 style="margin-top:28px">这些不用画</h2>
<ul class="no">@@no@@</ul>
<p class="foot">截图来自 12-08 的游戏本机 / 手机档自检画面。</p>
</div></section>
<script>{new MutationObserver(()=>{for(const c of document.querySelectorAll('.stack td:not([data-l])')){let i=0,p=c;while(p=p.previousElementSibling)i+=p.colSpan;c.dataset.l=c.closest('table').rows[0].cells[i]?.textContent||''}}).observe(document,{childList:true,subtree:true})}</script>
</body></html>
'''
_refs = "".join('<div class="rf"><figure><img src="%s" alt="设计稿参考：%s" loading="lazy"></figure><div><h3>%s</h3><ul>%s</ul></div></div>' % (f, esc(t), esc(t), "".join("<li>%s</li>" % esc(x) for x in pts)) for f, t, pts in REFS)
_vals = dict(refs=_refs, spos=STYLE_POS, skeys="".join("<span>%s</span>" % esc(k) for k in STYLE_KEYS), srows="".join("<tr><td>%s</td><td>%s</td></tr>" % (esc(a), esc(b)) for a, b in STYLE), sapply="".join("<li><b>%s</b>：%s</li>" % (esc(a), esc(b)) for a, b in STYLE_APPLY), sno="".join("<li>%s</li>" % esc(x) for x in STYLE_NO), scheck="".join("<li>%s</li>" % esc(x) for x in STYLE_CHECK), p0=TOTAL["P0"], p1=TOTAL["P1"], p0p1=TOTAL["P0"] + TOTAL["P1"], tally="".join(tally), nav=nav,
           rules="".join("<li>%s</li>" % r for r in RULES), secs="\n".join(secs), no="".join("<li>%s</li>" % esc(n) for n in NOT_NEEDED))
for _k, _v in _vals.items():
    page = page.replace('@@%s@@' % _k, str(_v))
open(PAGE + "/index.html", "w", encoding="utf-8", newline="\n").write(page)

# ---------- 仓库里的 md（多一节程序接入点）----------
L = ["# 美术需求清单（2026-12-08）", "",
     "用户原话：「你觉得现在还有哪些资源，需要生成图片才可以，你列给我，我让美术做图片，然后你替换」。",
     "给美术看的网页版带现状截图（claude.ai 页面，见本次会话）；这里是同一份内容 + 程序这边换图时的接入点。", "",
     "先做 %d 张 · 接着做 %d 张 · 以后成批 232 张（先 32 张示范）。要用户先定：游戏名；触屏按钮是「只画图标」（我建议）还是整颗按钮。" % (TOTAL["P0"], TOTAL["P1"]), "",
     "## 整体美术风格：二次元异能学院漫画", "", STYLE_POS.replace("<b>", "").replace("</b>", ""), "", "关键词：" + " / ".join(STYLE_KEYS), ""]
L += ["- **%s**：%s" % (a, b) for a, b in STYLE] + ["", "各类图怎么落地：", ""] + ["- %s：%s" % (a, b) for a, b in STYLE_APPLY]
L += ["", "### 设计稿参考（12-09 用户补，图在 page/ref_*.jpg；只借画法和气质，不照抄内容）", ""]
for f, t, pts in REFS:
    L += ["**%s**（`page/%s`）" % (t, f), ""] + ["- " + x for x in pts] + [""]
L += ["", "不要：" + "；".join(STYLE_NO), "", "交图前自检：" + "；".join(STYLE_CHECK), "", "## 交付规矩", ""]
L += ["- " + r.replace("<b>", "").replace("</b>", "") for r in RULES] + [""]
for g in G:
    L += ["## %s %s" % (g["pri"], g["title"]), "", "现状：" + g["now"], "", "放到 `%s`" % g["path"], ""]
    L += ["- " + s.replace("<b>", "").replace("</b>", "") for s in g["spec"]] + [""]
    for gname, items in g["groups"]:
        L += ["**%s**" % gname, "", "| 文件名 | 名字 | 画什么 |", "|---|---|---|"]
        L += ["| `%s` | %s | %s |" % (f, n, d) for f, n, d in items] + [""]
    L += ["程序接入点：", ""] + ["- " + h for h in g["hook"]] + [""]
L += ["## 不用画", ""] + ["- " + n for n in NOT_NEEDED] + [""]
open(MD, "w", encoding="utf-8", newline="\n").write("\n".join(L))
print("P0", TOTAL["P0"], "P1", TOTAL["P1"])
