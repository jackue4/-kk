"""Rebuild the playable southern bay, stored apart from the old city & life packages."""
from roads import ground, crossings, local_map, lane_image
from blocks import apartments
from lots import compose
from bridges import connect
from landmarks import markers
from mesh import City
from traffic import graph
from hb_props import furniture,public_space
from hb_rail import build as rail
from shore import apron, START, lighthouse, sailing
import bounce
import understory
import parks
from concourse import pedestrian
import crowns
import avenue
import motorcourt
from settle import settle


def generate():
    city=City()
    R,dist,other,park,closest,lots,roof,occ,h=compose(True)
    ground(city,h)
    crossings(city,R,h,dist,other,park,closest)
    spans=connect(city,h)
    apartments(city,lots,h,dist)
    crowns.build(city,lots,h)
    markers(city,lots)
    furniture(city)
    public_space(city,R,h,dist,other,park,roof)
    graph(city,R,dist,roof,h)
    rail(city,R,h,dist,other,roof)
    avenue.build(city,R,h,dist,other,roof)
    pedestrian(city,h,dist,roof)
    hf=apron(city,h)
    lighthouse(city,hf)
    sailing(city,hf)
    parks.build(city,R,h,dist,roof,park)
    motorcourt.build(city,R,h,dist,park,roof)
    bounce.bake(city,lots,h)
    lane_image(R,city.trace)
    # SCN-11：base 常驻，mid 近一些，fine 只有电脑画；far 是整栋替换的远景，不参与
    print('settle',settle([city.geo[k] for k in ('base','mid','fine')]))
    for g in city.protos.values():settle([g],carve=False)
    city.write(hf,START)
    local_map(dist,park,lots,spans,hf)
    understory.bake()
    return city


if __name__=='__main__':
    generate()
