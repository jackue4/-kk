# -*- coding: utf-8 -*-
"""法诀技能图标：cfs 生图后抠掉纯色底。已有成品的跳过，同一 idempotency_key 不重复计费。"""
import json
import time
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "fajue"
OUT.mkdir(parents=True, exist_ok=True)
MCP = json.loads(Path.home().joinpath(".cursor", "mcp.json").read_text(encoding="utf-8"))
URL = MCP["mcpServers"]["cfs-generation"]["url"]
KEY = MCP["mcpServers"]["cfs-generation"]["headers"]["Authorization"].split(" ", 1)[1]

STYLE = (
    "Cute chubby 3D clay vinyl-toy game icon, one object, centered, large in the frame. "
    "Soft rounded forms, matte clay with a gentle gloss, warm light from the upper left, "
    "thick silhouette readable at a very small size. "
    "No app plate, no rounded square, no circular backdrop, no floor, no pedestal, no cast shadow, "
    "no scenery, no text, no letters, no numbers, no watermark. "
    "Background is a perfectly flat uniform pure magenta #FF00FF, no gradient, no texture."
)

# id, 中文名, 组别, 物件
ICONS = [
    ("sword", "飞剑", "spell", "A slim violet and silver Chinese flying sword, point up to the right, one short pale motion streak."),
    ("ice", "玄冰锥", "spell", "One heavy faceted cyan ice spike, cold and chunky, a few frost chips."),
    ("tri", "一化三", "mod", "One small gold sword splitting into three smaller swords."),
    ("seek", "追魂", "mod", "A small sword curving in midair to chase a tiny pale spirit wisp."),
    ("pierce", "穿云", "mod", "A sword piercing straight through three small round clouds in a row."),
    ("boomer", "回旋", "mod", "A sword flying in a clear U-turn loop, going out and coming back."),
    ("giant", "化巨", "mod", "One oversized heavy chubby sword, much bigger than a normal sword, gold and cream."),
    ("swift", "疾光", "mod", "A thin sword with a long bright speed streak, looking very fast."),
    ("orbit", "环身", "mod", "A small sword circling once around a simple round robed body."),
    ("sky", "天降", "mod", "A sword falling straight down from a small sky-gate ring, with a splash where it lands."),
    ("linger", "驻阵", "mod", "A sword planted upright in the ground inside a small circular array ring."),
    ("burst", "迸裂", "mod", "A sword striking and bursting into a ring of clay shards."),
    ("twin", "双发", "mod", "Two matching swords launching side by side."),
    ("focus", "凝神", "mod", "One calm slim sword with a small focused glow, quiet and precise."),
    ("temper", "淬锋", "mod", "A sword whose edge is being quenched, the cutting edge glowing hot gold."),
    ("dense", "凝芒", "mod", "A tiny needle of cold white-gold light, very small and sharp."),
    ("extend", "绵延", "mod", "A sword with a long trailing ribbon of light stretching far behind it."),
    ("bounce", "折光", "mod", "A sword beam that zigzags once toward a second tiny target."),
    ("drift", "滞空", "mod", "A slow hovering sword pressed against a small round enemy, grinding."),
    ("thread", "牵丝", "mod", "Two small swords linked by one thin silk thread."),
    ("thunder", "引雷", "mod", "A gold lightning bolt striking the tip of a planted sword."),
    ("rime", "凝霜", "mod", "A sword coated in thick white frost crystals."),
    ("blink", "移形", "mod", "A small robed person blinking to a sword's landing spot, with a faint afterimage."),
    ("venom", "蚀毒", "mod", "A sword dripping three drops of green venom."),
    ("flame", "离火", "mod", "A sword wrapped in chubby orange flames."),
    ("chain", "连环", "xinfa", "Three small swords in a row, each a little larger than the one before."),
    ("charge", "蓄势", "xinfa", "A sword drawn back, coiled gold energy gathering behind it."),
    ("echo", "回响", "xinfa", "A solid sword with a fainter ghost copy of the same sword just behind it."),
    ("pure", "返璞", "xinfa", "One plain unadorned jade sword, simple and clean."),
    ("third", "三才剑意", "xinfa", "Three swords, the third one cracking a small block of ice."),
    ("sun", "贯日", "xinfa", "A sword piercing straight through a small gold sun disk."),
    ("flow", "周流", "xinfa", "A circular swirl of sword light with five small clay beads on the ring."),
    ("cold", "寒髓", "xinfa", "A cyan ice spike with an extra thick layer of frost, looking heavy and slow."),
    ("frost", "冰魄", "xinfa", "A small frozen figure with a pale blue soul flame above it."),
    ("heart", "剑心", "xinfa", "A sword through a small ice heart that is cracking, with one new frost spark."),
    ("surge", "灵涌", "xinfa", "A sword riding a rising wave of pale green spirit energy."),
    ("hollow", "空明", "xinfa", "A calm empty jade ring beside one small quiet sword."),
    ("wanjian", "万剑归宗", "art", "A fan of many small swords opening behind a robed figure like an umbrella."),
    ("tianjian", "天剑", "art", "One colossal sword falling out of a sky gate, huge compared to a tiny figure."),
    ("jianlun", "回风剑轮", "art", "A giant sword spun flat into a cutting wheel."),
    ("zhoutian", "周天剑阵", "art", "Six small swords orbiting a robed body in a protective ring."),
    ("bingyu", "玄冰狱", "art", "A round icy prison field on the ground with tiny frozen figures inside."),
    ("shenzhen", "冰魄神针", "art", "Five cyan ice needles flying in one straight line."),
    ("jiuxiao", "九霄冰陨", "art", "Nine chunky ice meteors falling together over a small patch of ground."),
    ("hebi", "剑冰合璧", "art", "One sword wrapped in a shell of clear cyan ice."),
]


def post(payload, timeout=70):
    req = urllib.request.Request(
        URL,
        data=json.dumps(payload).encode(),
        headers={
            "Authorization": "Bearer " + KEY,
            "Accept": "application/json, text/event-stream",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        raw = r.read().decode("utf-8", "replace")
    if not raw.strip():
        return None
    for line in raw.splitlines():
        if line.startswith("data: "):
            return json.loads(line[6:])
    return json.loads(raw)


def call_tool(name, arguments, timeout=80):
    msg = post(
        {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": arguments}},
        timeout=timeout,
    )
    if msg is None:
        raise RuntimeError("empty " + name)
    if "error" in msg:
        raise RuntimeError(json.dumps(msg["error"], ensure_ascii=False)[:600])
    result = msg.get("result", {})
    if result.get("isError"):
        raise RuntimeError(json.dumps(result, ensure_ascii=False)[:600])
    structured = result.get("structuredContent")
    if isinstance(structured, dict) and structured.get("status"):
        return structured
    texts = []
    for block in result.get("content") or []:
        if isinstance(block, dict) and block.get("type") == "text":
            texts.append(block.get("text") or "")
    blob = "\n".join(texts).strip()
    if blob.startswith("{") or blob.startswith("["):
        return json.loads(blob)
    return {"raw": blob[:500]}


def knock_out(src: Path, dst: Path) -> None:
    im = Image.open(src).convert("RGBA")
    arr = np.asarray(im).astype(np.float32)
    rgb = arr[:, :, :3]
    h, w = rgb.shape[:2]
    border = np.concatenate([rgb[0, :, :], rgb[-1, :, :], rgb[:, 0, :], rgb[:, -1, :]], axis=0)
    key = np.median(border, axis=0)
    dist = np.linalg.norm(rgb - key, axis=2)
    alpha = np.clip((dist - 18.0) / (62.0 - 18.0), 0.0, 1.0)
    spill = np.clip(1.0 - alpha, 0.0, 1.0)[:, :, None]
    cleaned = rgb * (1.0 - spill * 0.65)
    dom = int(np.argmax(key))
    cleaned[:, :, dom] = np.minimum(cleaned[:, :, dom], np.max(cleaned, axis=2))
    out = np.dstack([np.clip(cleaned, 0, 255), alpha * 255.0]).astype(np.uint8)
    pic = Image.fromarray(out, "RGBA")
    bbox = pic.getbbox()
    if bbox is None:
        pic.save(dst)
        return
    pad = 24
    x0, y0, x1, y1 = bbox
    crop = pic.crop((max(0, x0 - pad), max(0, y0 - pad), min(w, x1 + pad), min(h, y1 + pad)))
    side = max(crop.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(crop, ((side - crop.size[0]) // 2, (side - crop.size[1]) // 2), crop)
    canvas.resize((512, 512), Image.LANCZOS).save(dst)


def save_asset(name, data) -> bool:
    urls = [a.get("url") for a in (data.get("assets") or []) if a.get("url")]
    if not urls:
        print("no url", name, flush=True)
        return False
    raw = OUT / (name + "_raw.png")
    urllib.request.urlretrieve(urls[0], raw)
    knock_out(raw, OUT / (name + ".png"))
    raw.unlink(missing_ok=True)
    print("saved", name, flush=True)
    return True


def main():
    post({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "fj-icons", "version": "1"}}})
    post({"jsonrpc": "2.0", "method": "notifications/initialized"})
    pending = {}
    for id_, label, group, subject in ICONS:
        dst = OUT / (id_ + ".png")
        if dst.exists() and dst.stat().st_size > 1000:
            print("have", id_, flush=True)
            continue
        prompt = STYLE + " Subject: " + subject
        try:
            data = call_tool("generate_image", {
                "prompt": prompt,
                "model": "gpt-image-2.5-sunburst",
                "quality": "high",
                "width": 1024,
                "height": 1024,
                "num": 1,
                "image_detail": "none",
                "wait_seconds": 0,
                "idempotency_key": "fj-clay-" + id_ + "-v1",
            }, timeout=40)
        except Exception as e:
            print("queue fail", id_, str(e)[:300], flush=True)
            continue
        rid = data.get("request_id") or ""
        print("queued", group, id_, label, data.get("status"), rid, flush=True)
        if data.get("status") == "succeeded":
            save_asset(id_, data)
        elif rid:
            pending[id_] = rid
    deadline = time.time() + 540
    while pending and time.time() < deadline:
        for id_ in list(pending):
            try:
                data = call_tool("get_generation", {
                    "request_id": pending[id_],
                    "wait_seconds": 8,
                    "image_detail": "full",
                }, timeout=30)
            except Exception as e:
                print("poll err", id_, str(e)[:200], flush=True)
                continue
            status = data.get("status")
            print("poll", id_, status, data.get("progress"), flush=True)
            if status == "succeeded":
                if save_asset(id_, data):
                    pending.pop(id_, None)
            elif status in ("failed", "canceled", "dead"):
                pending.pop(id_, None)
                print("FAIL", id_, json.dumps(data.get("error"), ensure_ascii=False)[:300], flush=True)
        if pending:
            time.sleep(2)
    print("left", sorted(pending), flush=True)


if __name__ == "__main__":
    main()
