extends "layer.gd"
## Local -Z is the attack direction, origin is on the ground below the hilt.
## Reuse via play(), stop(), or sample_at(time_in_seconds).
signal struck
signal detonated

const SWING := 3.67
const TOUCH := SWING+.56
const ENDPOINT := 4.46
const BURST := ENDPOINT+.56
@export_range(5.,45.,.1) var reach := 19.
@export_range(.1,5.,.01) var hilt_height := 1.2
@export var impact_frames := true
@export_range(.25,2.5,.01) var flame_speed := 1.
## Strength of the curved spark fountains at the strike point.
@export_range(0.,1.6,.01) var jet_strength := 1.
## Additional blast while the pillar is still at full height. Zero skips this blast.
@export_range(0.,1.25,.01) var reignition := 1.

func _enter_tree() -> void:
	$Ignition.random_seed = random_seed
	$Downstroke.random_seed = random_seed+1
	$Cataclysm.random_seed = random_seed+2
	$Downstroke.reach = reach
	for part in [$Ignition,$Downstroke,$Cataclysm]:
		part.detail = detail
		part.lazy = true

func _build() -> void:
	duration = ENDPOINT+3.81

func _sample(t: float) -> void:
	# 后两段在蓄力的空当里先建好，三段不挤在同一帧
	if t > 1.1:
		$Downstroke.prepare()
	if t > 2.0:
		$Cataclysm.prepare()
	$Ignition.light_strength = light_strength
	$Downstroke.light_strength = light_strength
	$Cataclysm.light_strength = light_strength
	$Ignition.energy = energy
	$Ignition.flame_speed = flame_speed
	$Ignition.impact_frames = impact_frames
	$Ignition.hilt_height = hilt_height
	$Ignition.sample_at(t)
	$Downstroke.hilt_height = hilt_height
	$Downstroke.energy = energy
	$Downstroke.reach = reach
	$Downstroke.sample_at(t-SWING)
	$Cataclysm.position = Vector3.FORWARD*reach
	$Cataclysm.energy = energy
	$Cataclysm.jet_strength = jet_strength
	$Cataclysm.reignition = reignition
	$Cataclysm.impact_frames = impact_frames
	$Cataclysm.sample_at(t-ENDPOINT)

func _process(delta: float) -> void:
	if not playing:
		return
	var next := elapsed+delta*speed
	if elapsed < TOUCH and next >= TOUCH:
		struck.emit()
	if elapsed < BURST and next >= BURST:
		detonated.emit()
	super._process(delta)
