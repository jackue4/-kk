/* PF-85 网页采样读数。仅在探针页加载，直接读引擎登记表，避免把累计分配当成常驻。 */
(function () {
	"use strict";
	const script = document.currentScript;
	const mode = script.dataset.mode;
	const stages = [
		["hall", "大厅就绪"],
		["combo", "大厅连招后"],
		["shibuya", "涩谷进图后"],
		["boss", "涩谷交战后"],
		["return", "回大厅后"],
	];
	const labels = new Map();
	const tracks = new Map();
	const marks = [];
	const storageKey = "pf85.last." + mode;
	const musicNames = ["hub", "explore", "battle"];
	let read = null;

	// 分包歌曲也走音乐总线，不能混入超出一兆的短音效统计。
	function isMusic(row) {
		const path = row.path || "";
		return path.startsWith("res://assets/audio/bgm/") || path.startsWith("res://content/common_bgm_");
	}

	function snapshot(stage) {
		const state = read && read();
		if (!state || !state[0] || !state[1]) {
			return null;
		}
		const [registry, context] = state;
		const rows = [];
		for (const [id, sample] of registry) {
			// 仅读浏览器给出的形状；探针若保留 AudioBuffer 本身，会妨碍回收。
			const buffer = sample._audioBuffer;
			if (buffer) {
				const frames = buffer.length;
				const channels = buffer.numberOfChannels;
				const rate = buffer.sampleRate;
				rows.push({
					id, path: labels.get(id) || null, frames, channels, rate,
					seconds: frames / rate, bytes: frames * channels * 4,
				});
			}
		}
		rows.sort((a, b) => b.bytes - a.bytes || a.id.localeCompare(b.id));
		const bytes = rows.reduce((sum, row) => sum + row.bytes, 0);
		const game = window.__xxmem_game;
		return {
			stage, elapsed_ms: Math.round(performance.now()), context: context.state,
			sample_rate: context.sampleRate, count: registry.size, bytes, mib: bytes / 1048576,
			unreadable: registry.size - rows.length, unlabelled: rows.filter(row => !row.path).length,
			level: game && (game.lv ?? game.level_id ?? null),
			bgm: rows.filter(row => isMusic(row)),
			over_1_mib_sfx: rows.filter(row => row.bytes > 1048576 &&
				!isMusic(row)),
			top20: rows.slice(0, 20),
		};
	}

	function result() {
		const music = Object.fromEntries(tracks);
		const complete = marks.length === stages.length;
		const audioRunning = marks.length > 0 && marks.every(mark => mark.context === "running");
		const streaming = musicNames.every(name => music[name]?.stream && !music[name].registered) &&
			marks.every(mark => mark.bgm.length === 0);
		const sampleControl = musicNames.every(name => music[name]?.registered && !music[name].stream) &&
			marks.some(mark => mark.bgm.length > 0);
		const expectedMusic = mode === "bgm-sample" ? sampleControl : streaming;
		return {
			mode, complete, ok: complete && audioRunning && expectedMusic &&
				marks.every(mark => mark.unreadable === 0 && mark.count > 0),
			streaming, sampleControl, music, marks,
			user_agent: navigator.userAgent, viewport: [innerWidth, innerHeight], dpr: devicePixelRatio,
		};
	}

	function mark(stage) {
		const next = stages[marks.length];
		const shot = next && next[0] === stage && snapshot(stage);
		if (!shot || shot.context !== "running" || shot.count === 0) {
			return null;
		}
		marks.push(shot);
		const line = (marks.length === stages.length ? "PF85 RESULT " : "PF85 SNAPSHOT ") +
			JSON.stringify(marks.length === stages.length ? result() : shot);
		try { localStorage.setItem(storageKey, JSON.stringify(result())); } catch (error) { /* 仍可取控制台结果 */ }
		console.log(line);
		return shot;
	}

	window.__pf85 = {
		attach(reader) { read = reader; },
		label(id, path) { labels.set(id, path); },
		music(name, id, stream) {
			// 两首大厅曲留在主包，其余与音乐调度器共用按曲名分包的路径。
			const dir = name === "hub" || name === "hub_night"
				? "res://assets/audio/bgm/" : "res://content/common_bgm_" + name + "/audio/";
			labels.set(id, dir + name + ".mp3");
			const state = read && read();
			const previous = tracks.get(name);
			const registered = !!state?.[0]?.has(id);
			// 同一首换回来也要检查，避免第一次流式、后一次注册时被覆盖成正常。
			tracks.set(name, {
				id, stream: stream && (!previous || previous.stream),
				registered: registered || !!previous?.registered,
				starts: 1 + (previous?.starts || 0),
			});
		},
		snapshot, mark, result,
	};

	document.addEventListener("DOMContentLoaded", function () {
		// 固定路线由主控在真机操作；加按钮以便 Safari 无远程控制台也能留档。
		const button = document.createElement("button");
		button.type = "button";
		button.textContent = "PF85 记大厅";
		button.style.cssText = "position:fixed;top:env(safe-area-inset-top,0);right:0;z-index:2147483647;" +
			"padding:4px 7px;background:#151b27;color:#fff;border:0;font:12px sans-serif";
		button.addEventListener("click", function () {
			const step = stages[marks.length];
			if (!step) {
				const report = document.createElement("textarea");
				report.value = "PF85 RESULT " + JSON.stringify(result());
				report.readOnly = true;
				report.style.cssText = "position:fixed;top:36px;right:0;z-index:2147483647;width:min(80vw,36rem);height:9rem";
				report.addEventListener("blur", () => report.remove(), { once: true });
				document.body.appendChild(report);
				report.select();
				return;
			}
			const shot = mark(step[0]);
			if (!shot) {
				button.textContent = "PF85 先启声并等采样";
				return;
			}
			const next = stages[marks.length];
			button.textContent = shot.mib.toFixed(1) + " MiB · " + (next ? "记" + next[1] : "查看结果");
		});
		document.body.appendChild(button);
	}, { once: true });
}());
