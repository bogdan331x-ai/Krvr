import argparse
import json
import math
from collections import Counter
from pathlib import Path


DEFAULT_MAX_GAP_METERS = 25.0


def dist_meters(a, b):
    lat_avg = math.radians((a[1] + b[1]) / 2.0)
    dx = (a[0] - b[0]) * 111320.0 * math.cos(lat_avg)
    dy = (a[1] - b[1]) * 110540.0
    return math.hypot(dx, dy)


def geometry_segments(geometry):
    if not isinstance(geometry, dict):
        return []
    gtype = geometry.get("type")
    coords = geometry.get("coordinates")
    if gtype == "LineString" and isinstance(coords, list):
        return [coords] if len(coords) >= 2 else []
    if gtype == "MultiLineString" and isinstance(coords, list):
        return [line for line in coords if isinstance(line, list) and len(line) >= 2]
    if gtype == "Polygon" and isinstance(coords, list):
        return [ring for ring in coords if isinstance(ring, list) and len(ring) >= 2]
    if gtype == "MultiPolygon" and isinstance(coords, list):
        return [
            ring
            for polygon in coords
            if isinstance(polygon, list)
            for ring in polygon
            if isinstance(ring, list) and len(ring) >= 2
        ]
    return []


def clean_segment(segment):
    if not isinstance(segment, list):
        return []
    points = []
    for point in segment:
        if not isinstance(point, list) or len(point) < 2:
            continue
        lon, lat = point[0], point[1]
        if (
            isinstance(lon, (int, float))
            and isinstance(lat, (int, float))
            and math.isfinite(lon)
            and math.isfinite(lat)
            and -180 <= lon <= 180
            and -90 <= lat <= 90
        ):
            points.append([lon, lat])
    return points


def normalize_props(props):
    aerialway = props.get("aerialway")
    piste_type = props.get("piste:type")
    route = props.get("route")
    if aerialway:
        return {
            "kind": "lift",
            "lift_type": str(aerialway),
            "name": str(props.get("name", "")).strip(),
            "ref": str(props.get("ref", "") or props.get("piste:ref", "")).strip(),
        }
    return {
        "kind": "piste",
        "piste_type": str(piste_type or ("ski" if route == "ski" or props.get("sport") == "skiing" else "unknown")),
        "difficulty": str(props.get("piste:difficulty", "")).strip().lower(),
        "grooming": str(props.get("piste:grooming", "")).strip(),
        "name": str(props.get("name", "")).strip(),
        "ref": str(props.get("ref", "") or props.get("piste:ref", "")).strip(),
    }


def is_ski_or_lift_feature(props):
    if props.get("aerialway"):
        return True
    if props.get("piste:type") is not None:
        return True
    if props.get("route") == "ski":
        return True
    if props.get("sport") == "skiing":
        return True
    if props.get("site") == "piste":
        return True
    if props.get("piste") is not None:
        return True
    return False


def stitch_group(lines, max_gap_meters):
    changed = True
    while changed:
        changed = False
        i = 0
        while i < len(lines):
            j = i + 1
            while j < len(lines):
                a, b = lines[i], lines[j]
                if dist_meters(a[-1], b[0]) <= max_gap_meters:
                    lines[i] = a + b[1:]
                elif dist_meters(a[-1], b[-1]) <= max_gap_meters:
                    lines[i] = a + list(reversed(b))[1:]
                elif dist_meters(a[0], b[-1]) <= max_gap_meters:
                    lines[i] = b + a[1:]
                elif dist_meters(a[0], b[0]) <= max_gap_meters:
                    lines[i] = list(reversed(b)) + a[1:]
                else:
                    j += 1
                    continue
                lines.pop(j)
                changed = True
            i += 1
    return lines


def geometry_in_buffered_bounds(segment, bounds, buffer_meters):
    south, west, north, east = bounds
    lat_buffer = buffer_meters / 110540.0
    lon_buffer = buffer_meters / (111320.0 * max(math.cos(math.radians((south + north) / 2.0)), 0.1))
    for point in segment:
        lon, lat = point
        if west - lon_buffer <= lon <= east + lon_buffer and south - lat_buffer <= lat <= north + lat_buffer:
            return True
    for point in segment:
        lon, lat = point
        clamped_lat = min(max(lat, south), north)
        clamped_lon = min(max(lon, west), east)
        if abs(lat - clamped_lat) * 110540.0 <= buffer_meters:
            if abs(lon - clamped_lon) * 111320.0 <= buffer_meters:
                return True
    return False


def main():
    parser = argparse.ArgumentParser(description="Clean and stitch ski GeoJSONSeq exports.")
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--max-gap-meters", type=float, default=DEFAULT_MAX_GAP_METERS)
    parser.add_argument("--bbox", help="south,west,north,east")
    parser.add_argument("--buffer-meters", type=float, default=1500.0)
    args = parser.parse_args()

    bounds = None
    if args.bbox:
        parts = [float(value) for value in args.bbox.split(",")]
        if len(parts) != 4:
            parser.error("--bbox must be south,west,north,east")
        bounds = tuple(parts)

    stats = Counter()
    features = []
    with args.input.open("r", encoding="utf-8") as source:
        for raw_line in source:
            line = raw_line.strip()
            if not line:
                continue
            if line.startswith("\x1e"):
                line = line[1:]
            stats["entered"] += 1
            try:
                feat = json.loads(line)
            except json.JSONDecodeError:
                stats["invalid_json"] += 1
                continue
            geom = feat.get("geometry") or {}
            props = feat.get("properties") or {}
            if not is_ski_or_lift_feature(props):
                stats["not_ski_or_lift"] += 1
                continue
            normalized = normalize_props(props)
            for segment in geometry_segments(geom):
                segment = clean_segment(segment)
                if len(segment) < 2:
                    stats["invalid_geometry"] += 1
                    continue
                if bounds and not geometry_in_buffered_bounds(segment, bounds, args.buffer_meters):
                    stats["outside_buffered_bounds"] += 1
                    continue
                features.append((normalized, segment))
                stats["retained"] += 1

    args.output.parent.mkdir(parents=True, exist_ok=True)
    count = 0
    with args.output.open("w", encoding="utf-8") as out:
        for normalized, segment in features:
            out.write(json.dumps({
                "type": "Feature",
                "properties": normalized,
                "geometry": {"type": "LineString", "coordinates": segment},
            }, ensure_ascii=False) + "\n")
            count += 1

    print(
        "Ski pipeline report: "
        f"entered={stats['entered']} retained={stats['retained']} "
        f"output={count} invalid_json={stats['invalid_json']} "
        f"not_ski_or_lift={stats['not_ski_or_lift']} "
        f"invalid_geometry={stats['invalid_geometry']} "
        f"outside_buffered_bounds={stats['outside_buffered_bounds']}"
    )


if __name__ == "__main__":
    main()
