import unittest

from update_ischgl_data import BOUNDS, QUERY, features_from_overpass, merge_features


class UpdateIschglDataTest(unittest.TestCase):
    def test_query_covers_ways_and_relations_in_full_area(self):
        self.assertEqual(BOUNDS, "46.92,10.22,47.03,10.39")
        for kind in ("way", "relation"):
            self.assertIn(f'{kind}["piste:type"]({BOUNDS})', QUERY)
            self.assertIn(f'{kind}["route"="ski"]({BOUNDS})', QUERY)
            self.assertIn(
                f'{kind}["aerialway"~"^(cable_car|gondola|chair_lift|drag_lift)$"]({BOUNDS})',
                QUERY,
            )
        self.assertIn(".selected >>", QUERY)

    def test_relation_uses_member_and_nested_way_geometry(self):
        line = [{"lat": 46.96, "lon": 10.37}, {"lat": 46.97, "lon": 10.38}]
        payload = {
            "elements": [
                {"type": "way", "id": 1, "tags": {"piste:type": "downhill"}, "geometry": line},
                {"type": "way", "id": 2, "geometry": line},
                {"type": "relation", "id": 3, "members": [{"type": "way", "ref": 2}]},
                {
                    "type": "relation",
                    "id": 4,
                    "tags": {"aerialway": "gondola", "name": "Lift"},
                    "members": [
                        {"type": "way", "ref": 1, "geometry": line},
                        {"type": "relation", "ref": 3},
                    ],
                },
            ]
        }
        features = features_from_overpass(payload)
        self.assertEqual([feature["id"] for feature in features], ["way/1", "relation/4"])
        self.assertEqual(features[1]["geometry"]["type"], "MultiLineString")
        self.assertEqual(
            features[1]["geometry"]["coordinates"],
            [[[10.37, 46.96], [10.38, 46.97]]] * 2,
        )
        collection = {"type": "FeatureCollection", "features": [features[0]]}
        self.assertEqual(merge_features(collection, features), 1)
        self.assertEqual(merge_features(collection, features), 0)

    def test_missing_relation_geometry_fails_explicitly(self):
        payload = {
            "elements": [
                {
                    "type": "relation",
                    "id": 1,
                    "tags": {"piste:type": "downhill"},
                    "members": [{"type": "way", "ref": 99}],
                }
            ]
        }
        with self.assertRaisesRegex(ValueError, "geometry"):
            features_from_overpass(payload)


if __name__ == "__main__":
    unittest.main()