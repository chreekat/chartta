-- Navigation data: waypoints and routes, and which route is current and
-- where navigation stands, as settings.
CREATE TABLE setting (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE waypoint (id INTEGER PRIMARY KEY, doc TEXT NOT NULL);
CREATE TABLE route (name TEXT PRIMARY KEY, doc TEXT NOT NULL);
INSERT INTO setting VALUES ('hue', '200.0');
INSERT INTO setting VALUES ('currentRoute', '"B"');
INSERT INTO setting VALUES ('navigation', '{"leg":1,"direct":null,"origin":{"lat":68.0,"lon":24.0}}');
INSERT INTO waypoint VALUES (1, '{"lat":68.0,"lon":24.1,"type":"start"}');
INSERT INTO waypoint VALUES (2, '{"lat":68.05,"lon":24.15,"label":"LUNCH","type":"rest"}');
INSERT INTO waypoint VALUES (4, '{"lat":68.1,"lon":24.2,"type":"night"}');
INSERT INTO route VALUES ('A', '{"points":[]}');
INSERT INTO route VALUES ('B', '{"points":[1,2,4]}');
