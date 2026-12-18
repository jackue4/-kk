"""从 PF-44 离线导出重建供 PF-35 人工复核的技能与引用索引。"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import re
from tempfile import NamedTemporaryFile


EXPORT_ROOT = Path(__file__).resolve().parent / "out"
CATALOG_NAME = "skills.json"
INVENTORY_NAME = "skill_inline_inventory.json"
INPUT_SCHEMA_VERSION = 2


class InventoryError(ValueError):
    pass


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise InventoryError(message)


def _read_json(raw: bytes, name: str) -> dict:
    # 默认 JSON 解析会覆盖同名键，可能把被覆盖的技能或引用来源从报告里静默删掉。
    def unique_object(pairs: list[tuple[str, object]]) -> dict:
        obj = {}
        for key, value in pairs:
            _require(key not in obj, f"{name} 有重复 JSON 键 {key!r}")
            obj[key] = value
        return obj

    def invalid_number(value: str) -> None:
        raise InventoryError(f"{name} 含非法 JSON 数值 {value}")

    try:
        payload = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object, parse_constant=invalid_number)
    except (UnicodeError, json.JSONDecodeError) as error:
        raise InventoryError(f"{name} 无法按 UTF-8 JSON 读取：{error}") from error
    _require(isinstance(payload, dict) and type(payload.get("schemaVersion")) is int
             and payload["schemaVersion"] == INPUT_SCHEMA_VERSION, f"{name} 导出格式不匹配")
    version = payload.get("dataVersion")
    _require(isinstance(version, str) and re.fullmatch("[0-9a-f]{16}", version) is not None,
             f"{name} 缺少有效数据版本")
    return payload


def _valid_text(value: object, *, allow_empty: bool = False) -> bool:
    return (isinstance(value, str) and (allow_empty or bool(value))
            and value == value.strip() and not any(char in value for char in ("\x00", "\r", "\n", "\ufffd")))


def _source_path(value: object) -> bool:
    # 保留项目相对路径作为定位锚点，防止绝对、回退和非规范路径掩盖同一文件的重复引用。
    return (isinstance(value, str) and _valid_text(value) and value.startswith("scripts/")
            and value.endswith(".gd") and "\\" not in value and ":" not in value
            and not any(part in ("", ".", "..") for part in value.split("/")))


def _catalog_rows(value: object) -> dict[str, dict]:
    _require(isinstance(value, dict) and bool(value), f"{CATALOG_NAME} 缺少技能目录")
    slots = set()
    for skill_id, row in value.items():
        location = f"{CATALOG_NAME} 技能 {skill_id!r}"
        _require(_valid_text(skill_id) and isinstance(row, dict), f"{location} 无效")
        owner, form, slot, key = (row.get(field) for field in ("owner", "form", "slot", "key"))
        _require(_valid_text(owner) and owner != "shared" and form in ("base", "awake")
                 and type(slot) is int and slot >= 0 and _valid_text(key)
                 and _valid_text(row.get("name")) and _source_path(row.get("source")), f"{location} 元数据无效")
        slot_form = (owner, slot, form)
        _require(slot_form not in slots, f"{location} 重复所有者、槽位和形态 {slot_form}")
        slots.add(slot_form)
        # PF-44 保留法诀组件 ID。用下标重建其目录标识会把不同的组件错配。
        suffix = key if owner.startswith("fajue:") else str(slot)
        expected_id = f"{owner}:{suffix}" + (":awake" if form == "awake" else "")
        _require(skill_id == expected_id, f"{location} 目录 ID 与原表元数据不符，预期 {expected_id!r}")
    return dict(sorted(value.items()))


def _reference_rows(payload: dict, catalog: dict[str, dict]) -> list[dict]:
    scanned = payload.get("scannedFiles")
    _require(isinstance(scanned, dict), f"{INVENTORY_NAME} 缺少扫描文件")
    for file, count in scanned.items():
        _require(_source_path(file) and type(count) is int and count >= 0, f"扫描文件记录无效 {file!r}")

    rows = payload.get("rows")
    _require(isinstance(rows, list), f"{INVENTORY_NAME} 缺少引用列表")
    owners = {row["owner"] for row in catalog.values()}
    counts = Counter()
    locations = set()
    file_owners = {}
    for index, row in enumerate(rows, 1):
        _require(isinstance(row, dict), f"第 {index} 条引用无效")
        file, line = row.get("file"), row.get("line")
        _require(_source_path(file) and type(line) is int and line >= 1, f"第 {index} 条引用位置无效")
        location = f"{file}:{line}"
        _require(file in scanned, f"{location} 引用了未登记的扫描文件")
        _require((file, line) not in locations, f"{location} 重复引用行")
        locations.add((file, line))
        counts[file] += 1

        owner, scope, kind = (row.get(field) for field in ("owner", "scope", "kind"))
        _require(_valid_text(owner) and (owner in owners or owner == "shared")
                 and scope in ("kit", "slot_candidate") and kind in ("constant", "inline_literal")
                 and _valid_text(row.get("symbol")) and _valid_text(row.get("function"), allow_empty=True),
                 f"{location} 引用元数据无效")
        # 导出按源文件登记唯一所属套装，校验它能发现同一脚本被分到两个所有者的异常。
        _require(file_owners.setdefault(file, owner) == owner, f"{location} 扫描文件归属不一致")
        ids = row.get("skillIds")
        _require(isinstance(ids, list) and all(_valid_text(value) for value in ids), f"{location} 技能引用列表无效")
        _require(len(set(ids)) == len(ids), f"{location} 重复引用了同一技能")
        _require((scope == "kit" and not ids) or (scope == "slot_candidate" and ids and owner != "shared"),
                 f"{location} 共享范围与技能引用不符")
        for skill_id in ids:
            _require(skill_id in catalog, f"{location} 引用了未知技能 {skill_id!r}")
            _require(catalog[skill_id]["owner"] == owner, f"{location} 技能 {skill_id!r} 归属不符")
        # 一个槽位候选可以同时覆盖两种形态，跨槽位的引用无法由此归属。
        _require(len({catalog[skill_id]["slot"] for skill_id in ids}) <= 1, f"{location} 技能引用跨槽位")

    for file, count in scanned.items():
        _require(counts[file] == count, f"{file} 扫描声明 {count} 条，实际 {counts[file]} 条")
    return sorted(rows, key=lambda row: (row["file"], row["line"]))


def build_index(catalog_bytes: bytes, inventory_bytes: bytes) -> dict:
    catalog = _read_json(catalog_bytes, CATALOG_NAME)
    inventory = _read_json(inventory_bytes, INVENTORY_NAME)
    version = catalog["dataVersion"]
    _require(version == inventory["dataVersion"], f"{CATALOG_NAME} 和 {INVENTORY_NAME} 数据版本不同")
    skills = _catalog_rows(catalog.get("rows"))
    references = _reference_rows(inventory, skills)

    # 用排序后数组的零基索引引用原行。基础形态和觉醒若命中同一行，只存一份原始证据。
    direct = defaultdict(list)
    ambiguous = defaultdict(list)
    kit = defaultdict(list)
    shared = []
    stats = Counter()
    for index, row in enumerate(references):
        ids = row["skillIds"]
        if row["owner"] == "shared":
            shared.append(index)
        elif row["scope"] == "kit":
            kit[row["owner"]].append(index)
        else:
            target = direct if len(ids) == 1 else ambiguous
            for skill_id in ids:
                target[skill_id].append(index)
                stats["skillReferenceEdges"] += 1

    missing, ambiguous_only = [], []
    for skill_id, row in skills.items():
        single_refs = direct.get(skill_id, [])
        multi_refs = ambiguous.get(skill_id, [])
        # 导出扫描只认名称约定。单条归属明确的候选也需要人工追到判定窗口，不能当作已确认参数。
        if single_refs:
            status = "skill_candidate"
        elif multi_refs:
            status = "ambiguous_only"
            ambiguous_only.append(skill_id)
        else:
            status = "missing"
            missing.append(skill_id)
        stats[status] += 1
        skills[skill_id] = {**row, "candidateStatus": status,
                            "skillCandidateRefs": single_refs, "ambiguousCandidateRefs": multi_refs}

    return {
        "schemaVersion": 1,
        "inputSchemaVersion": INPUT_SCHEMA_VERSION,
        "dataVersion": version,
        # 引用表独立于握手版本，摘要记录本次核对的确切输入字节。
        "inputSha256": {CATALOG_NAME: sha256(catalog_bytes).hexdigest(),
                        INVENTORY_NAME: sha256(inventory_bytes).hexdigest()},
        "summary": {
            "skills": len(skills),
            "referenceRows": len(references),
            "scannedFiles": len(inventory["scannedFiles"]),
            "skillReferenceEdges": stats["skillReferenceEdges"],
            "skillsWithSkillCandidates": stats["skill_candidate"],
            "skillsWithAmbiguousCandidatesOnly": stats["ambiguous_only"],
            "skillsMissingCandidates": stats["missing"],
            "sharedReferenceRows": len(shared),
            "kitReferenceRows": sum(map(len, kit.values())),
        },
        "skills": skills,
        "gaps": {"missingSkillCandidates": missing, "ambiguousCandidatesOnly": ambiguous_only},
        "references": references,
        "kitRefsByOwner": dict(kit),
        "sharedRefs": shared,
        "scannedFiles": inventory["scannedFiles"],
    }


def _write_index(path: Path, result: dict) -> None:
    # 先完成输入校验和序列化，再替换报告，保留上次成功结果以便比对。
    text = json.dumps(result, ensure_ascii=False, sort_keys=True, indent=2, allow_nan=False)
    payload = ((text + "\n").replace("\n", "\r\n")).encode("utf-8")
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = None
    try:
        with NamedTemporaryFile(dir=path.parent, prefix=f".{path.name}.", delete=False) as tmp:
            temp = Path(tmp.name)
            tmp.write(payload)
        temp.replace(path)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skills", type=Path, default=EXPORT_ROOT / CATALOG_NAME, help="技能目录文件")
    parser.add_argument("--inventory", type=Path, default=EXPORT_ROOT / INVENTORY_NAME, help="源码引用清单文件")
    parser.add_argument("--out", type=Path, required=True, help="本地报告文件路径")
    args = parser.parse_args(argv)
    try:
        out = args.out.resolve()
        _require(not out.is_relative_to(EXPORT_ROOT.resolve())
                 and out not in (args.skills.resolve(), args.inventory.resolve()), "输出路径不可覆盖 PF-44 输入")
        result = build_index(args.skills.read_bytes(), args.inventory.read_bytes())
        _write_index(out, result)
    except (OSError, InventoryError) as error:
        parser.exit(1, f"{error}\n")
    print(json.dumps(result["summary"], ensure_ascii=False, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
