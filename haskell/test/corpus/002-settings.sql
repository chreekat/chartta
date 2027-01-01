-- Settings and app state: brightness, the map's options and its camera.
CREATE TABLE setting (key TEXT PRIMARY KEY, value TEXT NOT NULL);
INSERT INTO setting VALUES ('hue', '200.0');
INSERT INTO setting VALUES ('brightness', '0.5');
INSERT INTO setting VALUES ('orientation', '"free"');
INSERT INTO setting VALUES ('centering', '"following"');
INSERT INTO setting VALUES ('presentPosition', '"shown"');
INSERT INTO setting VALUES ('waypointData', '"shown"');
INSERT INTO setting VALUES ('bezel', '"hidden"');
INSERT INTO setting VALUES ('grid', '"hidden"');
INSERT INTO setting VALUES ('inactiveRoutes', '"hidden"');
INSERT INTO setting VALUES ('camera', '{"lat":68.0,"lon":24.1,"zoom":12.5,"bearing":30.0}');
