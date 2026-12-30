"""Resolve only approved unmarked surface swatches from the supplied folder.

Index pairs by the material binding, the export path and the layer table. Do
not guess by relative position in a changing directory. No mesh, screenshot,
advert, character or object placement is an input. This is an offline tool.
"""
from elevation import ART, CACHE
from pathlib import Path
import collections
import json
import os
import re
import numpy as np

ROOT = Path(os.getenv('HARBOUR_SWATCHES', 'H:/二次元游戏资源'))
LIB = ROOT/'材质与渲染'
SRC = LIB/'PBR材质/textures'
# Keep layer numbers stable. The shader uses the first 64 for pigments and
# 64..127 for matching relief, grain and metal. Select by filename, never glob.
PALETTE = [
    ("avenue","T_Bridge_Asphalt_01_D_5d1872af.png"),
    ("asphalt_patch","T_concrete_damage_colony_D_8201bb67.png"),
    ("shuttered_concrete","T_ConcreteWall03_BC_12ca2f22.png"),
    ("plain_concrete","T_ConcreteFloor_D_a032115d.png"),
    ("cast_panel","T_XL_HouseWall_03_D_9ffad1f8.png"),
    ("cherry_brick","T_XL_HouseWall_01_38a77dee.png"),
    ("soft_brick","T_Eibon_brickswall_D_b2f8a941.png"),
    ("white_tile","T_XL_HouseWall_01_01_3fb64ea5.png"),
    ("blue_tile","T_XL_HouseWall_07_01_D_5e6f530b.png"),
    ("fluted_tile","T_XL_HouseWall_22_D_dc05db62.png"),
    ("fairface","T_trinitas_ConcreteWall_01_D_f3e3938f.png"),
    ("ivory_enamel","T_StorageTankMetalic_D_4e7a88be.png"),
    ("granite_panel","T_PanelPlain05_D_0f2642fb.png"),
    ("black_marble","T_Marble_06_D_d864d476.png"),
    ("limestone","T_Bank_Wall_01_D_f3034160.png"),
    ("fieldstone","T_Beach_ConcreteStair_01_D_9ab8ed93.png"),
    ("slate_paver","T_redCrossBrick01_D_fd5a1d03.png"),
    ("clay_paver","T_redCrossBrick_D_d6431737.png"),
    ("crossing_mosaic","T_CR_RoadTile07_D_ae1d6cc9.png"),
    ("flagstone","T_drawcards_Floor_tiles_D_afda0971.png"),
    ("porcelain","T_marbleFloor2_D_501b8dd2.png"),
    ("temple_paving","T_Castle_Ground02_D_ea82db9c.png"),
    ("moss_paving","T_Castle_Wall01_D_2cd04b89.png"),
    ("tiled_wall","T_CR_WallTiles01_D_d1abec9e.png"),
    ("meadow","T_landscape_grass_D_7f5a42cd.png"),
    ("moss","T_landscape_moss_D_b66645bc.png"),
    ("soil","T_landscape_dirt_D_000e082d.png"),
    ("litter","T_landscape_FallenLeaf01_D_50db9875.png"),
    ("cliff","T_landscape_hillstone_D_62011df3.png"),
    ("sand","T_landscape_sand_D_8d58217d.png"),
    ("embankment","T_WC_StoneWall_D_c10536e5.png"),
    ("shingle","T_cobblestone_D_709edaa3.png"),
    ("walnut","T_OldWoodenBroad_01_D_92588bf7.png"),
    ("cedar","T_Eibon_Wood02_D_b2b87579.png"),
    ("vertical_board","T_HouseA_wall_12_D_5d0a063d.png"),
    ("cedar_deck","T_woodWall_D_c934812e.png"),
    ("charcoal_roof","T_HouseC_Roof_02_D_267335af.png"),
    ("persimmon_roof","T_HouseC_Roof_03_D_bb4afc7b.png"),
    ("seamed_metal","T_Sterry_Wall02_D_291d0fd2.png"),
    ("oxblood_seam","T_RoofMetal_D_4589685f.png"),
    ("grille","T_DirectorOffice_HoleMetal_01_D_d0afdcfe.png"),
    ("old_tread","T_MetalFloor_01_Rusted_D_530b6035.png"),
    ("weathered_steel","T_Metals_01_BC_eb25a354.png"),
    ("bottle_enamel","T_RoofFloor01_D_a1a19965.png"),
    ("vermilion","T_Bridge_MetalRed_01_D_26ba9970.png"),
    ("shrine_cypress","T_Taozhai_wood_01_D_1c75f761.png"),
    ("stucco","T_SchoolWall_02_D_ac806397.png"),
    ("linen","T_Cloth_01_D_77dc1e6b.png"),
    ("glazing","T_HouseC_Glass_01_D_1a88621c.png"),
    ("carbon_brick","T_WWE_Wall01_D_820981ea.png"),
    ("slate_panel","T_Marble_07_D_a7d7beac.png"),
    ("coin_mosaic","T_PukaLand_Floor_02_D_5baa0466.png"),
    ("satin_tiles","T_XL_HouseWall_24_D_d9a66466.png"),
    ("tar_roof","T_WWE_Ground01_D_3cee792d.png"),
    ("powder_coat","T_trinitas_ChairMetal_01_D_794d7b0f.png"),
    ("lawn","T_grassLawn_D_ee33d5a6.png"),
    ("maple","T_landscape_FallenLeaf02_D_6ca0c0c3.png"),
    ("mixed_grass","T_landscape_grassLeaf_D_97493f4d.png"),
    ("terracotta","T_CR_RoadTile06_D_77defacd.png"),
    ("steel_tread","T_MetalFloor_01_D_685598fa.png"),
    ("woven_brass","T_HilltopVillas_Metal_01_D_4a2f908b.png"),
    ("concrete_blocks","T_trinitas_ConcreteWall_09_D_b5dd29d5.png"),
    ("chalk","T_Concrete_03_BC_910405c4.png"),
    ("blue_glaze","T_CeramicTile_01_D_b9ea9aac.png"),
]


def scan_layers():
    meta = json.loads((LIB/'PBR材质/materials.json').read_bytes())
    ts = [t for t in meta['textures'] if t.get('file')]
    files = {t['path']: t['file'] for t in ts}
    by_file = collections.defaultdict(list)
    for t in ts:
        by_file[t['file']].append(t)
    layers = json.loads((ROOT/'城市与地形_第3轮全量/数据/terrain/layers.json').read_bytes())['layer_textures']
    soils = {v['base_color']: (name, v['normal']) for name,v in layers.items()}
    siblings = collections.defaultdict(list)
    want = dict((f,i) for i,(_,f) in enumerate(PALETTE))
    for record in meta['materials']:
        entries = {k:files[v['texture']] for k,v in record.get('textures',{}).items()
                   if v.get('texture') in files}
        for k,f in entries.items():
            if f in want:
                siblings[f].append((record,k,entries))
    result = []
    for index,(name,base) in enumerate(PALETTE):
        objs = by_file[base]
        assert objs, base
        stem = re.sub('(_D|_BC)$','',objs[0]['name'],flags=re.I)
        matches = [(record,k,tex) for record,k,tex in siblings[base] if not k.startswith('T_sRGB')]
        ref_set = {f for _,_,tex in matches for f in tex.values()}
        root_paths = {x['path'].rsplit('/',1)[0] for x in objs}
        rec = dict(index=index, usage=name, base=base, source_pixels=[objs[0]['width'],objs[0]['height']],
                   base_sha1=objs[0]['sha1'], references=len(matches))
        for kind,suffixes in [('normal',['N','Normal']),('packed',['MRA','ORM','ARM','RMA','MR'])]:
            candidates = []
            for t in ts:
                a,_,b = t['name'].rpartition('_')
                if a.lower()!=stem.lower() or b.upper() not in suffixes or not t['file'].endswith('.png'):
                    continue
                same = t['path'].rsplit('/',1)[0] in root_paths
                if same or t['file'] in ref_set:
                    candidates.append((int(same)*2+int(t['file'] in ref_set),t['file'],b.upper()))
            if candidates:
                _,f,order = max(candidates)
                rec[kind]=f
                if kind=='packed':
                    rec['channels']=order
        if base in soils:
            rec['soil'],rec['normal']=soils[base]
        if matches:
            material,param,_=max(matches,key=lambda m:m[0].get('used_by_mesh_count',0))
            rec['reference']=material['path']
            rec['slot']=param
            rec['values']={k:v for k,v in material.get('scalars',{}).items() if
                k in ['Specular','RoughnessMax','RoughnessMin','Metallic','Normal Intensity','NormalStrength','Tiling']}
        result.append(rec)
    assert len(want)==64
    print('surface records',len(meta['materials']),'swatches',len(want),'normals',sum('normal' in v for v in result),
          'channels',collections.Counter(v.get('channels') for v in result))
    return result


def light_study():
    folder = LIB/'光照与渲染'
    scene = json.loads((folder/'render-setup.json').read_bytes())['level']['lighting_render_exports']
    tags = {'DirectionalLightComponent': ['LightColor','Intensity','SpecularScale','IndirectLightingIntensity','CloudShadowStrength','BloomTint','DynamicShadowDistanceMovableLight'],
            'ExponentialHeightFogComponent':['FogInscatteringLuminance','FogDensity','FogHeightFalloff','DirectionalInscatteringLuminance','SecondFogData'],
            'SkyLightComponent':['LightColor','Intensity'],
            'Ultra_Dynamic_Sky_HT_C':['Cloud Shadows Intensity When Sunny','Cloud Shadows Softness When Sunny','Cloud Dark Color (Night)','Sun Shader Intensity']}
    state = {q['name']:{k:v for k,v in q['json'].get('Properties',{}).items() if k in tags[q['type']]}
             for q in scene if q['type'] in tags}
    samples=collections.defaultdict(list)
    for line in (folder/'lights.jsonl').open('r',encoding='utf-8-sig'):
        row=json.loads(line)
        k=row['type']
        if k not in ('PointLightComponent','SpotLightComponent','RectLightComponent'):
            continue
        t=row['json'].get('Properties',{})
        rad=t.get('AttenuationRadius')
        if rad and 40<rad<16000:
            samples[k+'_radius_m'].append(rad*.01)
        if 'OuterConeAngle' in t:
            samples[k+'_angle'].append(t['OuterConeAngle'])
        col=t.get('LightColor',{})
        if col.get('R',0)>col.get('B',0)+20:
            samples[k+'_warm'].append([col[z] for z in 'RGB'])
        if col.get('B',0)>col.get('R',0)+20:
            samples[k+'_cool'].append([col[z] for z in 'RGB'])
    for k,x in sorted(samples.items()):
        state[k]=dict(n=len(x),quartiles=np.round(np.quantile(x,[.25,.5,.75],axis=0),3).tolist())
        print(k,len(x),state[k]['quartiles'][1])
    return state


if __name__=='__main__':
    CACHE.mkdir(exist_ok=True,parents=True)
    data={'swatches':scan_layers(),'light_study':light_study()}
    (CACHE/'surface-index.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf8')
