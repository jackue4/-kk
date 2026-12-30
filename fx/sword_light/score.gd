extends RefCounted
## Time values inside the score use the 30 Hz motion frames in the supplied capture.
## Externally use seconds. The first exposure is held by the player until frame 56.
const SOURCE_DURATION := 6.88363333
const SOURCE_OFFSET := 1.418
const BLACK_OUT := (198.-SOURCE_OFFSET)/30.
const FIRST := 54.
const LAST := 203.
const DURATION := (LAST-FIRST)/30.
const TITLES := ["鎏金","紫电","萤雷","流火","霓虹","极光","冰棱","夜弦"]
const STARTS := [55,78, 96,99,102,106,112,115,118,126, 131,134,137,141,147,150,153,161, 165,168,171,175,181,184,187]
const GESTURES := [0,1, 2,3,4,5,6,7,8,9, 2,3,4,5,6,7,8,9, 2,3,4,5,6,7,8]
const LIFE := [16.3,15.8,10.3,12.3,10.2,10.9,9.4,10.1,11.4,9.1]
# Normalised station reached on the first visible frame and on the accented frame.
const LEAD := [.29,.30,.41,.275,.376,.282,.477,.288,.372,.381]
const CUT := [.6666667,.70,.8333333,.70,.80,.70,.8,.80,.8,.80]
const SECTIONS := [Vector2(54.,203.),Vector2(54.,95.),Vector2(95.,130.5),Vector2(130.5,164.5),Vector2(164.5,199.)]

static func frame(seconds: float, recording: bool) -> float:
	if recording:
		var f:=maxf(56.,seconds*30.+SOURCE_OFFSET)
		return 203. if f>=194. else f
	return FIRST+30.*seconds

static func when(index: int, recording: bool=false) -> float:
	if recording: return (float(STARTS[index])+1.-SOURCE_OFFSET)/30.
	return (float(STARTS[index])+1.-FIRST)/30.

static func life_of(index: int) -> float:
	return LIFE[GESTURES[index]]

static func state(index: int, age: float, hard: bool) -> Vector4:
	var move:int=GESTURES[index]
	var age01:=clampf((age-1.)/(float(LIFE[move])-1.),0.,1.)
	var tip:=.895 if hard else float(CUT[move])
	var lead:=.36 if hard else float(LEAD[move])
	var head:float
	if age<0.:
		head=lead*smoothstep(-.64,.06,age)
	elif age<=1.:
		head=lerpf(lead,tip,age)
	else:
		head=lerpf(tip,1.,age01*(1.25-.25*age01))
	var early:=smoothstep(-.62,.97,age)
	var a:=.88+early*.12
	var remain:=1.-smoothstep(.69,1.,age01)
	return Vector4(head,age01,a*remain,early)
