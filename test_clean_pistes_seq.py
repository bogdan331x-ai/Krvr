import json
import tempfile
import unittest
from pathlib import Path

from tools.clean_pistes_seq import (
    clean_segment,
    geometry_in_buffered_bounds,
    geometry_segments,
    is_ski_or_lift_feature,
)


class CleanPistesSeqTest(unittest.TestCase):
    def test_accepts_generous_ski_types_and_missing_metadata(self):
        for props in (
            {"piste:type": "skitour"},
            {"piste:type": "freeride"},
            {"piste:type": "hike"},
            {"piste:type": "sled"},
            {"piste:type": "connection"},
            {"route": "ski"},
            {"sport": "skiing"},
            {"site": "piste"},
            {"piste": "yes"},
        ):
            self.assertTrue(is_ski_or_lift_feature(props))

    def test_converts_polygons_and_multiline_strings(self):
        polygon = {
            "type": "Polygon",
            "coordinates": [[[25.0, 45.0], [25.1, 45.0], [25.0, 45.0]]],
        }
        self.assertEqual(len(geometry_segments(polygon)), 1)
        multi = {
            "type": "MultiPolygon",
            "coordinates": [[[[25.0, 45.0], [25.1, 45.0]]]],
        }
        self.assertEqual(len(geometry_segments(multi)), 1)
        self.assertEqual(clean_segment([[25.0, 45.0], [None, 45.1], [25.1, 45.0]]),
                         [[25.0, 45.0], [25.1, 45.0]])

    def test_buffered_bounds_keep_segments_touching_or_crossing(self):
        bounds = (45.35, 25.49, 45.37, 25.51)
        touching = [[25.525, 45.36], [25.53, 45.36]]
        crossing = [[25.50, 45.36], [25.505, 45.36]]
        outside = [[25.60, 45.36], [25.61, 45.36]]
        self.assertTrue(geometry_in_buffered_bounds(touching, bounds, 1500))
        self.assertTrue(geometry_in_buffered_bounds(crossing, bounds, 1500))
        self.assertFalse(geometry_in_buffered_bounds(outside, bounds, 1500))


if __name__ == "__main__":
    unittest.main()
