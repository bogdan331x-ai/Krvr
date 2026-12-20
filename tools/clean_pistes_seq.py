import json
import math
import sys
from pathlib import Path

INPUT_FILE = Path(sys.argv[1])
OUTPUT_FILE = Path(sys.argv[2])
MAX_GAP_METERS = 25.0


def dist_meters(a, b):
lat_avg = math.radians((a[1] + b[1]) / 2.0)
dx = (a[0] - b[0]) * 111320.0 * math.cos(lat_avg)
dy = (a[1] - b[1]) * 110540.0
return math.hypot(dx, dy)


def normalize_props(props):
piste_type = props.get("piste:type")
aerialway = props.get("aerialway")
if aerialway:
    return {
        "kind": "lift",
        "lift_type": str(aerialway),
        "name": str(props.get("name", "")).strip(),
        "ref": str(props.get("ref", "")).strip(),
    }
return {
    "kind": "piste",
    "piste_type": str(piste_type or "downhill"),
    "difficulty": str(props.get("piste:difficulty", "unknown")).strip().lower(),
    "name": str(props.get("name", "")).strip(),
    "ref": str(props.get("ref", "")).strip(),
}


def stitch_group(lines):
changed = True
while changed:
    changed = False
    i = 0
    while i < len(lines):
        j = i + 1
        while j < len(lines):
            a, b = lines[i], lines[j]
            if dist_meters(a[-1], b[0]) <= MAX_GAP_METERS:
                lines[i] = a + b[1:]
                lines.pop(j)
                changed = True
            elif dist_meters(a[-1], b[-1]) <= MAX_GAP_METERS:
                lines[i] = a + list(reversed(b))[1:]
                lines.pop(j)
                changed = True
            elif dist_meters(a[0], b[-1]) <= MAX_GAP_METERS:
                lines[i] = b + a[1:]
                lines.pop(j)
                changed = True
            elif dist_meters(a[0], b[0]) <= MAX_GAP_METERS:
                lines[i] = list(reversed(b)) + a[1:]
                lines.pop(j)
                changed = True
            else:
                j += 1
        i += 1
return lines


def main():
groups = {}
others = []

with INPUT_FILE.open("r", encoding="utf-8") as f:
    for line in f:
        line = line.strip()
        if not line:
            continue
        if line[0] == "\x1e":
            line = line[1:]
        try:
            feat = json.loads(line)
        except json.JSONDecodeError:
            continue

        geom = feat.get("geometry") or {}
        gtype = geom.get("type")
        coords = geom.get("coordinates")
        props = normalize_props(feat.get("properties") or {})

        if gtype != "LineString" or not coords or len(coords) < 2:
            continue

        if props["kind"] == "piste" and not props["ref"] and not props["name"]:
            others.append((props, coords))
            continue

        key = (props["kind"], props.get("ref", ""), props.get("name", ""), props.get("difficulty", ""))
        groups.setdefault(key, []).append(coords)

OUTPUT_FILE.parent.mkdir(parents=True, exist_ok=True)
count = 0
with OUTPUT_FILE.open("w", encoding="utf-8") as out:
    for props, coords in others:
        out.write(json.dumps({
            "type": "Feature",
            "properties": props,
            "geometry": {"type": "LineString", "coordinates": coords},
        }, ensure_ascii=False) + "\n")
        count += 1

    for key, lines in groups.items():
        kind, ref, name, difficulty = key
        merged = stitch_group(lines)
        for coords in merged:
            props = {"kind": kind, "ref": ref, "name": name}
            if kind == "piste":
                props["difficulty"] = difficulty
            out.write(json.dumps({
                "type": "Feature",
                "properties": props,
                "geometry": {"type": "LineString", "coordinates": coords},
            }, ensure_ascii=False) + "\n")
            count += 1

print(f"Gata: {count} segmente curate salvate in {OUTPUT_FILE}")


if __name__ == "__main__":
main()
