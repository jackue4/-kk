from pathlib import Path
from html import escape

out = Path(__file__).parent
parts = ['<svg xmlns="http://www.w3.org/2000/svg" width="2860" height="2710" viewBox="0 0 2860 2710">']
ink='#203746'; muted='#59707c'; teal='#137d79'; blue='#3266af'; violet='#7551aa'; gold='#ad7523'; red='#b75a50'

def el(s): parts.append(s)
def text(x,y,s,size=27,color=ink,weight='normal',anchor='start'):
    el(f'<text x="{x}" y="{y}" font-family="Noto Sans SC" font-size="{size}" font-weight="{weight}" fill="{color}" text-anchor="{anchor}">{escape(s)}</text>')
def lines(x,y,ss,size=27,color=ink,gap=42):
    for i,s in enumerate(ss): text(x,y+i*gap,s,size,color)
def rect(x,y,w,h,fill='#f3f7f7',stroke='none',r=20):
    el(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" stroke="{stroke}" stroke-width="2"/>')
def line(x1,y1,x2,y2,color='#a7b8bd',w=3,dash=None):
    el(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{w}"'+(f' stroke-dasharray="{dash}"' if dash else '')+'/>')
def arrow(points,color=teal,w=3):
    el(f'<polyline points="{" ".join(f"{x},{y}" for x,y in points)}" fill="none" stroke="{color}" stroke-width="{w}" stroke-linejoin="round"/>')
    x,y=points[-1]; a,b=points[-2]; dx=x-a;dy=y-b
    if abs(dx)>abs(dy): pts=[(x,y),(x-12 if dx>0 else x+12,y-7),(x-12 if dx>0 else x+12,y+7)]
    else: pts=[(x,y),(x-7,y-12 if dy>0 else y+12),(x+7,y-12 if dy>0 else y+12)]
    el(f'<polygon points="{" ".join(f"{p},{q}" for p,q in pts)}" fill="{color}"/>')
def section(x,y,num,title,col,w=880):
    el(f'<circle cx="{x+22}" cy="{y-12}" r="22" fill="{col}"/>');text(x+22,y-2,num,24,'white','bold','middle')
    text(x+60,y,title,36,col,'bold');line(x,y+24,x+w,y+24,col,2)
def tag(x,y,s,col=teal,bg='#e5f3ef',w=220):
    rect(x,y,w,48,bg,r=24);text(x+w/2,y+33,s,24,col,'bold','middle')
def node(x,y,w,title,desc,col=teal,bg='#edf6f3'):
    rect(x,y,w,105,bg,col,22);text(x+w/2,y+42,title,31,col,'bold','middle');text(x+w/2,y+80,desc,23,muted,'normal','middle')

text(24,62,'修仙 · 玩法全景',58,ink,'bold')
text(24,112,'沿原脑图补全：飞行探索 → 战斗搜集 → 风险撤离 → 永久成长',30,muted)
tag(2305,20,'当前实现',teal,w=200);tag(2525,20,'原图规划',gold,'#fbf0db',w=200)
text(2305,107,'2026.11.27 · 以当前源码核对',25,muted)

# Main loop: readable before diving into any system.
section(24,185,'◎','核心循环：把一趟历练变成下一次突破',teal,2800)
xs=[24,484,944,1404]
for x,title,desc in zip(xs,['主城整备','选择星球','历练探索','搜集战利品'],['选英雄 · 法宝 · 丹符 · 储物戒','升空飞行 → 空间跳跃','神识探查 · 搜点 · 怪物与首领','心得 · 丹药 · 法宝 · 传承材料']): node(x,245,390,title,desc)
for x in xs[:-1]: arrow([(x+390,297),(x+450,297)])
arrow([(1794,297),(1860,297)])
el('<polygon points="1995,228 2130,297 1995,366 1860,297" fill="#e4f0ed" stroke="#137d79" stroke-width="3"/>')
text(1995,291,'继续深入？',29,teal,'bold','middle');text(1995,327,'收益 × 风险',23,muted,'normal','middle')
arrow([(1995,228),(1995,205),(1139,205),(1139,245)])
text(1705,194,'继续冒险',23,teal)
arrow([(2130,297),(2200,297)])
node(2200,245,590,'寻找可用撤离点','完成读条 · 每人历练限时 20 分钟',teal)
node(24,425,590,'主城养成与突破','服丹／打坐 · 炼丹／坊市 · 传承／灵田',blue,'#edf2fb')
node(684,425,800,'成功结算','背包入仓 · 心得转修为 · 法宝与传承收益带回',teal)
node(1584,425,1206,'失败结算','丢失普通背包、佩戴法宝、本局心得；储物戒和已存修为保留',red,'#fcf0ec')
arrow([(2495,350),(2495,389),(1084,389),(1084,425)])
text(2080,375,'准备撤离',23,teal)
text(2420,381,'撤离成功',23,teal)
arrow([(1599,350),(1599,399),(2187,399),(2187,425)],red)
text(1618,391,'陨落／困死',23,red)
arrow([(684,477),(614,477)],blue)
arrow([(319,425),(319,388),(219,388),(219,350)],blue)
arrow([(2187,530),(2187,575),(319,575),(319,530)],blue)
text(874,566,'失败仍保留传承熟练；传承材料／碎片按规则保留部分',25,muted)

# Three pillar systems, connected by consistent headings rather than a wall of boxes.
section(24,665,'1','境界修炼与突破',blue)
section(984,665,'2','星球、探索与战斗',teal)
section(1944,665,'3','上古传承：第二条成长线',violet)

realms=['炼气','筑基','结丹','元婴','化神','炼虚','合体','大乘']
for i,s in enumerate(realms):
    x=24+(i%4)*220;y=710+(i//4)*88
    tag(x,y,s,blue,'#edf2fb',185)
    if i%4!=3: arrow([(x+185,y+24),(x+215,y+24)],blue,2)
arrow([(776,758),(776,786),(116,786),(116,798)],blue,2)
text(24,930,'修为来源',30,blue,'bold')
lines(24,977,['服用本境修为丹 → 直接增长并保存','主城打坐／离线闭关 → 积累修为','历练杀怪 → 攒心得 → 成功撤离才转修为'],27)
rect(24,1100,880,184,'#edf2fb',r=18)
text(48,1141,'到瓶颈 + 对应破境丹 + 布阵灵石',29,blue,'bold')
arrow([(460,1162),(460,1198)],blue)
text(460,1234,'抵挡雷劫 → 成功突破',31,blue,'bold','middle')
text(48,1268,'主城或历练中可渡劫；完美抵挡有修为奖励',25,muted)
lines(24,1335,['成功：消耗破境丹、升境界、结转溢出修为','失败：扣部分修为，丹保留，布阵灵石不退','成长反馈：战力、遁速、神识、星球和灵田','大乘后继续成长；闭关不自动突破，溢出修为有限结转'],27,gap=44)

# Planet orbits as a compact map, native editable circles and text.
for y,label,desc,c in [(735,'木兰草原','炼气可达 · 五区域开放世界',teal),(835,'沙海古墟','结丹可达 · 同套修仙历练',gold),(935,'天工秘所','元婴可达 · 同套修仙历练',violet),(1035,'试剑台','化神可达 · 原大厅战斗演练',blue)]:
    el(f'<circle cx="1020" cy="{y+15}" r="26" fill="{c}"/>')
    el(f'<ellipse cx="1020" cy="{y+15}" rx="42" ry="11" fill="none" stroke="{c}" stroke-width="2"/>')
    text(1085,y+7,label,30,c,'bold');text(1085,y+47,desc,26,muted)
line(1020,1080,1020,1098,teal,2)
text(984,1150,'木兰大世界 · 随区域深入提高风险与收益',29,teal,'bold')
lines(984,1197,['草原 → 黄枫谷 → 血色禁地 → 云梦山 → 坠魔谷','炼气／筑基 → 结丹 → 元婴 → 化神 → 炼虚以上','神识：被动探明 + 主动扫描搜点、敌人与撤离点'],26,gap=43)
text(984,1350,'撤离选择',30,teal,'bold')
lines(984,1397,['古传送阵／灵石阵／镇守阵／裂隙／破界符','传送阵按房间时间轮换；裂隙周期开放','三位主修：镇岳体修／苍鸿剑修／霜华冰修','主修自带四技能，觉醒看觉醒槽；数值随境界'],27,gap=44)

tag(1944,714,'48 枚图鉴',violet,'#f0eaf8',240)
tag(2204,714,'当前仅化龙可战斗',violet,'#f0eaf8',560)
steps=[('获取','历练得兽骨、灵晶、古魂与同阶碎片'),('启灵／炼化','抽取或碎片定向合成；同阶五份融合高一阶'),('装配与使用','成功激活消耗一份，临时替换四个技能'),('熟练与觉醒','使用中杀怪得熟练；重复获取觉醒技能槽')]
for i,(title,desc) in enumerate(steps):
    y=815+i*135
    el(f'<circle cx="1969" cy="{y-10}" r="23" fill="{violet}"/>');text(1969,y,str(i+1),24,'white','bold','middle')
    if i<3: line(1969,y+17,1969,y+100,'#c7b2dd',3)
    text(2019,y,title,31,violet,'bold');text(2019,y+45,desc,25,ink)
text(1944,1390,'化龙：基础 15 秒 → 结束后虚弱 → 冷却恢复',29,violet,'bold')
lines(1944,1440,['熟练 Lv1／3／6／10 解锁四招，最高 Lv30','重复获取：增加份数，并依序觉醒一个技能槽','经验全保留；失败时材料／碎片保留约一半'],27,gap=44)

# Resource economy and optional activities.
section(24,1645,'4','资源、法宝与灵田闭环',gold,1370)
section(1484,1645,'5','切磋、联机与战斗体验',blue,1340)
node(24,1705,390,'历练搜集／灵田收获','丹药 · 法宝 · 灵草灵果 · 灵材',gold,'#fbf4e7')
arrow([(414,1757),(474,1757)],gold)
node(474,1705,390,'储物与选择','服用 · 佩戴 · 炼丹 · 出售',gold,'#fbf4e7')
arrow([(864,1757),(924,1757)],gold)
node(924,1705,470,'投入下一次成长','修为 · 法宝被动 · 补给 · 渡劫',gold,'#fbf4e7')
lines(24,1870,['法宝最多三件：攻／守／识／养被动；储物戒用于保住珍贵物品','坊市买补给、卖资源、扩储物戒；灵草灵果 + 灵石可炼修为丹','破境碎片合破境丹；低阶丹可买，高阶资源靠历练与合成'],27,gap=44)
text(24,2040,'灵田：选种 → 播种 → 真实时间生长 → 收获入仓',30,gold,'bold')
text(24,2089,'六块田，每块 4×4 格；随境界解锁，下线继续生长',27,muted)

text(1484,1748,'上擂台 → 最多等真人 10 秒 → 开始切磋',31,blue,'bold')
text(1484,1795,'未匹配到真人 → 同境界、同等级 AI 陪练',28,ink)
lines(1484,1865,['对决最长 90 秒，按气血／超时／出界判胜负','气血点数与伤害封顶，控制修为差距带来的碾压','真人联机为局域网能力；网页版擂台使用 AI','连段／派生／闪避／护体／追击／技能／觉醒','神识、御空与境界表现，让探索与战斗随成长变化'],27,gap=44)

# Explicit planning: preserve the user's ideas without claiming they shipped.
section(24,2220,'◇','规划保留：沿用原图方向，以下尚未接入当前完整流程',gold,2800)
rect(24,2270,2800,225,'#fbf3e4','#dcc18e',20)
text(54,2316,'角色与能力',29,gold,'bold');text(970,2316,'资源与社交',29,gold,'bold');text(1900,2316,'解锁与扩展',29,gold,'bold')
lines(54,2363,['属性丹／灵宠、坐骑与增益','传承换槽后继承原属性','其余 47 枚传承战斗技能'],27,gap=43)
lines(970,2363,['付费或货币解锁角色（当前免费切换）','任务货币抽果／活动碎片觉醒／玩家交易','传承专属觉醒副本'],27,gap=43)
lines(1900,2363,['境界绑定传承阶位／元婴两条命','炼气一技→筑基二技→结丹四技的阶段门槛','实验秘境尚未接入默认主流程'],27,gap=43)
text(24,2558,'状态说明：当前实现依据本地源码核对；未在本次进行运行、真机或联机验收。',25,muted)
text(24,2634,'↓ 原始设计与后续规划',39,gold,'bold')
text(24,2680,'保留原生节点与原图素材；含已落地内容，具体规则以本页上方「当前实现」为准。',27,muted)

parts.append('</svg>')
(out/'diagram.svg').write_text('\n'.join(parts),encoding='utf-8')
print(out/'diagram.svg')
