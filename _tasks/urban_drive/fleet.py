"""SCN-06 • Shibuya traffic. Units are metres. +Z is the nose, +Y is up.
Body silhouettes, glass coordinates and livery panels use the local street axes.
"""
from dataclasses import dataclass
from math import cos, sin, pi
import numpy as np


@dataclass(frozen=True)
class Shape:
    tail: float
    nose: float
    width: float         # half width without mirrors
    belt: float
    top: float
    rear: float          # rear axle
    front: float
    tire: float
    sill: tuple          # cabin base in z
    roof: tuple          # cabin crown in z
    taper: float         # half width ratio at roof
    pillars: tuple       # mullions in cabin space
    spokes: int          # rim design


SHAPES = {
    #                  tail   nose   width belt  top    axle rear/front   R     sill / roof                taper   pillars   rim
    'c_kei':   Shape(-1.705, 1.71, .751, .97, 1.60, -1.10, 1.08, .295, (-1.53, 1.15), (-1.39, .61), .89, (.43,), 4),
    'c_sedan': Shape(-2.215, 2.18, .875, .95, 1.46, -1.33, 1.36, .332, (-1.64, 1.09), (-.94, .34), .80, (.47,), 5),
    'c_taxi':  Shape(-2.215, 2.18, .875, .96, 1.48, -1.35, 1.36, .331, (-1.70, 1.17), (-1.18, .46), .84, (.42,), 6),
    'c_van':   Shape(-2.275, 2.21, .874, 1.07, 1.92, -1.44, 1.47, .34, (-2.10, 1.82), (-2.02, 1.26), .92, (.29, .64), 6),
    'c_lorry': Shape(-2.685, 2.44, .924, 1.13, 2.02, -1.64, 1.65, .40, (.84, 2.27), (.88, 1.97), .92, (), 6),
    'c_bus':   Shape(-4.245, 4.25, 1.14, 1.26, 2.95, -2.53, 2.72, .48, (-4.07, 4.08), (-4.01, 3.94), .97, (.11,.23,.35,.47,.59,.71,.83), 8),
    'c_gt':    Shape(-2.29, 2.37, .931, .885, 1.24, -1.40, 1.48, .354, (-1.94, .96), (-.88, .12), .78, (.38,), 5),
    'c_race':  Shape(-2.25, 2.47, .982, .90, 1.30, -1.44, 1.59, .374, (-1.80, 1.04), (-.89, .19), .79, (.37,), 6),
    'c_tune':  Shape(-2.11, 2.17, .894, .96, 1.52, -1.36, 1.36, .337, (-1.94, 1.04), (-1.66, .32), .86, (.23,.56), 5),
    'r_super': Shape(-2.35, 2.35, 1.01, .88, 1.20, -1.39, 1.50, .363, (-1.88, 1.37), (-.65, .32), .75, (), 5),
    'r_jeep':  Shape(-2.10, 2.10, .966, 1.14, 1.92, -1.33, 1.38, .417, (-1.92, 1.01), (-1.81, .61), .92, (.32,.62), 8),
    'r_cat':   Shape(-1.85, 1.85, .865, .946, 1.40, -1.13, 1.15, .319, (-1.57, .88), (-.76, .23), .82, (.39,), 4),
}

# UV2.x = role. UV, UV2.y store RGB, wheel coordinates and count, or panel UV and print id.
DECAL, WINDOW, TAIL = -8, -9, -10
OPTIC = 15  # 15..18 front, 19..22 rear
COACH = -3.75  # coloured clearcoat on taxis and buses, no instance tint
LORRY, LINE, ROUTE, CAB, TAXI, VENTILATOR, BEAM, PLATE, SMALL_PLATE, GREEN_PLATE, CARGO, CLIMATE, LENS, GRILLE, BUS = range(15)
PAINT, FIXED, GLASS, RIM, ALLOY = -3, -4, -5, -6, -7
INK = '111927'
RUBBER = '1c2230'
VENT = '263347'
CHROME = 'dcebf4'
ICE = 'f3fbff'
GOLD = 'ffc15b'
TEAL = '178588'


def color(hex_color):
    return np.array(tuple(bytes.fromhex(hex_color))) / 255.0 if isinstance(hex_color, str) else np.array(hex_color)


class Vehicle:
    def __init__(self, name, lite):
        self.name, self.s, self.lite = name, SHAPES[name], lite
        self.sport = name in ('r_super', 'c_gt', 'c_race')
        self.tall = name in ('c_van', 'r_jeep', 'c_bus', 'c_lorry')
        self.paint = COACH if name in ('c_bus', 'c_taxi') else PAINT
        self.base = color({'c_taxi': '125d63', 'c_bus': '17898c'}.get(name, 'ffffff'))
        self.bottom = .15 if self.sport else (.285 if self.tall else .195)
        self.vertices, self.faces, self.ids = [], [], {}
        self.w = self.s.width
        self.body()
        self.cabin()
        self.lights()
        self.trim()
        self.coachwork()
        self.frame()

    def face(self, pts, normal, rgb, role=FIXED, emission=0, values=None, rim=None, design=None):
        """One convex panel. Godot takes clockwise triangles. Discard pole triangles."""
        p = np.array(pts, float)
        cross = np.cross(p[1] - p[0], p[-1] - p[0])
        reverse = cross @ normal > 0
        if reverse:
            cross *= -1
        n = np.rint(-cross / np.linalg.norm(cross) * 256) / 256
        rgb = color(rgb)
        ids = []
        for i, v in enumerate(p):
            c = np.clip(np.rint(rgb * (values[i] if values else 1) * 255), 0, 255) / 255
            if rim is not None:
                c = (*np.round(rim[i], 5), self.s.spokes)
            elif design is not None:
                c = (*np.round(design[1][i], 6), design[0])
            elif role==FIXED and emission>.2 and v[2]<0 and c[0]>.65 and c[1]<.32:
                # Brake lamps only. Exclude cabin trim and orange indicators.
                role=TAIL
            key = (*np.round(v, 3), *n, c[0], c[1], role, c[2], 1.0 - emission)
            if key not in self.ids:
                self.ids[key] = len(self.vertices)
                self.vertices.append(key)
            ids.append(self.ids[key])
        for i in range(1, len(ids)-1):
            self.faces.append((ids[0], ids[i+1], ids[i]) if reverse else (ids[0], ids[i], ids[i+1]))

    def graphic(self,pts,axis,kind,uv=None,emit=0,glass=False):
        if uv is None:uv=((0.,0.),(1.,0.),(1.,1.),(0.,1.))
        self.face(pts,axis,ICE,WINDOW if glass else DECAL,emit,design=(kind,uv))

    def print_end(self,d,cx,y,z,w,h,tile,light=0):
        self.graphic([(cx+d*w*i*.5,y+h*j*.5,z) for i,j in [(-1,1),(1,1),(1,-1),(-1,-1)]],
                     (0,0,d),tile,emit=light)

    def print_side(self,side,x,y,z,w,h,tile,light=0):
        self.graphic([(side*x,y+h*j*.5,z-side*w*i*.5) for i,j in [(-1,1),(1,1),(1,-1),(-1,-1)]],
                     (side,0,0),tile,emit=light)

    def box(self, center, size, rgb, role=FIXED, emission=0):
        for j in range(3):
            for side in (-1, 1):
                normal = np.eye(3)[j] * side
                pts = [np.array(center) + np.roll([side, u, v], j) * size * .5
                       for u,v in ((-1,-1), (1,-1), (1,1), (-1,1))]
                self.face(pts, normal, rgb, role, emission)

    def wheel(self, side, z):
        s, w, f = self.s, self.w, self.face
        r = s.tire
        n = 12 if self.lite else (18 if self.name=='r_cat' else 20)
        axis = (side, 0, 0)
        circle = [(cos(2*pi*i/n), sin(2*pi*i/n)) for i in range(n)]
        def ring(x, radius):
            return [(side*x, r+u*radius, z+v*radius) for u,v in circle]
        inside = w - min(r*.72, .255)
        core = ring(inside, r)
        tread = ring(w-.018, r)
        cap = ring(w+.005, r*.955) if not self.lite else tread
        f(cap, axis, ICE, RIM, rim=circle)
        if not self.lite:
            # Only the outer face needs the full polygon count.
            f(core[::4], (-side,0,0), INK)
        for i,(u,v) in enumerate(circle):
            j = (i+1)%n
            f([core[i], core[j], tread[j], tread[i]], (0,u,v), INK)
            if not self.lite:
                f([tread[i], tread[j], cap[j], cap[i]], axis, RUBBER, values=[1.34,1.34,.96,.96])

    def end_shape(self, d):
        # Front/rear: centre reach, outer fender station, half-width factor at the grille.
        s = self.s
        end = (s.nose if d>0 else s.tail) - d*.026
        # Long coupe noses, a short upright commercial grille and a softer
        # nose on the kei. The end rail is also the mould for the lamp lens.
        length,ratio={
            'c_kei':(.285,.686), 'c_sedan':(.388,.717), 'c_taxi':(.316,.783),
            'c_van':(.267,.775), 'c_bus':(.196,.854), 'c_lorry':(.172,.764),
            'c_race':(.481,.694), 'r_super':(.535,.651), 'c_gt':(.478,.661),
            'c_tune':(.329,.729), 'r_jeep':(.222,.806), 'r_cat':(.319,.733)
        }[self.name]
        if d<0:
            length=.21 if self.tall else (.317 if self.sport else .26)
            ratio=.814 if self.tall else (.746 if self.sport else .758)
        limit=s.front+s.tire+.075 if d>0 else s.rear-s.tire-.075
        corner=max(end-length,limit,s.sill[1]+.063) if d>0 else min(end+length,limit,s.sill[0]-.063)
        return end,corner,ratio

    def edge(self,d,t):
        """Quarter-round end plan and shoulder, continuous with the bonnet."""
        end,corner,ratio=self.end_shape(d)
        drop={
            'c_kei':.118,'c_sedan':.131,'c_taxi':.103,'c_van':.073,'c_lorry':.066,
            'c_bus':.048,'c_tune':.148,'r_jeep':.087,'c_gt':.20,'c_race':.189,
            'r_super':.219,'r_cat':.11
        }[self.name] if d>0 else (.039 if self.tall else .071)
        bell=sin(pi*.5*t)
        x=self.w*(ratio+(1.-ratio)*bell)
        z=end+(corner-end)*(.204*t+.796*(1.-cos(.5*pi*t)))
        y=self.s.belt-.076-drop*(1.-bell)
        return x,y,z

    def corner_steps(self):
        return [0,.4,1] if self.lite else [0,.19,.4,.69,1]

    def glass_boundary(self, d, u, v):
        # Convex windscreen and rear light, arched towards the roof seam.
        s = self.s
        i = int(d>0)
        depth = .055 if self.tall else (.196 if self.sport else .141)
        depth = min(depth,.75*abs(s.sill[i]-self.end_shape(d)[1]))
        z0 = s.sill[i] + d*depth*(1-u*u)
        z1 = s.roof[i] + d*depth*.47*(1-u*u)
        h0 = s.belt+.024*(1-u*u)
        h1 = s.top-.067+.035*(1-u*u)+self.flowing_roof(float(i))
        return (self.w*u*(.939*(1-v)+s.taper*v), h0*(1-v)+h1*v, z0*(1-v)+z1*v)

    def hood_cuts(self, d):
        # Stripe/inlet boundaries are part of the panels themselves. Share all
        # cuts with the windshield base, including on the lower resolution car.
        cuts = [0,.84,1] if self.lite else [0,.54,.84,1]
        if d==1 and self.name=='c_race':
            cuts.extend([.26,.39])
        if d==1 and self.name=='r_super':
            cuts.extend([.58,.765])
        return sorted(cuts)

    def side_sculpt(self, z, v):
        # Convex doors, recessed lower sill and a shoulder crease, between the axles.
        s = self.s
        a,b = s.rear+s.tire+.065,s.front-s.tire-.065
        t = min(1,max(0,(z-a)/(b-a)))
        strength = .083 if self.sport else .045
        delta = np.interp(v,[0,.19,.43,.81,1],[-.45,-1,-.60,.16,0])
        return strength*delta*(1-abs(2*t-1))

    def on_door(self,z,v):
        """Sample the pressed side panel using its exact drawing diagonal."""
        s=self.s
        lo,hi=s.rear+s.tire+.065,s.front-s.tire-.065
        m=(lo+hi)*.5
        if z<=lo or z>=hi:
            return 0.
        y=(0.,.19,.81,1.) if self.lite else (0.,.19,.43,.81,1.)
        y0,y1=next((i,j) for i,j in zip(y,y[1:]) if v<=j or j==1.)
        l,r=(lo,m) if z<m else (m,hi)
        a,b=(z-l)/(r-l),min(1.,max(0.,(v-y0)/(y1-y0)))
        a0,b0,a1,b1=self.side_sculpt(l,y0),self.side_sculpt(r,y0),self.side_sculpt(l,y1),self.side_sculpt(r,y1)
        return a0*(1.-max(a,b))+max(0.,a-b)*b0+max(0.,b-a)*a1+min(a,b)*b1

    def door_cut(self,side,z):
        # A continuous shut line, curving towards the rocker at both ends.
        top=self.s.belt-.076
        def edge(t,r):
            h=self.bottom+t*(top-self.bottom)
            x=z+r*.009+.061*max(0.,(.31-t)/.16)**2
            return (side*(self.w+self.on_door(x,t)+.008),h,x)
        rows=(.15,.19,.43,.81,.982)
        for a,b in zip(rows,rows[1:]):
            self.face([edge(a,0),edge(a,1),edge(b,1),edge(b,0)],(side,0,0),VENT)

    def bead(self,a,b,axis,material,rgb):
        """Two rails around the shoulders. Shared endpoints on all caps."""
        panel=self.face
        def arc(p,t):
            side_x,y,z=p
            return (side_x*(1.-.061*t+.015*sin(pi*t)),y+(.094 if side_x==0 else .076)*t+.011*sin(pi*t),z)
        if self.lite or self.name=='r_cat':
            panel([a,b,arc(b,1),arc(a,1)],axis,rgb,material,values=[.924,.924,1.,1.])
            return
        panel([a,b,arc(b,.46),arc(a,.46)],axis,rgb,material,values=[.924,.924,.993,.993])
        panel([arc(a,.46),arc(b,.46),arc(b,1),arc(a,1)],axis,rgb,material,values=[.993,.993,1,1])

    def frame(self):
        """Thin trim on the moulded front and rear bumpers, at the wheel recesses
        and on the roof. The joins follow the normals of the body panels.
        """
        if self.lite or self.name=='r_cat':
            return
        f,w,s=self.face,self.w,self.s
        for side in (-1,1):
            # Inscribed moulding over each tyre. Leave an air gap all round.
            for z in ([] if self.name=='c_bus' else [s.rear,s.front]):
                r=s.tire
                def p(t,x):
                    radius=r+.058+x*.013
                    return (side*(w+.012*(1-x)+.004),r+sin(t)*radius,z+cos(t)*radius)
                for i in range(12):
                    u=i*pi/12
                    v=(i+1)*pi/12
                    f([p(u,0),p(v,0),p(v,1),p(u,1)],(side,0,0),
                      INK if self.name in ('c_kei','c_tune','r_jeep') else self.base,
                      FIXED if self.name in ('c_kei','c_tune','r_jeep') else self.paint,
                      values=[.52,.52,.97,.97])
            # Upper rear roof rail. Small side shades shared by recessed windows.
            if self.name not in ('c_bus','c_lorry'):
                def sill(t,y):
                    return self.belt_point(side,t,y,.007)
                knots=self.crown_knots()
                for j,k in zip(knots,knots[1:]):
                    f([sill(j,.977),sill(k,.977),sill(k,.999),sill(j,.999)],
                      (side,0,0),'98afbb',ALLOY)
            for d in (-1,1):
                steps=self.corner_steps()
                for l,r in zip(steps,steps[1:]):
                    def line(t,y):
                        x,_,z=self.edge(d,t)
                        return (side*(x+.005*t),self.bottom+y,z+d*.005*(1.-t))
                    f([line(l,.057),line(r,.057),line(r,.073),line(l,.073)],(side,0,d),
                       '7d91a9' if self.tall else 'b6c0cc',ALLOY)

    def body(self):
        s, w, b, f = self.s, self.w, self.bottom, self.face
        lo, za, _ = self.end_shape(-1)
        hi, zb, _ = self.end_shape(1)
        def shoulder(z):
            return s.belt-.076
        for side in (-1,1):
            axis = (side,0,0)
            def side_panel(a,c):
                if a<0<c:
                    cuts = [0,.19,.81,1] if self.lite else [0,.19,.43,.81,1]
                    for u,v in zip(cuts,cuts[1:]):
                        sh,sv = .54+.45*u,.54+.45*v
                        def at(t,r):
                            z = a+(c-a)*t
                            return (side*(w+self.side_sculpt(z,r)), b+(shoulder(z)-b)*r,z)
                        for l,r in [(0,.5),(.5,1)]:
                            f([at(l,u),at(r,u),at(r,v),at(l,v)],axis,self.base,self.paint,values=[sh,sh,sv,sv])
                else:
                    f([(side*w,b,a), (side*w,b,c), (side*w,shoulder(c),c),
                       (side*w,shoulder(a),a)], axis, self.base, self.paint, values=[.54,.54,.98,.98])

            start = za
            for z in (s.rear, s.front):
                r = s.tire
                gap = r+.033
                edge = gap+.032
                side_panel(start, z-edge)
                cuts = 6 if self.lite else 12
                bow = [(-1, (b-r)/edge)] + [(-cos(pi*i/cuts), sin(pi*i/cuts)) for i in range(cuts+1)] + [(1,(b-r)/edge)]
                lips = [(side*w, r+y*edge, z+x*edge) for x,y in bow]
                hole = [(side*(w+.022), b if y<0 else r+y*gap, z+x*gap) for x,y in bow]
                for i in range(len(lips)-1):
                    # Fan to left/right shoulder corners avoids degenerate vertical faces.
                    a = z+(-edge if i<=cuts//2 else edge)
                    c = (side*w, shoulder(a), a)
                    if i > 0 and i < cuts+1:
                        f([lips[i],lips[i+1],c], axis, self.base, self.paint, values=[.83,.83,.98])
                    f([lips[i],lips[i+1],hole[i+1],hole[i]], axis,
                      VENT if self.name=='r_jeep' else self.base,
                      FIXED if self.name=='r_jeep' else self.paint, values=[.88,.88,.67,.67])
                    if not self.lite:
                        q = [(side*(w-.21),pt[1],pt[2]) for pt in hole[i:i+2]]
                        f([hole[i],hole[i+1],q[1],q[0]], (0,-bow[i][1],-bow[i][0]), INK)
                f([(side*w,shoulder(z),z-edge), lips[1+cuts//2], (side*w,shoulder(z),z+edge)],
                  axis, self.base, self.paint, values=[.98,.83,.98])
                self.wheel(side,z)
                start = z+edge
            side_panel(start,zb)
            for d in (-1,1):
                # Corner wraps around from the grille to the wheel arch.
                steps = self.corner_steps()
                edges = [self.edge(d,t) for t in steps]
                axis_end = (side,0,d)
                cuts = self.hood_cuts(d)
                for (x0,y0,z0),(x1,y1,z1) in zip(edges,edges[1:]):
                    f([(side*x0,b,z0),(side*x1,b,z1),(side*x1,y1,z1),(side*x0,y0,z0)],axis_end,
                      self.base,self.paint,values=[.47,.47,.93,.93])
                    self.bead((side*x0,y0,z0),(side*x1,y1,z1),(side,1,d),self.paint,self.base)
                x,y,z = edges[0]
                f([(0,b,z),(side*x,b,z),(side*x,y,z),(0,y,z)],(0,0,d),self.base,self.paint,
                  values=[.56,.56,.90,.90])
                self.bead((0,y,z),(side*x,y,z),(0,1,d),self.paint,self.base)
                # Hood flows up from nose to curved glass. Keep a pronounced pair of power bulges.
                def bonnet(j,u):
                    x,y,z = edges[j]
                    # The outside arc has to clear the tyres. The centre uses a
                    # longer, lower curve up to the glass. A single common arc
                    # here creates a very tall unbroken flat patch at the cowl.
                    nose_y=edges[0][1]+.076+.018*(1.-u)
                    _,base_y,glass_z=self.glass_boundary(d,u,0.)
                    # Ease the centre into the cowl over the entire available
                    # length. Only the outer 16 percent follows the very short
                    # axle clearance bend. The stripe ends remain linear in Z.
                    edge_blend=max(0.,min(1.,(u-.54)/.46))
                    edge_blend=edge_blend**2*(3.-2.*edge_blend)
                    travel=j/len(edges)
                    z+=((edges[0][2]+travel*(glass_z-edges[0][2]))-z)*.718*(1.-edge_blend)
                    distance=(z-edges[0][2])/(glass_z-edges[0][2])
                    length=max(0.,min(1.,distance))
                    if self.name=='c_race' and d==1 and u<=.54:
                        x=edges[0][0]+(self.w-edges[0][0])*length
                    power=1.72 if self.sport else (1.96 if self.tall else 1.708)
                    rail=1.-(1.-length)**power
                    centre_y=nose_y+(base_y-nose_y)*rail
                    shoulder_y=y+.076
                    rim=max(0.,min(1.,(u-.566)/.434))
                    shape=centre_y+rim*rim*(3.-2.*rim)*(shoulder_y-centre_y)
                    rib=.013 if self.sport else (.004 if self.tall else .008)
                    ridge=max(0.,1.-abs(.84-u)/.16)
                    shape+=rib*ridge*max(0.,1.-abs(2.*length-1.))
                    return (side*x*.939*u,shape,z)
                for j in range(len(edges)):
                    for u,v in zip(cuts,cuts[1:]):
                        if j==len(edges)-1:
                            def end_pt(a):
                                x,y,z = self.glass_boundary(d,a,0)
                                return (side*x,y,z)
                        else:
                            def end_pt(a):
                                return bonnet(j+1,a)
                        shade = .85 if u==.84 else (.98 if u else .925)
                        rgb,role = self.base,self.paint
                        if d>0 and self.name=='r_super' and u==.58 and 0<j<len(edges)-1:
                            rgb,role = VENT,FIXED
                        elif d>0 and self.name=='c_race' and u==.26:
                            rgb,role = '303a4c',FIXED
                        f([bonnet(j,u),bonnet(j,v),end_pt(v),end_pt(u)],(0,1,d*.25),
                          rgb,role,values=[shade,1,1,shade])
            # Long shoulder catches a ribbon of sky above the door.
            x = side*w
            self.bead((x,shoulder(za),za),(x,shoulder(zb),zb),(side,1,0),self.paint,self.base)
        self.box((0,(b+s.belt-.191)*.5,(za+zb)*.5), ((w-.226)*2,s.belt-.191-b,zb-za),INK)

    def crown_knots(self):
        # Use the actual cuts between glass and side posts. Roof, trim and
        # pillar tops must share every change of slope, even on the small mesh.
        if self.tall or self.name=='r_cat':
            return [0.,1.]
        s=self.s
        length=s.roof[1]-s.roof[0]
        if not s.pillars:
            edge=min(.125,.12/length)
            return [0.,1.65*edge,1.-edge*.65,1.]
        gap=.043/length
        return [0.,s.pillars[0]-gap,s.pillars[-1]+gap,1.]

    def flowing_roof(self,t):
        # Centre and corners share the same end points as the curved glass,
        # including a shortened notchback roof on the sedan and the coupe.
        if self.tall or self.name=='r_cat':
            return .0
        amount={'c_kei':.028,'c_taxi':.029,'c_sedan':.043,'r_super':.028,
                'c_gt':.044,'c_race':.038,'c_tune':.036}[self.name]
        _,a,b,_=self.crown_knots()
        return -amount*max(0.,1.-t/a,(t-b)/(1-b))

    def belt_point(self,side,t,y,push=0.):
        s=self.s
        rear,front=s.roof
        z0=s.sill[0]*(1-t)+s.sill[1]*t
        z1=rear*(1-t)+front*t
        x=self.w*(.939*(1-y)+s.taper*y)
        # Swage at the shoulder, taper at the top and a rising waist at the rear.
        h=s.top-.067+self.flowing_roof(t)
        return (side*(x+push),s.belt+(h-s.belt)*y,z0*(1-y)+z1*y)

    def cabin(self):
        s, w, f = self.s, self.w, self.face
        if self.name=='r_cat':
            self.roadster()
            return
        dark_top = self.name in ('c_kei', 'r_cat', 'c_tune', 'r_super', 'r_jeep')
        cap, role = (VENT, FIXED) if dark_top else (self.base, self.paint)
        if self.name=='c_bus':
            cap, role = 'e7f3ee', FIXED
        for side in (-1,1):
            axis = (side,0,0)
            # Fractions on the trapezoid shared by the side panes and pillars.
            def cabin(t, y, offset=0):
                return self.belt_point(side,t,y,offset)
            edge = min(.125, .12/(s.roof[1]-s.roof[0]))
            pillar = .043/(s.roof[1]-s.roof[0])
            a = 0
            for j,t in enumerate((*s.pillars,1)):
                left = (1.65*edge if self.sport else edge) if j==0 else a+pillar
                right = 1-edge*.65 if t==1 else t-pillar
                if j==0:
                    f([cabin(0,0),cabin(left,0),cabin(left,1),cabin(0,1)], axis, cap, role)
                else:
                    f([cabin(a-pillar,0),cabin(left,0),cabin(left,1),cabin(a-pillar,1)], axis, INK)
                def pane(y0,y1,rgb,kind,shade):
                    f([cabin(left,y0),cabin(right,y0),cabin(right,y1),cabin(left,y1)],
                      axis,rgb,kind,values=shade)
                margin=0 if self.lite and self.name=='c_bus' else .055
                if margin:pane(0, margin, 'a0b4c4', ALLOY, [1,1,.76,.76])
                # A separate, self-contained window-space projection per side pane.
                p=[cabin(left,margin),cabin(right,margin),cabin(right,1),cabin(left,1)]
                cols=(0.,1.) if side<0 else (1.,0.)
                uv=[(cols[0],1.),(cols[1],1.),(cols[1],0.),(cols[0],0.)]
                is_driver=t==1
                key=(4 if self.name=='c_bus' and not is_driver else (3 if is_driver else 2))
                self.graphic(p,axis,key,uv,glass=True)
                a=t
            f([cabin(right,0),cabin(1,0),cabin(1,1),cabin(right,1)],axis,self.base,self.paint)
            # The shoulder and the two top panels bow upwards as a single
            # canopy. Share the edges despite different paint on the B pillar.
            x=side*w*s.taper
            a,b=s.roof
            def hoop(t,lane):
                if lane==0:
                    y=s.top-.067
                    z=a+(b-a)*t
                else:
                    y=s.top-(.019 if lane==1 else .0)
                    z=a+.055+(b-a-.11)*t
                return (x*[1.,.93,0.][lane],y+self.flowing_roof(t),z)
            knots=self.crown_knots()
            for t0,t1 in zip(knots,knots[1:]):
                f([hoop(t0,0),hoop(t1,0),hoop(t1,1),hoop(t0,1)],(side,1,0),cap,role,values=[.86,.86,1,1])
                f([hoop(t0,1),hoop(t1,1),hoop(t1,2),hoop(t0,2)],(0,1,0),cap,role)
            for i,d in enumerate((-1,1)):
                z, t = s.sill[i], s.roof[i]
                def glazing(u,v):
                    ux,y,wz = self.glass_boundary(d,u,v)
                    return (side*ux,y,wz)
                def seam(u):
                    return (.93*x*u,s.top-.019*u+self.flowing_roof(i),t-.055*d)
                cols = self.hood_cuts(d)
                for left,right in zip(cols,cols[1:]):
                    # Shorter outer panes recede into the A- and C-pillars.
                    pts=[glazing(left,0),glazing(right,0),glazing(right,1),glazing(left,1)]
                    u0,u1=[.5+.5*side*d*t for t in (left,right)]
                    kind=(5 if d>0 else 6) if self.name=='c_bus' else (0 if d>0 else 1)
                    if self.name=='c_lorry' and d>0:kind=7
                    self.graphic(pts,(0,0,d),kind,[(u0,1),(u1,1),(u1,0),(u0,0)],glass=True)
                    f([glazing(left,1),glazing(right,1),seam(right),seam(left)],(0,0,d),cap,role)
                for u,v,c,k in ([(.937,1,self.base,self.paint)] if self.lite else
                                [(.917,.937,INK,FIXED),(.937,1,self.base,self.paint)]):
                    def ridge(a,b):
                        x0,y0,z0 = glazing(a,b)
                        return (x0,y0+.005,z0+d*.011)
                    f([ridge(u,.01),ridge(v,.01),ridge(v,1),ridge(u,1)],(0,0,d),c,k)

    def roadster(self):
        """Short two-seater. A folded top, padded cockpit rim and paired bucket seats."""
        s,w,f = self.s,self.w,self.face
        z1 = s.sill[1]
        low = s.belt
        for side in (-1,1):
            for d in (-1,1):
                def pt(u,v):
                    x,y,z = self.glass_boundary(d,u,v)
                    return (side*x,y,z)
                cuts = self.hood_cuts(d)
                for a,b in zip(cuts,cuts[1:]):
                    z = -.824 if d<0 else .591
                    def lip(u):
                        return (side*w*.939*u,low,z)
                    f([pt(a,0),pt(b,0),lip(b),lip(a)],(0,1,0),self.base if d<0 else VENT,
                      self.paint if d<0 else FIXED)
                    if d>0:
                        u0,u1=.5+.5*a*side,.5+.5*b*side
                        self.graphic([pt(a,0),pt(b,0),pt(b,1),pt(a,1)],(0,0,1),8,
                                     [(u0,1),(u1,1),(u1,0),(u0,0)],glass=True)
                        f([pt(a,0),pt(b,0),pt(b,1),pt(a,1)],(0,0,-1),'39495b',GLASS)
                        def band(u,v):
                            x,y,z = pt(u,1)
                            return (x,y+v*.045,z-.046*v)
                        f([band(a,0),band(b,0),band(b,1),band(a,1)],(0,1,1),INK)
                        f([band(a,0),band(b,0),band(b,1),band(a,1)],(0,-1,-1),INK)
            x = side*w*.939
            f([(x,low,-.824),(x,low,.591),(.91*x,low+.018,.591),(.91*x,low+.018,-.824)],
              (0,1,0),self.base,self.paint)
            f([(.91*x,low+.018,-.824),(.91*x,low+.018,.591),(0,low-.045,.591),(0,low-.045,-.824)],
              (0,1,0),INK)
            # Polished windscreen frame. Slightly thicker than a single pixel at street level.
            q = pt(1,1)
            f([(x,low,z1),(x,low,z1-.135),(q[0],q[1]+.043,q[2]-.128),q],(side,0,0),VENT)
            f([(x,low,z1),(x,low,z1-.135),(q[0],q[1]+.043,q[2]-.128),q],(-side,0,0),INK)
            self.bucket(side)
        self.box((0,low+.036,-.868),(1.347,.108,.29),VENT)
        if not self.lite:
            # Metal hoops, stitched tonneau and a right-hand steering wheel.
            self.box((0,.963,-.916),(1.277,.069,.175),RUBBER)
            self.box((0,.977,.423),(1.328,.125,.198),VENT)
            self.box((0,.963,-.059),(.15,.116,.761),RUBBER)
            self.box((0,1.024,-.148),(.137,.039,.32),'974937')
            self.box((0,1.03,.215),(.039,.177,.039),CHROME,ALLOY)
            self.box((0,1.126,.215),(.072,.065,.072),'985139')
            p=np.array([-.336,1.082,.231])
            def steering(k,r):
                angle=k*2*pi/12
                return p+np.array([r*cos(angle),r*sin(angle)*.862,r*sin(angle)*.51])
            for k in range(12):
                q=[steering(k,.155),steering(k+1,.155),steering(k+1,.126),steering(k,.126)]
                f(q,(0,1,-1),INK)
                f(q,(0,-1,1),RUBBER)
                if k in (0,5,9):f([steering(k,.131),steering(k+1,.131),p],(0,1,-1),CHROME,ALLOY)
            self.box((-.335,1.082,.245),(.114,.087,.145),VENT)
            for side in (-1.,1.):
                for k in range(8):
                    def hoop(t,r):
                        return (side*.356+cos(pi*t/8)*r,1.033+sin(pi*t/8)*r,-.588)
                    q=[hoop(k,.224),hoop(k+1,.224),hoop(k+1,.191),hoop(k,.191)]
                    f(q,(0,0,1),CHROME,ALLOY)
                    f(q,(0,0,-1),CHROME,ALLOY)

    def bucket(self,side):
        col='ae5940'; darker='793c39'; rim='df9367'
        f=self.face
        a=side*.356
        if self.lite:
            self.box((a,.994,-.351),(.48,.266,.148),col)
            self.box((a,1.187,-.391),(.297,.143,.124),darker)
            return
        # Reclined bolster, headrest and welt. Profile is given as horizontal sections.
        def pad(levels,body,edge):
            prev=None
            for i,(y,z,w,d) in enumerate(levels):
                ring=[(a+w*u,y,z+d*v) for u,v in [(-.75,-1),(.75,-1),(1,0),(.75,1),(-.75,1),(-1,0)]]
                if prev is not None:
                    for j in range(6):
                        k=(j+1)%6
                        colour=edge if i==2 else (darker if j in (0,1,5) else body)
                        f([prev[j],prev[k],ring[k],ring[j]],(sin(j*pi/3),0,-cos(j*pi/3)),colour)
                prev=ring
            f(ring,(0,1,0),body)
        pad([(.882,-.282,.254,.123),(1.045,-.328,.234,.101),(1.059,-.336,.233,.101),(1.126,-.36,.172,.08)],col,rim)
        pad([(1.11,-.382,.132,.061),(1.15,-.388,.145,.079),(1.165,-.391,.145,.079),(1.263,-.406,.12,.071)],col,rim)
        self.box((a,.924,-.087),(.466,.041,.34),darker)
        for i in [-1.,1.]:
            self.box((a+i*.238,.966,-.116),(.047,.099,.366),col)

    def cluster(self, d, side, height):
        """Moulded shell running from the centre panel round to the wing.
        Both quality levels share the hinge, optical centres and end points.
        """
        w=self.w
        head=d>0
        light=OPTIC + (0 if head else 4)
        family={'c_sedan':0,'c_taxi':2,'c_tune':2,'c_van':3,'c_lorry':3,
                'c_bus':3,'c_gt':1,'c_race':2,'r_super':1,'r_cat':0,'r_jeep':3,'c_kei':0}[self.name]
        code=light+family
        _,_,cap=self.end_shape(d)
        inner=[.314,.284,.352,.369][family]
        rise=[.097,.149,.071,.026][family] if head else (.025 if self.tall else .058)
        thickness=[.153,.114,.147,.185][family]
        if self.name in ('r_super','c_race','c_gt'):
            thickness=.124 if head else .104
        if self.name=='c_lorry':
            thickness=.141
        if not head and self.name=='c_kei':
            inner=.416
        lift=(.007,.053,.023,-.006)[family] if head else 0.
        # Centre of the lens bows 4 mm towards the road. Preserve the real
        # vehicle length and ensure positive clearance over each bumper facet.
        mid=height+lift
        reach=self.s.nose if head else self.s.tail
        def front(u):
            h=thickness*((.613 if family!=3 else .903)*(1-u)+u)
            y=height+lift*u+(0. if self.tall else .013)*(1-u)
            x=side*w*(inner+(cap-inner)*u)
            z=reach-d*(.006-.0055*(1-abs(2*u-1)))
            return ((x,y+h*.5,z-.003*d),(x,y-h*.5,z))
        def return_pt(t):
            if t==0:
                return front(1)
            x,y,z=self.edge(d,t)
            h=thickness*(1.-t*t*(.143 if family==3 else .529))
            y=mid+rise*t
            off=.005+.003*(1-t)
            return ((side*(x+off),y+h*.5,z+off*d),(side*(x+off+.002),y-h*.5,z+(off+.001)*d))
        steps=[(0.,front(0))]
        if not self.lite:
            steps.append((.305,front(.5)))
        steps.extend((.61+.39*t,return_pt(t)) for t in self.corner_steps())
        for (u,(a,b)),(v,(c,e)) in zip(steps,steps[1:]):
            out=(side if u>.606 else 0,0,d)
            self.graphic([a,c,e,b],out,code,[(u,0),(v,0),(v,1),(u,1)],.904 if head else .816)
            if not self.lite:
                # Dark rubber seal and a small machined lower lip, only five mm
                # outside the shell. The colour never bleeds across the bonnet.
                def lower(p):
                    return (p[0]*.995,p[1]-.008,p[2]-d*.006)
                self.face([b,e,lower(e),lower(b)],(out[0],-1,d),VENT)

    def lights(self):
        s, w, b, f = self.s, self.w, self.bottom, self.face
        compact = self.name in ('r_cat','r_jeep','c_kei')
        for d in (-1,1):
            head = d>0
            z = s.nose if head else s.tail
            axis = (0,0,d)
            def panel(coords, depth, rgb, role=FIXED, emission=0, side=1):
                f([(u*w*side,y,z-d*depth) for u,y in coords], axis, rgb, role, emission)
            def band(l,r,y,h,rgb,depth,role=FIXED,emission=0):
                panel([(l,y),(r,y),(r,y+h),(l,y+h)],depth,rgb,role,emission)
            _,_,cap = self.end_shape(d)
            height = s.belt - (.307 if head else .256)
            if self.tall:
                height = .735 if self.name=='c_bus' else s.belt-.336
            if self.sport and head:
                height -= .102
            # Split lower valance. Rear light bridge is black with a thin red blade.
            a = b+.06
            upper = height-(.12 if compact else .095)
            band(-cap,cap,b,.055,INK,.019)
            if head:
                # Open central radiator and two separate sockets tailored to
                # this fascia. Keep the skirt inside the actual grille width.
                mouth_top,mouth_base={
                    'c_sedan':(.407,.535),'c_taxi':(.469,.437),'c_kei':(.302,.419),
                    'c_bus':(.421,.435),'c_lorry':(.557,.502),'c_van':(.482,.497),
                    'c_race':(.312,.403),'r_jeep':(.359,.359),'r_cat':(.322,.402),
                    'c_gt':(.286,.383),'r_super':(.361,.278),'c_tune':(.336,.489)
                }[self.name]
                self.graphic([(-mouth_top*w,upper,z-.017),(mouth_top*w,upper,z-.017),(mouth_base*w,a,z-.017),(-mouth_base*w,a,z-.017)],axis,GRILLE)
                band(-.325,.325,height-.04,.082,VENT,.018)
                if not self.lite:
                    panel([(-.053,height),(0,height+.041),(.053,height),(0,height-.041)],.008,CHROME,ALLOY)
                    if self.name!='r_cat':
                        # Raised perimeter with a real return under the lip.
                        lip='acbbc5' if self.name in ('c_taxi','c_sedan','c_van','r_jeep') else '394252'
                        band(-mouth_top-.019,mouth_top+.019,upper,.013,lip,.013,ALLOY)
                        band(-mouth_base-.022,mouth_base+.022,a-.015,.016,lip,.012,ALLOY)
                        for side in (-1,1):
                            panel([(mouth_top,upper),(mouth_base,a),(mouth_base+.022,a),(mouth_top+.018,upper+.013)],.013,lip,ALLOY,side=side)
                            if self.tall or self.name=='c_taxi':
                                for v in [.18,.69,.84]:
                                    y0=a+v*(upper-a)
                                    s0=mouth_base+(mouth_top-mouth_base)*v
                                    band(.064*side,s0*side,y0,.015,lip,.011,ALLOY)
            else:
                band(-cap,cap,height-.07,.127,INK,.017)
                # High centre stop light, also present on the reduced mesh.
                band(-.135,.135,height+.079,.023,'d72839',.006,FIXED,.82)
                if self.sport or self.name in ('c_tune','c_sedan'):
                    band(-.65,.65,height+.009,.026,'dc2948',.012, FIXED, .57)
                if not self.lite:
                    for side in (-1,1):
                        band(.51*side,.70*side,a,.055,'758497',.013,ALLOY)
                        band(.53*side,.68*side,a+.012,.032,INK,.01)
            y = (a+upper)*.5
            width = min(.382,.407*w)
            band(-width/(2*w)-.021,width/(2*w)+.021,y-.099,.198,VENT,.010)
            tile=SMALL_PLATE if self.name=='c_kei' else (GREEN_PLATE if self.name in ('c_bus','c_lorry','c_taxi') else PLATE)
            self.print_end(d,0,y,z-d*.003,width,.173,tile)
            for side in (-1,1):
                if compact and head:
                    # Round projector surrounds.
                    n = 8 if self.lite else 16
                    rad=.122 if not self.name=='r_jeep' else .137
                    ring=[(cos(2*pi*i/n),sin(2*pi*i/n)) for i in range(n)]
                    pts=[(.573*w*side+rad*x,height+rad*y,z) for x,y in ring]
                    self.graphic(pts,axis,BEAM,[(.5+.5*x,.5-.5*y) for x,y in ring],.89)
                else:
                    self.cluster(d,side,height)
                if head:
                    inset=.089 if self.tall else .063
                    tip=cap-.012
                    toe=mouth_base+inset
                    brim=mouth_top+inset
                    if self.sport:
                        toe=mouth_base+.044
                        brim=mouth_top+.055
                    low=a+.014
                    high=upper-.008
                    panel([(toe,low),(tip,low),(tip,high),(brim,high)],.019,INK,side=side)
                    panel([(toe+.019,low+.013),(tip-.012,low+.013),(tip-.012,low+.039),
                           (toe*.68+brim*.32+.026,low+.039)],.014,GOLD if self.tall else CHROME,ALLOY,.28,side)
                    if not self.lite and self.name!='r_cat':
                        for level in [0.4,0.64]:
                            x=toe+(brim-toe)*level
                            v=low+(high-low)*level
                            panel([(x,v),(tip,v+.014),(tip,v+.027),(x+.002,v+.017)],.012,
                                  '586e84',ALLOY,side=side)
                # Wrap the lens and bumper along the two chamfer facets.
                def corner(t, delta, offset):
                    x, _, depth = self.edge(d,t)
                    return ((x+offset)*side,delta,depth+d*offset)
                def wrap(t0,t1,y0,y1,h0,h1,offset,c,light=0):
                    f([corner(t0,y0,offset),corner(t1,y1,offset),
                       corner(t1,y1+h1,offset),corner(t0,y0+h0,offset)],(side,0,d),c,FIXED,light)
                steps = self.corner_steps()
                for l,r in zip(steps,steps[1:]):
                    if not self.lite or self.sport:
                        wrap(l,r,b,b,.055,.045,.003,INK)
                if compact and head:
                    wrap(.04,.4,height-.031,height-.031,.061,.061,.01,GOLD,.22)
                if self.sport and head:
                    wrap(0,.4,b+.074,b+.069,.143,.201,.006,INK)
                    wrap(0,.4,b+.115,b+.113,.027,.061,.013,VENT)
                    if not self.lite:
                        wrap(.4,.69,b+.069,b+.07,.201,.226,.006,INK)
                        wrap(.4,.69,b+.113,b+.129,.061,.045,.013,VENT)

    def trim(self):
        s,w,f = self.s,self.w,self.face
        a = s.rear+s.tire+.093
        b = s.front-s.tire-.093
        y = s.belt-.076
        for side in (-1,1):
            axis = (side,0,0)
            def panel(coords, dx, rgb, role=FIXED, emission=0):
                f([(side*(w+dx+self.side_sculpt(z,(yy-self.bottom)/(y-self.bottom))),yy,z)
                   for z,yy in coords],axis,rgb,role,emission)
            def belt(z0,z1,y,h,dx,rgb,role=FIXED):
                panel([(z0,y),(z1,y),(z1,y+h),(z0,y+h)],dx,rgb,role)
            # Under-cut rocker and chrome door moulding.
            belt(a,b,self.bottom,.071,.005,VENT)
            belt(a+.026,b-.026,self.bottom+.072,.018,.007,CHROME,ALLOY)
            if self.name in ('c_taxi','c_bus'):
                half=.866 if self.name=='c_taxi' else (1.414 if side>0 else 1.535)
                ctr=.0 if self.name=='c_taxi' else (-.274 if side>0 else .162)
                top=.745 if self.name=='c_taxi' else 1.089
                height=.272 if self.name=='c_taxi' else .592
                slot=CAB if self.name=='c_taxi' else LINE
                # Follow the door bulge in strips. Keep the letters on both doors upright.
                def printed(u,v):
                    z=ctr-side*(2*u-1)*half;yy=top-v*height
                    return (side*(w+.011+self.side_sculpt(z,(yy-self.bottom)/(y-self.bottom))),yy,z)
                for u,v in [(0,.5),(.5,1)]:
                    q=((u,0),(v,0),(v,1),(u,1))
                    self.graphic([printed(*a0) for a0 in q],axis,slot,q)
            if self.sport:
                panel([(a,.263),(a+.15,.263),(a+.46,y-.11),(a,y-.035)],.01,INK)
                panel([(a+.014,.265),(a+.061,.265),(a+.34,y-.14)],.015,'466173',ALLOY)
            # Side seams and pull handles.
            doors = [.16] if self.sport or self.name in ('r_cat','c_lorry') else [.16,.60]
            for t in ([] if self.name=='c_bus' else doors):
                z = a+t*(b-a)
                if self.name=='c_lorry':
                    z = .87
                if self.sport:
                    z+=.21
                if not self.lite:
                    self.door_cut(side,z-.053)
                    belt(z-.01,z+.18,y-.079,.039,.015,VENT)
                belt(z,z+.152,y-.059,.025,.018,CHROME,ALLOY)
            # Stalk and mirror cap.
            x = side*(w+.064)
            z = s.sill[1]-.196
            if self.name == 'c_bus':
                x = side*(w+.012)
            if self.lite:
                # Tiny side mirrors have only the four visible faces at this tier.
                for d in (-1,1):
                    f([(x-.093,s.belt-.033,z+d*.063),(x+.093,s.belt-.033,z+d*.063),
                       (x+.093,s.belt+.072,z+d*.063),(x-.093,s.belt+.072,z+d*.063)],(0,0,d),VENT)
                f([(x-.093,s.belt+.072,z-.063),(x+.093,s.belt+.072,z-.063),
                   (x+.093,s.belt+.072,z+.063),(x-.093,s.belt+.072,z+.063)],(0,1,0),self.base,self.paint)
                x += .093*side
                f([(x,s.belt-.033,z-.063),(x,s.belt+.072,z-.063),
                   (x,s.belt+.072,z+.063),(x,s.belt-.033,z+.063)],axis,VENT)
            if not self.lite:
                self.mirror(side,x,z)
            if self.name=='c_race':
                self.box((side*.54,1.079,-2.01),(.046,.383,.136),INK)
            if self.name=='r_jeep':
                self.box((side*.698,s.top+.019,-.58),(.064,.088,1.98),INK)
            if self.name=='c_lorry':
                # Both sides of the roll-door body read left-to-right.
                self.print_side(side,w+.025,1.746,-.932,3.303,1.433,LORRY)
                for h in (.923,2.497):
                    belt(-2.565,.738,h,.044,.027,'c7d6df',ALLOY)
                if not self.lite:
                    for z in (-2.614,.691):
                        belt(z,z+.053,.893,1.635,.034,'adbfcc',ALLOY)
                    for z in (-2.443,-1.27,-.478,.569):
                        panel([(z,.961),(z+.153,.961),(z+.153,.995),(z,.995)],.037,GOLD,ALLOY,.47)
        if self.name=='c_lorry':
            self.box((0,1.718,-.932),(w*2+.034,1.668,3.392),'dce6eb')
            self.print_end(-1,0,1.762,-2.634,1.803,1.494,CARGO)
            for x in (-.56,.56):
                self.box((x,1.78,-2.651),(.036,1.422,.024),'72859b',ALLOY)
                if not self.lite:
                    for y in (1.32,2.207):
                        self.box((x,y,-2.661),(.073,.076,.019),CHROME,ALLOY)
                    self.box((x*.756,1.456,-2.654),(.29,.048,.018),VENT)

        elif self.name=='c_taxi':
            self.box((0,1.512,-.325),(.49,.10,.21),INK)
            self.box((0,1.598,-.325),(.446,.114,.177),GOLD,FIXED,.57)
            for d in (-1,1):self.print_end(d,0.,1.598,-.325+d*.092,.424,.108,TAXI,.614)
        elif self.name=='c_bus':
            self.box((0,2.936,-1.12),(1.53,.156,3.53),'dcebe8')
            # Follow both header rails instead of mounting a flat panel
            # ahead of the windscreen. Outer edges terminate before the seal.
            for d in (-1,1):
                def board(u,v,stand):
                    x,y,z=self.glass_point(d,(u-.5)*1.54*d,.91-v*.163)
                    return (x,y,z+d*stand)
                if self.lite:
                    # A single faceted destination panel per end.
                    split=(0.,.5,1.)
                else:
                    split=(0.,.15,.5,.85,1.)
                for a,b in zip(split,split[1:]):
                    uv=[(a,0),(b,0),(b,1),(a,1)]
                    self.graphic([board(u,v,.012) for u,v in uv],(0,0,d),ROUTE,uv,.767)
                    if not self.lite:
                        for y0,y1 in ((-.061,.0),(1.,1.071)):
                            self.face([board(u,v,.01) for u,v in [(a,y0),(b,y0),(b,y1),(a,y1)]],(0,0,d),INK)
            self.print_end(-1,0,1.135,-4.226,1.446,.558,BUS)
            for z in (-2.149,-1.,.071):
                self.graphic([(u,3.021,z+v) for u,v in [(-.434,-.434),(.434,-.434),(.434,.434),(-.434,.434)]],(0,1,0),CLIMATE)
            for side in (-1,1):
                if side<0:self.print_side(side,w+.013,1.003,-3.552,.661,.264,VENTILATOR)
                # Buses stop on the left. The passenger doors sit on that side only.
                if side>0:
                    for door in (-3.454,1.643):
                        self.bus_door(door,side)
                if not self.lite:
                    for z in (-2.337,.911,2.865):
                        a=(side*(w+.033),1.218,z)
                        self.box(a,(.021,.053,.143),GOLD,FIXED,.55)

        elif self.name=='c_race':
            self.box((0,1.283,-2.01),(1.876,.058,.211),VENT)
            for d in [-1,1]:self.box((d*.904,1.283,-2.02),(.043,.136,.286),VENT)
        elif self.name=='c_tune':
            self.box((0,1.51,-1.748),(1.52,.073,.258),VENT)
        elif self.name=='r_super':
            self.box((0,.898,-2.148),(1.745,.055,.122),INK)

    def bus_door(self,z,side):
        w=self.w;axis=(side,0,0)
        # First fixed rubber boot, then two inset window panels with enamel edge tape.
        def edge(z,y,o=0):
            r=max(0,(y-self.s.belt)/(self.s.top-.067-self.s.belt))
            width=w*(.939+r*(self.s.taper-.939))
            return (side*(width+.025+o),y,z)
        self.box((side*(w+.006),.796,z),(.038,.916,.895),INK)
        self.face([edge(z+a,b) for a,b in ((-.459,1.242),(.459,1.242),(.459,2.744),(-.459,2.744))],axis,INK)
        for a in (-.222,.222):
            ab=[edge(z+a+b,h,.006) for b,h in ((-.182,1.259),(.182,1.259),(.182,2.632),(-.182,2.632))]
            self.graphic(ab,axis,4,[(0,1),(1,1),(1,0),(0,0)],glass=True)
            self.face([(side*(w+.028),h,z+a+b) for b,h in ((-.182,.477),(.182,.477),(.182,1.204),(-.182,1.204))],axis,'324e56')
        self.face([(side*(w+.031),h,z+b) for b,h in ((-.43,.356),(.43,.356),(.43,.39),(-.43,.39))],axis,GOLD)

    def mirror(self,side,x,z):
        y=self.s.belt+.019
        f=self.face
        top=self.base
        def edge(dx,dy,z0):
            return (x+dx*side,y+dy,z+z0)
        outline=[(-.092,-.049),(.061,-.058),(.095,-.021),(.09,.039),(.055,.067),(-.064,.059),(-.095,.021)]
        back=[edge(u,v,-.064) for u,v in outline]
        front=[edge(.83*u-.008,.681*v+.011,.072-.19*u) for u,v in outline]
        f(back,(0,0,-1),INK)
        f([edge(.83*u,.746*v,-.067) for u,v in outline],(0,0,-1),'7495a8',ALLOY)
        f(front,(0,0,1),top,self.paint)
        for i,(u,v) in enumerate(outline):
            j=(i+1)%len(outline);a,b=outline[j]
            f([front[i],front[j],back[j],back[i]],((b-v)*side,u-a,0),
              top if i>=2 else RUBBER,self.paint if i>=2 else FIXED)
        f([edge(.099,-.003,-.033),edge(.092,-.003,.044),edge(.092,.01,.044),edge(.098,.01,-.033)],(side,0,0),ICE,ALLOY,.44)
        self.box((x-.114*side,y-.044,z),(.106,.036,.072),RUBBER)

    def glass_point(self, d, u, v):
        """Pixel-aligned on the actual triangle of the faceted windscreen."""
        a=abs(u)
        cuts=self.hood_cuts(d)
        l,r=next((l,r) for l,r in zip(cuts,cuts[1:]) if l<=a<=r)
        t=(a-l)/(r-l)
        p=np.asarray([self.glass_boundary(d,x,y) for x,y in ((l,0),(r,0),(r,1),(l,1))])
        weights=(1-t,t-v,v,0) if t>=v else (1-v,0,t,v-t)
        x,y,z=np.array(weights) @ p
        return np.array([x if u>=0 else -x,y,z])

    def wiper(self,side):
        s=self.s
        # Resting blades on opposite halves, just above the rubber reveal.
        span=np.linalg.norm(self.glass_point(1,.38,1)-self.glass_point(1,.38,0))
        thick=.017/span
        def point(u,offset,rise=.007):
            v=.084+.089*u+offset*thick
            return self.glass_point(1,u*side,v)+np.array([0,rise,rise])
        split=[.059,*[t for t in self.hood_cuts(1) if .059<t<.788],.788]
        for a,b in zip(split,split[1:]):
            self.face([point(a,0),point(b,0),point(b,1),point(a,1)],(0,1,1),INK)
        # Low-profile arm and small silver hinge. Keep the strip flush over
        # steep buses as well as the shallow glass on a coupe.
        self.face([point(.22,-2.2),point(.462,.06,.009),point(.447,1.,.01),point(.197,-1.52)],
                  (0,1,1),VENT)
        self.face([point(.395,-.22,.011),point(.475,-.22,.011),point(.475,1.27,.011),point(.395,1.27,.011)],
                  (0,1,1),'425362',ALLOY)

    def coachwork(self):
        if self.lite:return
        f,s,w=self.face,self.s,self.w
        # Project two swept wipers onto the curved windscreen. Keep a narrow contact shadow.
        for side in [-1.,1.]:
            self.wiper(side)
            # Fold-in latch and fuel door on passenger side.
            if self.name not in ('c_bus','c_lorry','r_cat'):
                b=self.bottom+.127
                self.box((side*(w-.008),b,(s.front+s.rear)/2),
                         (.069,.066,s.front-s.rear-2*s.tire-.16),VENT if self.sport else self.base,self.paint if not self.sport else FIXED)
        # Rear valance, badge and reflectors.
        z=s.tail+.007;y=self.bottom+.102
        hi=s.belt-(.336 if self.tall else .256)
        if self.name=='c_bus':hi=.728
        for side in [-1.,1.]:
            a=w*side*.556
            f([(a+w*u*side,y+v,z) for u,v in [(-.125,.09),(.138,.09),(.122,.129),(-.089,.129)]],(0,0,-1),'ae1b31',FIXED,.26)
        self.box((0,self.bottom+.038,s.tail+.059),(1.501*w,.057,.108),VENT)
        f([(-.067,hi,s.tail+.004),(0,hi-.034,s.tail+.004),(.067,hi,s.tail+.004),(0,hi+.039,s.tail+.004)],(0,0,-1),CHROME,ALLOY)
        if self.name=='r_jeep':
            for i in range(-2,3):self.box((i*.128,.799,s.nose-.016),(.046,.126,.017),'608083',ALLOY)
            for i in range(-1,2):self.box((i*.461,s.top+.011,-.55),(.028,.047,1.975),VENT)
        if self.name=='c_van':
            for d in [-1,1]:
                self.box((d*(w+.006),.869,-1.19),(.028,.036,1.404),VENT)
            self.box((0,1.896,-2.029),(1.522,.048,.14),VENT)
        if self.name=='c_bus':
            self.box((0,1.274,-4.142),(1.476,.32,.156),'ebefe6')
            for x in [-.85,.85]:
                self.print_end(-1,x,1.022,-4.225,.183,.18,LENS,.411)
        if self.name=='c_tune':
            self.box((0,.99,-1.93),(1.273,.031,.069),VENT)
        if self.name in ('r_super','c_gt'):
            for i in [-1,0,1]:self.box((i*.32,.199,s.tail+.062),(.041,.104,.106),INK)


    @staticmethod
    def soften(vertices,idx):
        """Angle-weighted unit normals, so a thin trim triangle doesn't
        tilt the reflection. Keep a hard edge between panel and lip, and
        never average the lamp, the visible wheel face or its brakes.
        """
        from collections import defaultdict
        tri=vertices[idx,:3].astype(float)
        a,b,c=np.moveaxis(tri,1,0)
        def unit(v):
            return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1.e-10)
        front=unit(np.cross(c-a,b-a))
        before=unit(np.roll(tri,1,axis=1)-tri)
        after=unit(np.roll(tri,-1,axis=1)-tri)
        angle=np.arccos(np.clip((before*after).sum(axis=2),-1.,1.))
        accum=np.zeros((len(vertices),3))
        np.add.at(accum,idx,front[:,None]*angle[:,:,None])
        smooth=unit(accum)
        joined=defaultdict(list)
        for i,v in enumerate(vertices):
            if v[8] in (PAINT,COACH,WINDOW,FIXED) and v[1]>.413:
                joined[(*v[:3],v[8])].append(i)
        for group in joined.values():
            ids=np.asarray(group)
            layer=vertices[group[0],8]
            limit=.724 if layer in (PAINT,COACH) else .876
            n=smooth[ids]
            avg=unit((n@n.T>limit)@accum[ids])
            vertices[ids,3:6]=np.round(avg*1024)/1024

    def arrays(self):
        v = np.asarray(self.vertices,'<f4')
        idx = np.asarray(self.faces,'<i4')
        self.soften(v,idx)
        # Several corners now have the same tangent, paint, instance role
        # and trim UV. Reuse them without changing the drawing order.
        _,pick,inverse=np.unique(v,axis=0,return_index=True,return_inverse=True)
        order=np.argsort(pick)
        v=v[pick[order]]
        idx=np.argsort(order)[inverse.ravel()[idx]].astype('<i4')
        rgba = np.ones((len(v),4),'<f4')
        rgba[:,3] = v[:,10]
        return {'pos':v[:,:3], 'nrm':v[:,3:6], 'uv':v[:,6:8],
                'lay':v[:,8:10], 'col':rgba, 'idx':idx}
