// Durchbrüche in das begehbare Gebäude. Nur die Fassung mit gesetzter Weiche DOORWAYS rechnet
// damit; sie liegt allein auf den Kacheln um dieses Gebäude, siehe interior_cuts.gd.

#ifdef DOORWAYS
const int MOST_DOORWAYS = 24;
const int MOST_CORNERS = 48;
uniform int doorway_count = 0;
// Mitte (xyz) und halbe Breite.
uniform vec4 doorway_places[MOST_DOORWAYS];
// Richtung der Wand (xy = x und z), halbe Höhe, Reichweite quer zur Wand.
uniform vec4 doorway_frames[MOST_DOORWAYS];
uniform int room_corners = 0;
uniform vec2 room_ring[MOST_CORNERS];

bool in_doorway(vec3 place) {
	for (int index = 0; index < doorway_count; index++) {
		vec3 way = place - doorway_places[index].xyz;
		vec4 frame = doorway_frames[index];
		if (
			abs(way.y) < frame.z && abs(dot(way.xz, frame.xy)) < doorway_places[index].w
			&& abs(way.x * frame.y - way.z * frame.x) < frame.w
		) {
			return true;
		}
	}
	return false;
}

bool in_room(vec2 place) {
	bool inside = false;
	for (int index = 0; index < room_corners; index++) {
		vec2 a = room_ring[index];
		vec2 b = room_ring[(index + 1) % room_corners];
		if ((a.y > place.y) != (b.y > place.y) && place.x < (b.x - a.x) * (place.y - a.y) / (b.y - a.y) + a.x) {
			inside = !inside;
		}
	}
	return inside;
}
#endif
