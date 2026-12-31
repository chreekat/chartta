"""Writes the store of today's app, with the trial's route: see App.hs."""
import json
import math
import sqlite3
import sys

db = sqlite3.connect(sys.argv[1])
for table, columns in [
    ("setting", "key TEXT PRIMARY KEY, value TEXT NOT NULL"),
    ("waypoint", "id INTEGER PRIMARY KEY, doc TEXT NOT NULL"),
    ("route", "name TEXT PRIMARY KEY, doc TEXT NOT NULL"),
]:
    db.execute(f"DROP TABLE IF EXISTS {table}")
    db.execute(f"CREATE TABLE {table} ({columns})")


def put(table, key, value):
    db.execute(f"INSERT INTO {table} VALUES (?, ?)", (key, json.dumps(value)))


put("setting", "camera", {"lat": 68.0, "lon": 24.1, "zoom": 10.0, "bearing": 0.0})
put("setting", "currentRoute", "A")
put("setting", "centering", "free")
put("setting", "orientation", "north-up")
put("setting", "brightness", 0.7)
for n in range(1, 21):
    kind = "start" if n == 1 else "end" if n == 20 else "night" if n % 5 == 0 else "waypoint"
    place = {"lat": 67.88 + 0.012 * n, "lon": 24.1 + 0.05 * math.sin(1.1 * n)}
    put("waypoint", n, {**place, "label": f"W{n:02}", "type": kind})
put("route", "A", {"points": list(range(1, 21))})
db.commit()
