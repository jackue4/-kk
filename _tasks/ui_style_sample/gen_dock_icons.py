# -*- coding: utf-8 -*-
"""Generate the 8 lobby dock icons via cfs-generation and knock out the flat backdrop."""
import base64
import json
import time
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "icons"
OUT.mkdir(parents=True, exist_ok=True)
MCP = json.loads(Path.home().joinpath(".cursor", "mcp.json").read_text(encoding="utf-8"))
URL = MCP["mcpServers"]["cfs-generation"]["url"]
KEY = MCP["mcpServers"]["cfs-generation"]["headers"]["Authorization"].split(" ", 1)[1]

STYLE = (
    "Cute chubby 3D clay vinyl-toy game icon. Soft rounded forms, matte clay with a gentle gloss, "
    "warm light from the upper left, thick silhouette readable at a very small size. "
    "Palette limited to apricot, cream, gold, and a little jade green. "
    "One object only, centered, large in the frame. "
    "No app icon plate, no rounded square, no circular color blob, no floor, no pedestal, "
    "no cast shadow, no scenery, no text, no letters, no numbers, no watermark. "
    "Background is a perfectly flat uniform pure magenta #FF00FF, no gradient, no texture, no vignette."
)

ICONS = [
    ("meta_icon_fajue", "法诀", "A straight Chinese jian sword standing upright in the middle of a thick round ring. The ring carries eight simple groups of short clay bars like bagua marks, not readable writing."),
    ("meta_icon_codex", "图鉴", "An open chubby book seen from the front, cream pages, apricot cover edges, a bookmark ribbon hanging from the top, and one small gold four-point star on the right page."),
    ("meta_icon_draw", "启灵", "A slightly tilted rounded card, cream face and apricot edge, with one raised gold four-point star on the card and two tiny sparkle stars floating beside the upper right."),
    ("meta_icon_inherit", "传承", "A round cream-and-gold dragon pearl with a few small flame wisps rising above it, resting on a half-unrolled ancient scroll."),
    ("meta_icon_hero", "英雄", "Head and shoulders of a xianxia hero in left profile: topknot with a small hair ornament, two long ribbons streaming to the right, layered robe collar. No weapon."),
    ("meta_icon_prep", "备战", "A chubby travelling cloth bundle backpack in apricot and cream, with a straight Chinese sword strapped diagonally across it and a small gold cord."),
    ("meta_icon_shop", "坊市", "A hanging hexagonal shop lantern in apricot and gold with a tassel, beside a short string of three ancient round coins with square holes."),
    ("meta_icon_rank", "境界", "Three rounded stone steps leading up to a chubby mountain peak, with a warm gold sun disk rising just behind the peak."),
]


def post(payload, timeout=60):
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


def call_tool(name, arguments, timeout=70):
    msg = post(
        {"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": arguments}},
        timeout=timeout,
    )
    if msg is None:
        raise RuntimeError("empty response for " + name)
    if "error" in msg:
        raise RuntimeError(json.dumps(msg["error"], ensure_ascii=False)[:800])
    result = msg.get("result", {})
    if result.get("isError"):
        raise RuntimeError(json.dumps(result, ensure_ascii=False)[:800])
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
    return {"raw": blob, "result": result}


def knock_out(src: Path, dst: Path) -> None:
    im = Image.open(src).convert("RGBA")
    arr = np.asarray(im).astype(np.float32)
    rgb = arr[:, :, :3]
    h, w = rgb.shape[:2]
    border = np.concatenate([
        rgb[0, :, :], rgb[-1, :, :], rgb[:, 0, :], rgb[:, -1, :],
    ], axis=0)
    key = np.median(border, axis=0)
    dist = np.linalg.norm(rgb - key, axis=2)
    lo, hi = 18.0, 62.0
    alpha = np.clip((dist - lo) / (hi - lo), 0.0, 1.0)
    # Pull key-color spill out of the fringe.
    spill = np.clip(1.0 - alpha, 0.0, 1.0)[:, :, None]
    cleaned = rgb * (1.0 - spill * 0.65) + key * 0.0
    # Toward the object's own color: reduce the channel that dominates the key.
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
    x0 = max(0, x0 - pad)
    y0 = max(0, y0 - pad)
    x1 = min(w, x1 + pad)
    y1 = min(h, y1 + pad)
    crop = pic.crop((x0, y0, x1, y1))
    side = max(crop.size)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(crop, ((side - crop.size[0]) // 2, (side - crop.size[1]) // 2), crop)
    canvas.resize((512, 512), Image.LANCZOS).save(dst)


def main():
    post({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "dock-icons", "version": "1"}}})
    post({"jsonrpc": "2.0", "method": "notifications/initialized"})
    jobs = {}
    for name, label, subject in ICONS:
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
            "idempotency_key": "dock-clay-" + name + "-v1",
        }, timeout=40)
        rid = data.get("request_id") or ""
        jobs[name] = {"label": label, "request_id": rid, "data": data}
        print("queued", name, data.get("status"), rid, flush=True)
        (ROOT / "jobs.json").write_text(json.dumps({k: {"label": v["label"], "request_id": v["request_id"], "status": v["data"].get("status")} for k, v in jobs.items()}, ensure_ascii=False, indent=2), encoding="utf-8")

    pending = {n for n, v in jobs.items() if v["request_id"]}
    deadline = time.time() + 240
    done = {}
    while pending and time.time() < deadline:
        for name in list(pending):
            data = call_tool("get_generation", {
                "request_id": jobs[name]["request_id"],
                "wait_seconds": 20,
                "image_detail": "full",
            }, timeout=40)
            status = data.get("status")
            print("poll", name, status, data.get("progress"), flush=True)
            if status == "succeeded":
                done[name] = data
                pending.discard(name)
                (ROOT / (name + ".json")).write_text(json.dumps(data, ensure_ascii=False)[:200000], encoding="utf-8")
            elif status in ("failed", "canceled", "dead"):
                pending.discard(name)
                (ROOT / (name + ".json")).write_text(json.dumps(data, ensure_ascii=False)[:20000], encoding="utf-8")
                print("FAIL", name, json.dumps(data.get("error"), ensure_ascii=False)[:400], flush=True)
        if pending:
            time.sleep(2)

    for name, data in done.items():
        urls = []
        for asset in data.get("assets") or []:
            url = asset.get("url")
            if url:
                urls.append(url)
        if not urls:
            print("no url", name, flush=True)
            continue
        raw_path = OUT / (name + "_raw.png")
        urllib.request.urlretrieve(urls[0], raw_path)
        knock_out(raw_path, OUT / (name + ".png"))
        print("saved", name, flush=True)
    print("left", sorted(pending), flush=True)


if __name__ == "__main__":
    main()
