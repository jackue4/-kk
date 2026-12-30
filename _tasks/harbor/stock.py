"""Build all Shibuya site prop models and a single 1024² image, offline.
python -B _tasks/harbor/stock.py
"""
from math import cos, sin, tau
from pathlib import Path
from stock_art import stock_atlas, ART
from stock_mesh import Parts

IVORY='#fff9e4'
STEEL='#b7c9ce'
ALLOY='#728c9a'
RUBBER='#283948'
BLUE='#173649'
MINT='#58d6bd'
GOLD='#e6ae54'
RED='#e85132'
SEA='#168889'


def trash():
    m=Parts('trash',.17,.53)
    # Tapered 240 L bin with rubber wheels, hinge and grab rail.
    for sign in (-1,1):
        def wheel(a,b):
            return (sign*a,.114,-.282),(sign*b,.114,-.282)
        m.bar(*wheel(.273,.37),.113,RUBBER,12)
        m.bar(*wheel(.37,.376),.066,ALLOY,10,start=False)
        m.bar(*wheel(.376,.386),.034,STEEL,8,start=False)
    m.box((0,.10,.224),(.512,.146,.188),RUBBER,.016)
    m.box((0,.498,.005),(.675,.86,.667),'#2d8b80',.039)
    m.box((0,.787,.003),(.699,.078,.689),'#29796e',.014)
    m.box((0,.894,.008),(.726,.104,.726),'#166059',.018)
    m.box((0,.963,.023),(.764,.066,.751),MINT,.026)
    for x in (-.264,.264):
        m.box((x,.477,.345),(.032,.606,.035),'#247565')
        m.box((x,.975,-.308),(.062,.079,.225),SEA)
        m.box((x,.994,.023),(.074,.033,.543),'#4eb497')
    m.bar((-.38,1.,-.408),(.38,1.,-.408),.027,ALLOY)
    m.box((0,.99,.37),(.249,.042,.107),'#94e8c7')
    m.decal((0,.52,.34),(.395,.401),4)
    for side,k in [('+x',1),('-x',-1)]:
        m.decal((.339*k,.52,0),(.25,.26),4,side)
        m.decal((.339*k,.28,.045),(.32,.05),13,side)
    return m


def crate():
    m=Parts('crate',.015,.71)
    m.box((0,.5,0),(.94,.98,.94),'#fcf4e1',.013,tile=2)
    for x in (-.448,.448):
        for z in (-.438,.438):
            m.box((x,.5,z),(.104,1.,.104),'#dbaf7c',tile=0,omit=('+y','-y'))
    for y in (.053,.947):
        m.box((0,y,0),(1.,.106,.982),'#eba863',tile=0)
        for k,side in [(-1,'-z'),(1,'+z')]:
            m.decal((0,y,k*.492),(.987,.063),2,side)
    for x in (-.31,.31):
        for j in (-1,1):
            m.box((x,.5,j*.477),(.055,.795,.017),ALLOY)
            for y in (.055,.945):
                m.box((x,y,.495*j),(.057,.083,.008),STEEL)
        m.box((x,.995,0),(.055,.01,.971),STEEL)
    m.decal((.032,.514,.471),(.397,.338),5)
    m.decal((-.471,.68,-.085),(.25,.21),5,'-x')
    m.decal((0,.992,-.07),(.387,.317),5,'+y')
    return m


def fridge():
    m=Parts('fridge',.14,.37)
    m.box((0,.07,0),(.838,.137,.779),RUBBER,.022)
    m.box((0,.972,-.026),(.897,1.79,.786),IVORY,.05)
    m.box((0,1.012,.375),(.865,1.663,.074),BLUE,.025)
    m.box((0,.562,.45),(.856,.719,.118),'#daeeeb',.032)
    m.box((0,1.394,.45),(.856,.897,.117),'#f8fbf7',.039)
    m.box((0,.952,.496),(.819,.057,.035),MINT)
    m.box((0,1.78,.498),(.822,.056,.032),SEA)
    m.decal((.085,1.364,.510),(.463,.477),7)
    m.decal((.074,.589,.510),(.419,.266),6)
    m.decal((0,.139,.37),(.762,.066),3)
    m.decal((0,.757,-.421),(.677,.684),3,'-z')
    for side,j in (('+x',1),('-x',-1)):
        m.decal((j*.45,1.405,.082),(.323,.342),7,side)
        m.decal((j*.45,.318,-.124),(.398,.206),3,side)
    for y in (.638,1.289):
        m.box((-.31,y,.512),(.098,.411,.055),BLUE,.018)
        for k in (-1,1):
            m.box((-.31,y+.154*k,.55),(.055,.054,.124),ALLOY)
            m.box((.425,y+.169*k,.383),(.035,.115,.158),ALLOY)
        m.bar((-.31,y-.178,.607),(-.31,y+.178,.607),.032,STEEL)
    return m


def medkit():
    m=Parts('medkit',.09,.41)
    m.box((0,.298,0),(.86,.513,.374),SEA,.049)
    m.box((0,.312,0),(.881,.054,.396),RUBBER,.012)
    m.box((0,.461,0),(.883,.248,.409),IVORY,.043)
    for s in (-1,1):
        x=.324*s
        m.box((x,.039,0),(.114,.078,.309),RUBBER)
        m.box((x,.353,.213),(.107,.164,.056),BLUE,.014)
        m.box((x,.356,.243),(.071,.066,.027),GOLD)
        m.box((x,.29,-.205),(.126,.131,.061),RUBBER)
        m.box((s*.16,.652,0),(.043,.18,.074),ALLOY)
        m.box((s*.16,.585,0),(.097,.03,.103),BLUE)
        m.decal((s*.443,.462,0),(.194,.124),8,'+x' if s==1 else '-x')
    m.box((0,.733,0),(.397,.063,.083),RUBBER,.015)
    m.decal((0,.461,.206),(.428,.158),8)
    m.decal((0,.461,-.206),(.42,.161),8,'-z')
    return m


def safe(big=False):
    m=Parts('safe_big' if big else 'safe',.37,.37)
    body,band,details=('#24455a','#366778',GOLD) if big else ('#485e6b','#799399',STEEL)
    m.box((0,.073,-.032),(.92,.145,.862),RUBBER,.03)
    m.box((0,.657,-.017),(1.,1.158,.9),body,.043,tile=1)
    m.box((0,.655,.431),(.922,1.058,.078),RUBBER,.028)
    m.box((0,.659,.487),(.867,1.014,.112),band,.032)
    m.box((0,.66,.54),(.728,.87,.026),body,.011)
    for s in (-1,1):
        x=.45*s
        m.box((x,.658,.444),(.04,1.068,.044),details)
        m.box((-.409,.653+s*.348,.531),(.119,.168,.065),RUBBER)
        m.bar((-.458,.544+s*.348,.539),(-.458,.762+s*.348,.539),.052,details,10)
        side='+x' if s==1 else '-x'
        m.decal((s*.502,.81,-.006),(.237,.178),15,side)
        if big:
            for z in (-.28,.271):
                m.box((s*.5,.654,z),(.056,1.113,.077),ALLOY)
                m.box((0,1.233,z),(1.,.038,.077),ALLOY)
    for y in (.13,1.185):
        m.box((0,y,.443),(.879,.04,.044),details)
    if big:
        m.decal((-.068,.68,.554),(.562,.562),10)
        m.decal((.252,.962,.554),(.145,.153),9)
        m.bar((-.068,.68,.55),(-.068,.68,.679),.09,details,16,start=False)
        # Three solid hand spokes with a continuous ring.
        def hand(angle,r=.216):
            return (-.068+r*cos(angle),.68+r*sin(angle),.65)
        for i in range(18):
            m.bar(hand(i*tau/18),hand((i+1)*tau/18),.022,details,5,False,False)
            if i%6==0:m.bar(hand(0,0),hand(i*tau/18),.018,STEEL,5,False,False)
        m.bar((-.068,.68,.677),(-.068,.68,.70),.071,ALLOY,12,start=False)
    else:
        m.box((-.1,.74,.573),(.353,.341,.061),RUBBER,.021)
        m.decal((-.1,.74,.605),(.292,.282),9)
        m.decal((-.122,.382,.555),(.265,.136),15)
        for y in (.503,.822):
            m.box((.226,y,.593),(.067,.077,.112),ALLOY)
        m.bar((.226,.47,.631),(.226,.865,.631),.034,details)
    return m


def pc():
    m=Parts('pc',.17,.38)
    # Portable inventory station. The screen faces the same axis as the safe.
    m.box((0,.067,0),(.93,.128,.719),'#4d6778',.031)
    m.box((0,.167,0),(.956,.145,.751),'#d5ddcf',.029)
    m.box((0,.24,-.029),(.999,.058,.764),BLUE,.016)
    m.box((0,.47,-.201),(.149,.429,.161),ALLOY,.02)
    m.box((0,.684,-.198),(.899,.579,.152),'#273851',.042)
    m.decal((0,.701,-.12),(.787,.469),11)
    m.decal((0,.701,-.277),(.628,.24),3,'-z')
    m.box((0,.284,.157),(.67,.034,.229),STEEL)
    m.decal((0,.304,.157),(.652,.208),14,'+y')
    m.box((.399,.282,.154),(.083,.051,.143),RUBBER,.016)
    m.decal((-.228,.168,.377),(.317,.059),3)
    m.box((.122,.166,.378),(.258,.024,.016),RUBBER)
    m.box((.355,.165,.379),(.07,.061,.018),MINT)
    for j in range(3):
        m.box((.215+j*.051,.429,-.119),(.027,.009,.013),MINT if j==2 else STEEL)
    return m


def cone():
    m=Parts('cone',.025,.52)
    m.box((0,.053,0),(.569,.1,.569),RUBBER,.025)
    m.box((0,.109,0),(.501,.065,.501),RED,.021)
    r=.212
    y=.136
    for top,k in [(.338,RED),(.462,IVORY),(.573,RED),(.681,IVORY),(.826,RED)]:
        dest=.212-(top-.136)*.211
        m.bar((0,y,0),(0,top,0),r,k,12,False,False,dest/r)
        r,y=dest,top
    m.bar((0,.826,0),(0,.849,0),r+.004,RED,12,start=False)
    m.bar((0,.849,0),(0,.85,0),r-.013,RUBBER,12,start=False)
    return m


def cargo():
    m=Parts('cargo',.28,.4)
    m.box((0,.415,0),(1.761,.684,.943),BLUE,.066)
    m.box((0,.808,0),(1.792,.222,.962),'#287587',.053)
    m.box((0,.948,0),(1.54,.089,.847),ALLOY,.026)
    for s in (-1,1):
        side='+z' if s==1 else '-z'
        end='+x' if s==1 else '-x'
        m.box((0,.437,s*.476),(1.55,.491,.061),'#438591',.028)
        m.box((0,.452,s*.511),(.683,.446,.071),STEEL,.028)
        m.decal((0,.452,s*.549),(.603,.369),12,side)
        m.decal((0,.812,s*.482),(.593,.06),13,side)
        m.decal((s*.882,.425,0),(.436,.247),3,end)
        m.box((s*.898,.535,0),(.047,.164,.367),RUBBER)
        m.box((s*.933,.551,0),(.067,.067,.264),ALLOY)
        x=s*.666
        m.box((x,.066,0),(.393,.128,1.),RUBBER,.03)
        m.box((x,.977,0),(.197,.088,.989),GOLD,.027)
        for j in (-1,1):
            m.box((x,.502,j*.50),(.184,.872,.093),GOLD,.03)
            m.box((x,.707,j*.551),(.247,.198,.081),BLUE,.02)
            m.box((x,.706,j*.596),(.179,.081,.042),MINT,omit=('-z' if j==1 else '+z',))
            m.box((s*.841,.414,j*.426),(.129,.756,.183),ALLOY)
    m.decal((0,.994,0),(.652,.599),12,'+y')
    return m


def build():
    atlas=stock_atlas(ART/'textures/hb_stock.png')
    meshes=[trash(),crate(),fridge(),medkit(),safe(),safe(True),pc(),cargo(),cone()]
    totals=[m.save(ART/'models') for m in meshes]
    assert len(set(m.name for m in meshes))==9 and max(totals)<1100
    print('9 single-surface props',sum(totals),'tri',atlas.size)


if __name__=='__main__':
    build()
