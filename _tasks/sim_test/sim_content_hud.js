/* PF-69：只在带模拟测试导出标记的读数页观察 PF-62 网页下载桥。 */
(() => {
	'use strict';
	if (document.querySelector('meta[name="xiuxian-export-feature"]')?.content !== 'pf69_sim') return;

	const dbName = 'xiuxian-content-v1';
	const active = new Map();
	const finished = new Map();
	let packs = {};
	let manifestError = '';
	let storageText = '查询中';
	let clearing = false;

	function observe(module) {
		const {startManifest, startFile, finish} = module;
		// 复用现有任务的计数。额外 fetch 或读取 IDB 的内容会掺进下载和内存样本。
		module.startManifest = function (handle, ...args) {
			const job = startManifest.call(this, handle, ...args);
			active.set(handle, {job});
			manifestError = '';
			return job;
		};
		module.startFile = function (handle, url, key, size, sha) {
			const job = startFile.call(this, handle, url, key, size, sha);
			finished.delete(key);
			active.set(handle, {job, key, size});
			return job;
		};
		module.finish = function (handle) {
			const entry = active.get(handle);
			const record = entry && {
				key: entry.key, size: entry.size, phase: entry.job.phase,
				network: entry.job.needsDownload, done: entry.job.doneBytes,
				error: entry.job.error, text: entry.key ? undefined : entry.job.text,
			};
			const result = finish.call(this, handle);
			active.delete(handle);
			if (record?.key) {
				// 只留数字和状态，避免延长 PF-62 下载缓冲的寿命。
				finished.set(record.key, record);
			} else if (record?.phase === 'done') {
				try { packs = JSON.parse(record.text).packs || {}; }
				catch { manifestError = '清单解析失败'; }
			} else if (record?.error) {
				manifestError = record.error;
			}
			return result;
		};
	}

	// PF-62 在第一次读清单时才注入模块。接住那次赋值，首个请求也能计入。
	const host = globalThis.XiuxianWeb ??= {};
	if (host.content) {
		observe(host.content);
	} else {
		Object.defineProperty(host, 'content', {
			configurable: true,
			set(module) {
				Object.defineProperty(this, 'content', {value: module, writable: true, configurable: true, enumerable: true});
				observe(module);
			},
		});
	}

	function bytes(value) {
		if (!Number.isFinite(value)) return '—';
		if (value < 1024) return value + ' B';
		if (value < 1048576) return (value / 1024).toFixed(1) + ' KiB';
		return (value / 1048576).toFixed(1) + ' MiB';
	}

	function readyPacks() {
		const ready = [];
		for (const [id, pack] of Object.entries(packs)) {
			const required = pack.files.filter(file => file.load === 'required');
			if (required.length && required.every(file =>
				finished.get(id + '/' + pack.version + '/' + file.path)?.phase === 'done')) {
				ready.push(id + ' ' + bytes(required.reduce((sum, file) => sum + file.bytes, 0)));
			}
		}
		return ready;
	}

	async function estimateStorage() {
		try {
			const estimate = await navigator.storage?.estimate?.();
			const indexed = estimate?.usageDetails?.indexedDB;
			storageText = 'IndexedDB（本站） ' + bytes(indexed) + ' · 站点存储 ' + bytes(estimate?.usage);
		} catch {
			storageText = '存储用量不可用';
		}
	}

	function init() {
		const panel = document.createElement('details');
		panel.open = true;
		panel.style.cssText = 'position:fixed;z-index:98;top:env(safe-area-inset-top,0);left:50%;transform:translateX(-50%);'
			+ 'width:max-content;max-width:80vw;max-height:42vh;overflow:auto;padding:4px 8px;border-radius:6px;'
			+ 'background:rgba(16,22,37,.92);color:#fff;font:12px/1.35 sans-serif;overflow-wrap:anywhere';
		const summary = document.createElement('summary');
		summary.textContent = '模拟测试读数';
		const memory = document.createElement('div');
		const progress = document.createElement('div');
		const ready = document.createElement('div');
		const storage = document.createElement('div');
		const button = document.createElement('button');
		button.type = 'button';
		button.textContent = '清空内容缓存';
		const status = document.createElement('div');
		status.setAttribute('role', 'status');
		panel.append(summary, memory, progress, ready, storage, button, status);
		document.body.appendChild(panel);

		function show(element, value) {
			// 只在读数变化时更新 DOM，避免闲置时持续重建文字节点。
			if (element.textContent !== value) element.textContent = value;
		}

		function paint() {
			if (document.hidden) return;
			const wasm = window.__xxmem?.wasm?.buffer.byteLength;
			const js = performance.memory?.usedJSHeapSize;
			show(memory, 'Wasm 堆 ' + bytes(wasm) + (Number.isFinite(js) ? ' · JS 堆 ' + bytes(js) : ''));
			let downloaded = 0;
			let total = 0;
			const currentPacks = new Set();
			for (const entry of active.values()) {
				if (entry.key) currentPacks.add(entry.key.split('/', 1)[0]);
				if (entry.key && entry.job.needsDownload) {
					total += entry.size;
					downloaded += Math.min(entry.size, entry.job.doneBytes);
				}
			}
			// 正在进其他关卡时，进度分母只纳入当前包的文件，避免历史下载掩盖新请求。
			const last = [...finished.values()].filter(entry =>
				!currentPacks.size || currentPacks.has(entry.key.split('/', 1)[0]));
			for (const entry of last) {
				if (entry.network) {
					total += entry.size;
					downloaded += Math.min(entry.size, entry.done);
				}
			}
			const failure = manifestError || last.find(entry => entry.error)?.error;
			const cacheHits = last.filter(entry => entry.phase === 'done' && !entry.network).length;
			show(progress, (active.size ? '处理中' : '当前无下载')
				+ (total ? ' · 网络 ' + bytes(downloaded) + ' / ' + bytes(total) + '（' + Math.floor(100 * downloaded / total) + '%）' : '')
				+ (cacheHits ? ' · 缓存命中 ' + cacheHits + ' 项' : '')
				+ (failure ? ' · ' + failure : ''));
			// 这里只确认 PF-62 文件已校验并交给引擎；关卡是否就绪以游戏界面为准。
			show(ready, '内容包（必需文件就绪） ' + (readyPacks().join(' · ') || '—'));
			show(storage, storageText);
			button.disabled = clearing || active.size > 0;
		}

		button.addEventListener('click', () => {
			if (clearing || active.size) return;
			let request;
			try { request = indexedDB.deleteDatabase(dbName); }
			catch (error) { status.textContent = '清空失败：' + error.message; return; }
			clearing = true;
			button.disabled = true;
			status.textContent = '正在清空内容缓存…';
			request.onblocked = () => { status.textContent = '请关闭同一站点的其他测试页，清空会自动继续。'; };
			request.onerror = () => {
				clearing = false;
				status.textContent = '清空失败：' + (request.error?.message || 'IndexedDB 不可用');
				paint();
			};
			// 新引擎实例才会释放内存里的挂载包；留在当前页重进会命中已挂载的 PCK。
			request.onsuccess = () => location.reload();
		});
		estimateStorage();
		paint();
		setInterval(paint, 250);
		setInterval(() => { if (!document.hidden) estimateStorage(); }, 3000);
	}

	if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', init, {once: true});
	else init();
})();
