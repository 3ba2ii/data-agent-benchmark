"""PostgreSQL-native distractor specifications retain deterministic generation."""
from __future__ import annotations

import unittest
from pathlib import Path

from src.provisioning.distractors import Table, load, sql


class DistractorTests(unittest.TestCase):
    def test_native_types_generate_matching_ddl_and_values(self):
        table = Table("public", "events", 10, [
            "event_id:id", "created_at:timestamp", "active:boolean", "label:varchar(20)",
        ])
        statements = sql(table)
        self.assertEqual(
            statements[1],
            "CREATE TABLE public.events (event_id int NOT NULL PRIMARY KEY, "
            "created_at timestamp(0) NULL, active boolean NULL, label varchar(20) NULL)",
        )
        self.assertIn(
            "SELECT g.n, timestamp '2024-01-01' + __i(r.r2 * 900 * 1440) * interval '1 minute', "
            "r.r3 < 0.5, left(concat('label-', __i(r.r4 * 50)), 20)",
            statements[2],
        )
        self.assertIn("generate_series(1, 10)", statements[2])

    def test_all_repository_specs_generate_sql(self):
        root = Path(__file__).resolve().parents[1]
        paths = sorted((root / "sql").glob("*\\distractors.json"))
        self.assertTrue(paths)
        for path in paths:
            with self.subTest(database=path.parent.name):
                tables = load(path)
                self.assertTrue(tables)
                for table in tables:
                    statements = sql(table)
                    self.assertTrue(statements[1].startswith("CREATE TABLE "))
                    self.assertTrue(statements[2].startswith("INSERT INTO "))


if __name__ == "__main__":
    unittest.main()
