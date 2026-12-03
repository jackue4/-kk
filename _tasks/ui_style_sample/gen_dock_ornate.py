# -*- coding: utf-8 -*-
"""主界面入口图标，按星盘参考的金框珐琅风格重出，并抠掉纯色底。"""
import base64
import io
import json
import time
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "dock_ornate"
OUT.mkdir(parents=True, exist_ok=True)
REF = Path(r"C:\Users\chenyahan\.grok\agent-host-daemon\projects\D-GodotProjects\assets\image-e0ea8785-4007-4c62-a57f-eeb8b02d3e58.png")
MCP = json.loads(Path.home().joinpath(".cursor", "mcp.json").read_text(encoding="utf-8"))
URL = MCP["mcpServers"]["cfs-generation"]["url"]
KEY = MCP["mcpServers"]["cfs-generation"]["headers"]["Authorization"].split(" ", 1)[1]

STYLE = (
    "Use the reference only for rendering style, not for the subject. "
    "Premium glossy 3D mobile-game icon: thick polished gold metal, cream enamel inlays, "
    "deep violet-blue starry recesses, small four-point sparkles, thin cyan light rings, "
    "a few small auspicious clouds, and one tiny jade ring with a tassel. "
    "A clean dark-indigo outline hugs the silhouette. "
    "One object only, centered, large in the frame. "
    "Do not draw a compass, star-chart, or astrolabe unless the subject says so. "
    "No app plate, no rounded-square tile, no floor, no pedestal, no cast shadow, "
    "no scenery, no text, no letters, no numbers, no watermark. "
    "Background is a perfectly flat uniform pure magenta #FF00FF, no gradient, no texture."
)

ICONS = [
    ("meta_icon_fajue", "法诀", "A straight Chinese sword standing in the center of a thick gold ring. The ring has eight simple groups of short enamel bars, not readable writing."),
    ("meta_icon_codex", "图鉴", "An open book with cream enamel pages, gold cover corners, a jade bookmark ribbon, and one small gold star on the right page."),
    ("meta_icon_draw", "启灵", "A slightly tilted rounded card, cream enamel face and gold edge, one raised gold four-point star on the card, two tiny sparkles beside it."),
    ("meta_icon_inherit", "传承", "A round pearl carved with a small dragon, a few flame wisps above it, resting on a half-unrolled gold scroll with jade rollers."),
    ("meta_icon_hero", "英雄", "Head and shoulders of a xianxia hero in left profile: gold topknot ornament, two long ribbons, cream and gold layered robe. No weapon."),
    ("meta_icon_prep", "备战", "A chubby travelling bundle pack in cream enamel and gold fittings, with a straight sword strapped diagonally across it and a jade tassel."),
    ("meta_icon_shop", "坊市", "A hanging hexagonal shop lantern in gold and cream enamel with a flower panel, a red-gold tassel, and three round coins with square holes."),
    ("meta_icon_rank", "境界", "Three cream-and-gold stone steps leading to a rounded snowy mountain peak, with a gold sun disk just behind the peak."),
]


def ref_b64() -> str:
    im = Image.open(REF).convert("RGB")
    im.thumbnail((384, 384), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, format="JPEG", quality=60)
    return base64.b64encode(buf.getvalue()).decode("ascii")


def post(payload, timeout=90):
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


def call_tool(name, arguments, timeout=100):
    msg = post(
        {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": arguments}},
        timeout=timeout,
    )
    if msg is None:
        raise RuntimeError("empty " + name)
    if "error" in msg:
        raise RuntimeError(json.dumps(msg["error"], ensure_ascii=False)[:700])
    result = msg.get("result", {})
    if result.get("isError"):
        raise RuntimeError(json.dumps(result, ensure_ascii=False)[:700])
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
    return {"raw": blob[:400]}


def knock_out(src: Path, dst: Path) -> None:
    im = Image.open(src).convert("RGBA")
    arr = np.asarray(im).astype(np.float32)
    rgb = arr[:, :, :3]
    h, w = rgb.shape[:2]
    border = np.concatenate([rgb[0, :, :], rgb[-1, :, :], rgb[:, 0, :], rgb[:, -1, :]], axis=0)
    key = np.median(border, axis=0)
    dist = np.linalg.norm(rgb - key, axis=2)
    alpha = np.clip((dist - 18.0) / 44.0, 0.0, 1.0)
    spill = np.clip(1.0 - alpha, 0.0, 1.0)[:, :, None]
    cleaned = rgb * (1.0 - spill * 0.7)
    dom = int(np.argmax(key))
    cleaned[:, :, dom] = np.minimum(cleaned[:, :, dom], np.max(cleaned, axis=2))
    out = np.dstack([np.clip(cleaned, 0, 255), alpha * 255.0]).astype(np.uint8)
    pic = Image.fromarray(out, "RGBA")
    bbox = pic.getbbox()
    if bbox is None:
        pic.save(dst)
        return
    pad = 16
    x0, y0, x1, y1 = bbox
    crop = pic.crop((max(0, x0 - pad), max(0, y0 - pad), min(w, x1 + pad), min(h, y1 + pad)))
    side = max(crop.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(crop, ((side - crop.size[0]) // 2, (side - crop.size[1]) // 2), crop)
    canvas.resize((512, 512), Image.LANCZOS).save(dst)


def save_asset(name, data) -> bool:
    urls = [a.get("url") for a in (data.get("assets") or []) if a.get("url")]
    if not urls:
        print("no url", name, list((data.get("assets") or [{}])[0].keys()) if data.get("assets") else data.keys(), flush=True)
        return False
    raw = OUT / (name + "_raw.png")
    urllib.request.urlretrieve(urls[0], raw)
    knock_out(raw, OUT / (name + ".png"))
    raw.unlink(missing_ok=True)
    print("saved", name, flush=True)
    return True


def main():
    image = ref_b64()
    print("ref_b64", len(image), flush=True)
    post({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "dock-ornate", "version": "1"}}})
    post({"jsonrpc": "2.0", "method": "notifications/initialized"})
    pending = []
    for name, label, subject in ICONS:
        dst = OUT / (name + ".png")
        if dst.exists() and dst.stat().st_size > 1000:
            print("have", name, flush=True)
            continue
        prompt = STYLE + " Subject: " + subject
        data = call_tool("generate_image", {
            "prompt": prompt,
            "model": "gpt-image-2.5-sunburst",
            "quality": "high",
            "width": 1024,
            "height": 1024,
            "num": 1,
            "image_detail": "none",
            "wait_seconds": 0,
            "idempotency_key": "dock-ornate-" + name + "-v3",
        }, timeout=40)
        rid = data.get("request_id") or ""
        print("queued", name, label, data.get("status"), rid, flush=True)
        if data.get("status") == "succeeded":
            save_asset(name, data)
        elif rid:
            pending.append((name, rid))
        else:
            print("bad", name, json.dumps(data, ensure_ascii=False)[:400], flush=True)
    deadline = time.time() + 480
    while pending and time.time() < deadline:
        name, rid = pending[0]
        data = call_tool("get_generation", {
            "request_id": rid,
            "wait_seconds": 35,
            "image_detail": "full",
        }, timeout=60)
        status = data.get("status")
        print("poll", name, status, data.get("progress"), "left", len(pending), flush=True)
        if status == "succeeded":
            if save_asset(name, data):
                pending.pop(0)
        elif status in ("failed", "canceled", "dead"):
            print("FAIL", name, json.dumps(data.get("error"), ensure_ascii=False)[:400], flush=True)
            pending.pop(0)
        elif status == "queued":
            time.sleep(4)
        else:
            time.sleep(1)
    print("left", [n for n, _ in pending], flush=True)


if __name__ == "__main__":
    main()
