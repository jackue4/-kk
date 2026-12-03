extends "res://_tasks/promo/shots/b_trials.gd"
## b_trials 的后半：焚天火劫 → 化神、五行雷劫 → 炼虚、裂空雷劫 → 合体

func arg(key: String, def := "") -> String:
	if key == "set":
		return "b"
	return super.arg(key, def)
