type Report = (row: object) => Promise<Response>;

async function clearPackages() {
  // 两端使用独立浏览器配置，只清理本测试端的 Content 文件缓存，模拟宿主清除离线资源。
  await new Promise<void>((resolve, reject) => {
    const request = indexedDB.open("xiuxian-content-v1");
    request.onerror = () => reject(request.error);
    request.onsuccess = () => {
      const database = request.result;
      const transaction = database.transaction("files", "readwrite");
      transaction.objectStore("files").clear();
      transaction.oncomplete = () => { database.close(); resolve(); };
      transaction.onerror = () => { database.close(); reject(transaction.error); };
      transaction.onabort = transaction.onerror;
    };
  });
}

export function startSceneProbe(client: string, report: Report) {
  let command = "";
  let polling = false;
  let ended = false;
  setInterval(async () => {
    if (polling || command || ended) return;
    polling = true;
    try {
      const response = await fetch("/control/" + client, { cache: "no-store" });
      if (!response.ok) throw new Error("读取测试命令失败");
      const next = await response.text();
      if (next === "lost") await clearPackages();
      command = next;
    } catch (error) { void report({ error: String(error) }); }
    finally { polling = false; }
  }, 100);
  return {
    client() { return client; },
    next() { const next = command; command = ""; return next; },
    event(data: string) {
      const row = JSON.parse(data);
      if (row.event === "left") ended = true;
      void report(row);
    },
  };
}
