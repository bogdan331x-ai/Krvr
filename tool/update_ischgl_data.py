"""Merge Silvretta piste and lift geometry from OpenStreetMap into the asset."""

import argparse
import json
import math
import sys
import urllib.parse
import urllib.request
from pathlib import Path


BOUNDS = "46.92,10.22,47.03,10.39"
ENDPOINT = "https://overpass.osm.ch/api/interpreter"
ASSET = Path(__file__).resolve().parent.parent / "assets" / "data" / "ischgl_slopes.geojson"
LIFT_TYPES = {"cable_car", "gondola", "chair_lift", "drag_lift"}
QUERY = f"""[out:json][timeout:120];
(
  way["piste:type"]({BOUNDS});
  relation["piste:type"]({BOUNDS});
  way["route"="ski"]({BOUNDS});
  relation["route"="ski"]({BOUNDS});
  way["sport"="skiing"]({BOUNDS});
  relation["sport"="skiing"]({BOUNDS});
  way["site"="piste"]({BOUNDS});
  relation["site"="piste"]({BOUNDS});
  way["aerialway"~"^(cable_car|gondola|chair_lift|drag_lift)$"]({BOUNDS});
  relation["aerialway"~"^(cable_car|gondola|chair_lift|drag_lift)$"]({BOUNDS});
)->.selected;
(.selected; .selected >>;);
out geom;
"""


def _coordinates(geometry):
    if not isinstance(geometry, list):
        raise ValueError("Missing OSM way geometry")
    points = []
    for point in geometry:
        if not isinstance(point, dict):
            raise ValueError("Invalid OSM geometry point")
        lat, lon = point.get("lat"), point.get("lon")
        if (
            not isinstance(lat, (int, float))
            or not isinstance(lon, (int, float))
            or not math.isfinite(lat)
            or not math.isfinite(lon)
            or not -90 <= lat <= 90
            or not -180 <= lon <= 180
        ):
            raise ValueError("Invalid OSM coordinates")
        points.append([lon, lat])
    return points


def features_from_overpass(payload):
    if not isinstance(payload, dict) or not isinstance(payload.get("elements"), list):
        raise ValueError("Invalid Overpass response")
    if payload.get("remark"):
        raise ValueError(f"Incomplete Overpass response: {payload['remark']}")
    elements = payload["elements"]
    lookup = {
        (element["type"], element["id"]): element
        for element in elements
        if isinstance(element, dict) and "type" in element and "id" in element
    }

    def relation_lines(relation, parents):
        relation_id = relation["id"]
        if relation_id in parents:
            raise ValueError(f"Cyclic OSM relation {relation_id}")
        members = relation.get("members")
        if not isinstance(members, list):
            raise ValueError(f"Missing members for OSM relation {relation_id}")
        lines = []
        for member in members:
            member_type = member.get("type")
            if member_type == "way":
                way = lookup.get(("way", member.get("ref")))
                geometry = member.get("geometry")
                if geometry is None and way is not None:
                    geometry = way.get("geometry")
                points = _coordinates(geometry)
                if len(points) >= 2:
                    lines.append(points)
            elif member_type == "relation":
                child = lookup.get(("relation", member.get("ref")))
                if child is None:
                    raise ValueError(f"Missing nested OSM relation {member.get('ref')}")
                lines.extend(relation_lines(child, parents | {relation_id}))
        return lines

    features = []
    for element in elements:
        if not isinstance(element, dict):
            continue
        kind = element.get("type")
        tags = element.get("tags")
        if kind not in ("way", "relation") or not isinstance(tags, dict):
            continue
        if (
            tags.get("piste:type") is None
            and tags.get("route") != "ski"
            and tags.get("sport") != "skiing"
            and tags.get("site") != "piste"
            and tags.get("aerialway") not in LIFT_TYPES
        ):
            continue
        if kind == "way":
            points = _coordinates(element.get("geometry"))
            if len(points) < 2:
                raise ValueError(f"OSM way {element['id']} has fewer than two points")
            geometry = {"type": "LineString", "coordinates": points}
        else:
            lines = relation_lines(element, set())
            if not lines:
                raise ValueError(f"OSM relation {element['id']} has no line geometry")
            geometry = {"type": "MultiLineString", "coordinates": lines}
        features.append(
            {
                "type": "Feature",
                "id": f"{kind}/{element['id']}",
                "properties": tags,
                "geometry": geometry,
            }
        )
    return features


def merge_features(collection, features):
    if collection.get("type") != "FeatureCollection" or not isinstance(
        collection.get("features"), list
    ):
        raise ValueError("Invalid existing GeoJSON asset")
    existing = {feature.get("id") for feature in collection["features"]}
    added = 0
    for feature in features:
        if feature["id"] not in existing:
            collection["features"].append(feature)
            existing.add(feature["id"])
            added += 1
    return added


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint", default=ENDPOINT)
    parser.add_argument("--input", type=Path, help="Read an existing Overpass JSON response")
    parser.add_argument("--output", type=Path, default=ASSET)
    args = parser.parse_args()
    if args.input:
        payload = json.loads(args.input.read_text(encoding="utf-8"))
    else:
        url = args.endpoint + "?" + urllib.parse.urlencode({"data": QUERY})
        request = urllib.request.Request(url, headers={"User-Agent": "SkiTracker/1.0"})
        with urllib.request.urlopen(request, timeout=150) as response:
            payload = json.load(response)
    features = features_from_overpass(payload)
    if not features:
        raise ValueError("Overpass returned no ski features")
    collection = json.loads(args.output.read_text(encoding="utf-8"))
    added = merge_features(collection, features)
    if added:
        args.output.write_text(
            json.dumps(collection, ensure_ascii=False, separators=(",", ":")) + "\n",
            encoding="utf-8",
        )
    print(f"Checked {len(features)} ski features; added {added} to {args.output}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError) as error:
        print(f"Could not update ski data: {error}", file=sys.stderr)
        sys.exit(1)