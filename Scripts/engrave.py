"""Bake the Gothic and Angelic relief maps in millimetres. Requires NumPy and SciPy."""
from math import pi
from pathlib import Path
import zlib

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

N = 512
ART = Path('Sources/Kendama/Artwork')


class Relief:
    """One repeating panel around a turned part. Positive depth raises metal."""

    def __init__(self, width, top, bottom):
        self.du, self.dv = width/N, (bottom-top)/N
        self.u = (np.arange(N) + .5)*self.du - width/2
        self.v = (np.arange(N) + .5)*self.dv + top
        self.x, self.y = np.meshgrid(abs(self.u), self.v)
        self.h = np.zeros_like(self.x)

    def boss(self, x, y, rx, ry, height, tilt=0, power=.65):
        # Mirrored, tilted ellipsoids for sculpted and chased surfaces.
        dx = self.x-x
        r = (dx/rx)**2 + ((self.y-y-tilt*dx)/ry)**2
        self.h += height*np.maximum(0, 1-r)**power

    def stroke(self, start, *curves, height):
        # Sweep a variable-radius tool along connected cubic Bezier curves.
        # Max per pass prevents the depth accumulating at tight turns.
        layer = np.zeros_like(self.h)
        for a,b,c in curves:
            for t in np.linspace(0, 1, 96):
                s = 1-t
                x,y,r = (s**3*np.array(start) + 3*s*s*t*np.array(a)
                         + 3*s*t*t*np.array(b) + t**3*np.array(c))
                i,j = np.searchsorted(self.u, [x-r, x+r])
                k,l = np.searchsorted(self.v, [y-r, y+r])
                q = 1-((self.u[None,i:j]-x)**2 + (self.v[k:l,None]-y)**2)/(r*r)
                np.maximum(layer[k:l,i:j], q, out=layer[k:l,i:j])
            start = c
        self.h += height*np.maximum(layer, layer[:,::-1])**.72

    def rule(self, y, radius, height):
        self.h += height*np.maximum(0, 1-((self.y-y)/radius)**2)**.6

    def collar(self, center, spacing, count, size):
        for side in (-1, 1):
            self.rule(center+side*spacing, .36, .34)
            self.rule(center+side*(spacing+.65), .26, -.28)
        step = self.du*N/count
        x = (self.x+step/2) % step - step/2
        r = np.hypot(x, self.y-center)/size
        self.h += size*(.85*np.sqrt(np.maximum(0, 1-r*r)) - .18*np.exp(-((r-1.16)/.21)**2))

    def bake(self):
        # Encode two tangent slopes, signed height and cavity shadow.
        # Tiling is horizontal only. Gradients are in physical units.
        def smooth(s):
            return gaussian_filter(self.h, (s/self.dv, s/self.du), mode=('nearest','wrap'))
        h = smooth(.13)
        u = (np.roll(h,-1,axis=1)-np.roll(h,1,axis=1))/(2*self.du)
        v = np.gradient(h, self.dv, axis=0)
        shade = np.clip(1 + .85*(h-smooth(.85)) + .36*(h-smooth(2.6)), .14, 1)
        channels = np.stack([.5-u*.29, .5+v*.29, .25+h*.24, shade], axis=-1)
        return np.rint(np.clip(channels, 0, 1)*255).astype('uint8').tobytes()


def mask(m):
    # A winged, crowned mask modelled in low relief. The eye sockets and
    # mouths of the scrolls are cut back into the raised field.
    m.boss(0, 0, 9.3, 12.8, .82)
    m.boss(0, -2, 7.9, 9, .53)
    m.boss(0, 4, 6.7, 7.4, .42)
    m.boss(0, 9, 3.8, 3.2, .68)
    m.boss(5, 1.8, 2.9, 3, .64, -.5)
    m.boss(3.5, -1.3, 3.15, 2.25, -.87, -.32)
    m.boss(3.55, -1.15, 1.89, .82, .68, -.32)
    m.boss(3.45, -1, .51, .56, -.23)
    m.stroke((.6,-2,.49), ((2,-2.7,1.35),(4.4,-4.9,1.2),(7.4,-3.9,.09)), height=.94)
    m.stroke((1.9,.2,.16), ((3.2,.9,.26),(5.6,.2,.31),(6.4,-1.7,.06)), height=-.31)
    m.boss(0, .1, 1.36, 4.8, 1.26)
    m.boss(0, 3.1, 2.28, 1.36, .9)
    m.boss(1.36, 3.63, .62, .38, -.6, -.35)
    m.boss(0, 6.5, 3.55, 1.6, .36)
    m.boss(1, 5.78, 2.2, .63, .48, .2)
    m.boss(0, 7.18, 2.35, .73, .46)
    m.stroke((0,6.4,.29), ((1,6,.24),(2,6.48,.29),(3.33,6.21,.1)), height=-.63)
    # Temple scrolls and swept, individually chased flight feathers.
    m.stroke((7,-3,.78), ((9,-8,1.65),(16,-8,1.54),(15,-3.4,1.15)),
             ((14,.1,1.1),(10,.1,.95),(11.7,-2.7,.54)), height=.98)
    for i in range(5):
        m.stroke((7.3-i*.55, 1+i*2.6, .32),
                 ((12, 8+i*1.8, 2.1), (20-i, 1+i*3.9, 1.4), (25-i*2.1, -9+i*6.3, .04)),
                 height=1.06-i*.06)
    m.stroke((8.2,-3.8,.55), ((12,-9,1.55),(19,-4,1.67),(23.4,-11.8,.06)), height=1.05)
    m.stroke((7,-4,.8), ((8,-9,1.42),(13,-11,1.83),(16,-14,.06)), height=.84)
    m.boss(10.8, -3.9, 2.27, 2.27, .8)
    # Fleurons on the brow, with incised central veins.
    for i in range(3):
        x = i*3.2
        m.stroke((x,-6+i*.5,.44), ((x,-10,2.1),(x*1.22,-12,1.76),(x*1.65,-19+i*2.12,.04)), height=1.08)
        m.stroke((x,-7+i*.5,.1), ((x,-10,.28),(x*1.22,-12,.18),(x*1.56,-16+i*2.1,.05)), height=-.35)
    m.boss(0,-6.8,1.55,1.68,.93)


def emboss_ball(m, name):
    # Raise the broad forms on the round mesh so they also read in
    # silhouette and mouse picking. The shader supplies the finer slopes.
    data = bytearray((ART / 'Tama.mesh').read_bytes())
    count = int.from_bytes(data[:4], 'little')
    xyz = np.frombuffer(data, '<f4', count*6, 4).reshape(-1,6)[:,:3]
    x,y,z = xyz.T
    r = np.linalg.norm(xyz, axis=1)
    u = .5 + (np.arctan2(x,z)-.56)*3/(2*pi)
    v = .5 - np.arctan2(y,np.hypot(x,z))/pi
    form = gaussian_filter(m.h, (.62/m.dv, .62/m.du), mode=('nearest','wrap'))
    relief = map_coordinates(form, [v*N-.5, u*N-.5], order=1, mode='grid-wrap')
    # Leave the cord outlet and spike bore untouched.
    raised = np.clip((r-29.8)*5,0,1) * np.clip((np.hypot(x,z)-12)/3,0,1)
    xyz *= (1 + .62*relief*raised/r)[:,None]
    (ART / f'{name}Tama.mesh').write_bytes(data)


def ball():
    m = Relief(2*pi*30/3, -15*pi, 15*pi)
    # Pointed armour panels outlined by a double-cut ogee and a studded border.
    m.collar(-29, 2.35, 9, 1.36)
    m.collar(29, 2.35, 9, 1.36)
    for d, depth in ((-1.35,-.35),(0,.69),(1.3,-.32)):
        m.stroke((0,-24-d,.44), ((8,-16-d,.91),(23+d,-23,.79),(26+d,-5,.67)),
                 ((30+d,12,.71),(10,16+d,.82),(0,25+d,.49)), height=depth)
    mask(m)
    # Coiled foliage under the chin and in the spandrels.
    m.stroke((0,22,.15), ((.8,18,1.2),(10,18,1.3),(8.8,13.9,.82)),
             ((8,11,.78),(4.2,12,.77),(5.4,14.6,.83)), height=1.05)
    m.stroke((0,12,.5), ((0,14,1.82),(1,16,.83),(0,18,.06)), height=.92)
    m.stroke((12,-10,.12), ((26,-13,1.2),(18,-20,1.04),(16,-15.3,.74)), height=.86)
    m.stroke((29,14,.17), ((28,2,1.12),(23,14,1.2),(20,18,1.2)),
             ((17,24,1.2),(28,24,.94),(24,19,.66)), height=.78)
    m.stroke((2,-24,.12), ((10,-19,.55),(11,-27,.76),(6,-23.3,.44)), height=.6)
    m.stroke((27,-7,.17), ((23,-18,.76),(30,-22,.87),(30,-16,.57)),
             ((30,-13,.52),(28,-13.5,.44),(28.7,-16,.18)), height=.78)
    for x,y in ((0,24.3),(13,-21),(23,-19),(13,20)):
        m.boss(x,y,1.21,1.21,.94)
    for y in (-35,35):
        m.rule(y, .67,.5)
        m.rule(y-1.3,.27,-.29)
    return m


def handle():
    m = Relief(2*pi*8.8/3, -50, 110)
    # Three tall lancets with a flory cross and a recessed centre line.
    for d,depth in ((0,.55),(-1,-.24)):
        m.stroke((0,18-d,.4), ((10+d,28,.55),(10+d,60,.5),(0,72+d,.38)), height=depth)
    m.stroke((0,22,.1), ((0,32,2.1),(0,51,.61),(0,66,.08)), height=.78)
    m.stroke((.1,33,.47), ((3,34,1.25),(4.4,30,1.33),(5.3,35,.38)),
             ((6,40,.59),(3,40,.91),(3.6,37,.34)), height=.83)
    m.stroke((0,30,.1), ((0,39,.34),(0,46,.25),(0,59,.05)), height=-.48)
    m.boss(0,33,1.32,1.95,.96)
    m.stroke((1,53,.21), ((5,56,1.15),(7,41,1),(3.4,44,.66)),
             ((2,45,.48),(3.8,49,.58),(4,46,.44)), height=.63)
    m.stroke((.6,65,.09), ((3.8,59,.67),(5.2,53,.81),(2,56,.41)), height=.69)
    m.stroke((0,24,.12), ((3.6,26,1.07),(3.5,31,.76),(1.8,29,.51)), height=.62)
    m.stroke((8.6,29,.14), ((7,23,.57),(8.9,22,.85),(7.5,19,.13)), height=.74)
    m.collar(78.6, 2, 5, .86)
    m.collar(106, 2.28, 6, .78)
    for x in (0, 6.1):
        m.stroke((x,83,.16), ((x-3,89,.68),(x-4,95,.74),(x,102,.25)), height=.48)
        m.stroke((x,83,.16), ((x+3,89,.68),(x+4,95,.74),(x,102,.25)), height=.48)
        m.boss(x, 93, 1.24, 4, .72)
    for y in (-19,-23,-38):
        m.rule(y,.6,.28)
        m.rule(y+1,.38,-.25)
    return m


def cups():
    m = Relief(2*pi*17/6, -35, 35)
    # Opposed scrolls sweeping from the hub to the riveted rims.
    m.y = abs(m.y)
    m.stroke((0,6,.3), ((.1,16,1.52),(7.1,11,1.28),(6,20,.96)),
             ((5,26,.77),(1.1,23,.76),(3.1,20,.72)), height=.88)
    m.stroke((0,14,.26), ((0,20,1.58),(3,23,1.21),(0,27,.13)), height=.76)
    m.stroke((0,8,.2), ((4,13,.35),(9,7,.44),(8,25,.18)), height=-.35)
    m.rule(27,.37,-.29)
    m.collar(32, 2, 5, .89)
    m.boss(0,0,4.1,4.1,.52)
    m.boss(0,0,3.2,3.2,-.62)
    m.boss(0,0,1.93,1.93,.8)
    m.stroke((0,6,.2), ((3.1,6,.71),(5,3,.62),(6.4,0,.2)), height=.61)
    m.stroke((2.8,12,.24), ((7,14,.71),(8,6,.76),(5.8,8,.56)), height=.58)
    m.h[:N//2] = m.h[N//2:][::-1]
    return m



def star(m, x, y, width, height, depth):
    # A four-pointed star with curved sides and a faceted centre.
    r = np.sqrt(abs(m.x-x)/width) + np.sqrt(abs(m.y-y)/height)
    m.h += depth*np.clip(1.35-r, 0, 1)**.8
    m.h -= .21*depth*np.exp(-((r-1.31)/.11)**2)


def morning_star(m):
    # Four long, folded points and four shorter ones. Recess the outline
    # so the white-on-white facets read even when facing the light.
    x, y = m.x, abs(m.y)
    vertical = np.sqrt(y/17.6) + np.sqrt(x/10.2)
    horizontal = np.sqrt(x/13.1) + np.sqrt(y/10.2)
    diagonal = np.sqrt((x+y)/15.5) + np.sqrt(abs(x-y)/9.5)
    edge = np.minimum(np.minimum(vertical, horizontal), diagonal)
    m.h += 2.45*np.clip(1.14-edge, 0, 1)**.86
    m.h -= .39*np.exp(-((edge-1.14)/.066)**2)

    # Engraved concentric arcs pass behind the star.
    r = np.hypot(x, y)
    field = np.clip((edge-1.14)*7, 0, 1)
    m.h += field*(.68*np.exp(-((r-13.4)/.59)**2)
                  - .32*np.exp(-((r-14.6)/.33)**2)
                  - .28*np.exp(-((r-12.25)/.34)**2))
    angle = np.arctan2(y,x)
    rays = np.maximum(0, np.cos(24*angle))**1.4
    m.h += .65*field*rays*np.exp(-((r-8.7)/2.6)**2)
    m.h += .45*field*rays*np.exp(-((r-16)/1.27)**2)
    m.h -= .52*np.exp(-((r-2.82)/.42)**2)
    m.boss(0,0,2.3,2.3,1.08)


def angelic_ball():
    m = Relief(2*pi*30/3, -15*pi, 15*pi)
    for y in (-30,30):
        m.collar(y, 1.99, 12, .99)
    morning_star(m)

    # Swept plumes follow the arc of the medallion, leaving open space
    # between panels for a small constellation.
    m.stroke((.4,24,.16), ((15,17,.74),(20,10,.73),(21,-6,.1)), height=.66)
    for i in range(5):
        x, y = 4.3+6.4*i-.68*i*i, 21.8-3*i-.66*i*i
        m.stroke((x,y,.13), ((x+5-i*.8,y-1,1.54),(x+11-i*1.9,y-1.8-i*1.7,1.7),
                             (x+14-i*2.8,y-5.3-i*1.8,.045)), height=.91)
    m.stroke((1.8,-23,.17), ((13,-17,1.13),(18,-17,.54),(21,-7,.07)), height=.77)
    m.stroke((5,-24,.1), ((17,-21,.8),(19,-17,.77),(23,-13,.16)), height=.57)
    for x,y,s in ((0,24.3,1.38),(0,-24.1,1.35),(23,-20,1.77),(27,9,1.66),(26,-4,2.6)):
        star(m,x,y,s,s*1.23,.87)
    for x,y in ((18,-23),(27,-14),(29,2),(20,22),(25,17)):
        m.boss(x,y,.79,.79,.56)
    return m


def angelic_handle():
    m = Relief(2*pi*8.8/3, -50, 110)
    # A long feathered lancet, crowned with a morning star.
    m.stroke((0,17,.2), ((11,28,.6),(10,55,.58),(0,72,.26)), height=.49)
    star(m,0,27,3.95,6.5,1.03)
    for i in range(6):
        y = 38+4.85*i
        reach = 6.3 - .16*(i-2)**2
        m.stroke((.25,y,.25), ((reach*.61,y-2,1.29),(reach,y-5,1.46),
                                (reach,y-8.4,.09)), height=.98)
    m.stroke((0,34,.09), ((0,39,.58),(0,54,.76),(0,67,.05)), height=.62)
    m.collar(78.6,2,6,.76)
    m.collar(106,2.28,8,.75)
    for x in (0,6.14):
        star(m,x,92,2.28,6,.92)
        m.stroke((x,83,.14), ((x-3,88,.5),(x-4,95,.59),(x,102,.21)), height=.53)
        m.stroke((x,83,.14), ((x+3,88,.5),(x+4,95,.59),(x,102,.21)), height=.53)
    for y in (-18,-21,-38):
        m.rule(y,.52,.27)
        m.rule(y+1,.32,-.18)
    return m


def angelic_cups():
    m = Relief(2*pi*17/6, -35, 35)
    m.y = abs(m.y)
    m.collar(32, 2, 6, .81)
    star(m,0,0,4.4,5,.97)
    m.stroke((0,7,.17), ((0,13,.88),(0,21,.66),(0,28,.09)), height=.63)
    for i in range(4):
        y = 7 + 4.1*i
        m.stroke((.54,y,.2), ((4,y+2,1.41),(6.7,y+4,1.53),(6.95-i*.7,y+8,.04)), height=.98)
    m.stroke((0,5,.12), ((6,9,.59),(10,12,.53),(8,26,.12)), height=.43)
    m.rule(28,.32,-.25)
    m.h[:N//2] = m.h[N//2:][::-1]
    return m


def export(name, ken, crosspiece, tama):
    emboss_ball(tama, name)
    data = ken.bake() + crosspiece.bake() + tama.bake()
    (ART / f'{name}.relief').write_bytes(zlib.compress(data, 9, wbits=-15))


if __name__ == '__main__':
    export('Gothic', handle(), cups(), ball())
    export('Angelic', angelic_handle(), angelic_cups(), angelic_ball())
