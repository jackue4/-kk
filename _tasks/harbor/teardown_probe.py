"""Local display and render teardown control. No game resources or autoloads.

Run serially from 游戏源码. The temporary project uses the same hidden runner,
driver, AA and sun settings as the current client. Keep the raw diagnostic
stderr next to the summary to distinguish renderer shutdown from map exits.
"""
from pathlib import Path
import json, sys, subprocess, tempfile, re

PROJECT = '''config_version=5
[application]
config/name="ShibuyaRendererCheck"
[rendering]
anti_aliasing/quality/msaa_3d=2
lights_and_shadows/directional_shadow/soft_shadow_filter_quality=3
'''
SCENE = '''[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://sample.gd" id="1"]
[node name="Sample" type="Node3D"]
script = ExtResource("1")
'''
SCRIPT = '''extends Node3D

func _ready() -> void:
	var mode:=OS.get_cmdline_user_args()[0]
	var cam:=Camera3D.new()
	add_child(cam)
	cam.position=Vector3(0.,1.,4.)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	if mode!="bare":
		var box:=MeshInstance3D.new()
		box.mesh=BoxMesh.new()
		add_child(box)
		var sun:=DirectionalLight3D.new()
		sun.shadow_enabled=true
		sun.rotation_degrees=Vector3(-48.,26.,10.)
		add_child(sun)
		var sky:=Sky.new()
		sky.sky_material=ProceduralSkyMaterial.new()
		var env:=Environment.new()
		env.background_mode=Environment.BG_SKY
		env.sky=sky
		env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
		cam.environment=env
		if mode in ["effects","probe","reflect"]:
			env.glow_enabled=true
			env.ssr_enabled=true
			env.ssao_enabled=true
		if mode in ["probe","reflect"]:
			var mirror:=ReflectionProbe.new()
			mirror.size=Vector3(60.,36.,50.)
			mirror.update_mode=ReflectionProbe.UPDATE_ONCE
			add_child(mirror)
		if mode=="reflect":
			var vp:=SubViewport.new()
			vp.size=Vector2i(450,240)
			vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			add_child(vp)
			var other:=Camera3D.new()
			other.environment=env
			other.position=cam.position
			vp.add_child(other)
	for i in 52:
		await get_tree().process_frame
	print("[control] ",mode," ",RenderingServer.get_current_rendering_method()," cam ",cam.current)
	get_tree().quit()
'''

def run():
    out=Path('_shots/zero_map')
    out.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='shibuya-empty-') as scratch:
        root=Path(scratch)
        for name,body in [('project.godot',PROJECT),('sample.gd',SCRIPT),('sample.tscn',SCENE)]:
            (root/name).write_text(body,encoding='utf8')
        record={}
        for mode in sys.argv[1:] or ('bare','day','effects','probe','reflect'):
            assert re.fullmatch('[a-z]+',mode)
            base=str(out/mode)
            cmd=[sys.executable,'-B','_tasks/trailer/run_hidden.py',str(root),base,
                 '--verbose','--fixed-fps','60','--resolution','896x504',
                 '--quit-after','100','res://sample.tscn','--',mode]
            r=subprocess.run(cmd,text=True,capture_output=True,errors='replace')
            err=Path(base+'_err.txt').read_text('utf8',errors='replace')
            msg=Path(base+'_out.txt').read_text('utf8',errors='replace')
            assert 'exit 0 ' in r.stdout and '[control] '+mode+' forward_plus cam true' in msg and 'ERROR:' not in err,(r,err[-1000:],msg[-500:])
            record[mode]=[s for s in err.splitlines() if 'leak' in s.lower()]
            print(mode,record[mode],flush=True)
        (out/'summary.json').write_text(json.dumps(record,indent=2),encoding='utf8')

if __name__=='__main__':run()
