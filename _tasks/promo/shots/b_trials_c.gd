extends "res://_tasks/promo/shots/b_trials.gd"
## b_trials 后半的补拍：焚天火劫（黄枫谷）、裂空雷劫（血色禁地）换到前面十来米的位置再渡一遍（第一遍近处有树挡了一部分画面）。片段 b_trial_4b / b_trial_6b

func arg(key: String, def := "") -> String:
	match key:
		"set":
			return "b"
		"only":
			return "4,6"
		"shift":
			return "1"
		"sfx":
			return "b"
	return super.arg(key, def)
