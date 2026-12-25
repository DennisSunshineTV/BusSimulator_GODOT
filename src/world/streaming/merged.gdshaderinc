// Zusammengefasste Kacheln (MergedLayer): CUSTOM1 nennt die Kachel, zu der ein Eckpunkt gehört.
// Gilt nur in der Fassung FROM_MERGED eines Shaders.
#ifdef FROM_MERGED
// Bit je Kachel, an deren Stelle schon eine feinere Ebene steht.
instance uniform int covered_tiles = 0;

// Erste Anweisung in vertex(): klappt überdeckte Kacheln zu einem Punkt zusammen.
#define TAKE_TILE if (((covered_tiles >> int(CUSTOM1.r + 0.5)) & 1) == 1) { VERTEX = vec3(0.0); }
#else
#define TAKE_TILE
#endif
