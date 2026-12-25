// The cloud sea's shared arithmetic (docs/reference/art-style.md, **Liquids**): the hashes, the
// noise, the round lumps and the smooth joins of the mock-up the maintainer chose from, as its harness had
// them, for every shader that works the clouds out (cloud_piece, cloud_lay, cloud_low), and how the
// pictures keep a height in 8-bit channels (all of them).

// i wrapped into 0 to n - 1, for i from -1024 n up. (The remainder of a negative number is not the
// same on every device, so it is never taken.)
int wrapped(int i, int n) { return (i + 1024 * n) % n; }
uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
// Hashes of the unit cell that holds p, 0..1.
float hash21(vec2 p) { ivec2 i = ivec2(floor(p)); return float(pcg(uint(i.x) + pcg(uint(i.y)))) * (1.0 / 4294967296.0); }
vec2 hash22(vec2 p) { ivec2 i = ivec2(floor(p)); uint a = pcg(uint(i.x) + pcg(uint(i.y))); return vec2(float(a), float(pcg(a))) * (1.0 / 4294967296.0); }
float hash11(float n) { return float(pcg(uint(int(floor(n))))) * (1.0 / 4294967296.0); }
// The hash of a cell from its row's half, pcg(row), already worked out: hash21 of the cell (x, row).
float hrow(int x, uint row) { return float(pcg(uint(x) + row)) * (1.0 / 4294967296.0); }
// Value noise, 0..1, smooth. (The same numbers as hashing each corner with hash21; each row's half of
// the hash is worked out once.)
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	uint r0 = pcg(uint(c.y)), r1 = pcg(uint(c.y + 1));
	return mix(mix(hrow(c.x, r0), hrow(c.x + 1, r0), u.x), mix(hrow(c.x, r1), hrow(c.x + 1, r1), u.x), u.y);
}
// Round lumps scattered one to a cell of a unit grid: the height (in cell units; 0 where none) of the
// tallest hemisphere over p. A cell holds a lump with the chance `fill`; radii run 0.4 to 0.85, so
// neighbours overlap into piles. `id` is the lump's cell (hash it for a per-lump number).
// (The same lumps as hashing each cell with hash21 and hash22. A lump's middle lies 0.15 to 0.85 into
// its cell and its radius is under 0.85, so a cell whose middles all lie 0.85 or more from p cannot
// reach it and is passed over unhashed; each row's half of the three hashes is worked out once.)
float domes(vec2 p, float fill, out vec2 id) {
	vec2 i = floor(p), f = fract(p);
	ivec2 ci = ivec2(i);
	float h = 0.0; id = i;
	for (int y = -1; y <= 1; y++) {
		float gy = float(y);
		float dy = max(max(gy + 0.15 - f.y, f.y - gy - 0.85), 0.0);
		if (dy >= 0.851) continue;
		int row = ci.y + y;
		uint r71 = pcg(uint(row + 71)), r13 = pcg(uint(row + 13)), r0 = pcg(uint(row));
		for (int x = -1; x <= 1; x++) {
			float gx = float(x);
			float dx = max(max(gx + 0.15 - f.x, f.x - gx - 0.85), 0.0);
			if (dx * dx + dy * dy >= 0.7242) continue;
			int col = ci.x + x;
			if (hrow(col + 71, r71) > fill) continue;
			float r = mix(0.4, 0.85, hrow(col + 13, r13));
			uint a = pcg(uint(col) + r0);
			vec2 o = vec2(gx, gy) + 0.15 + 0.7 * vec2(float(a), float(pcg(a))) * (1.0 / 4294967296.0) - f;
			float hh = r * r - dot(o, o);
			if (hh > 0.0) { hh = sqrt(hh); if (hh > h) { h = hh; id = i + vec2(gx, gy); } }
		}
	}
	return h;
}
float smax(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (a - b) / k, 0.0, 1.0); return mix(b, a, h) + k * h * (1.0 - h); }
float sph(vec3 q, vec3 c, float r) { return r - length(q - c); }
// A height kept in two 8-bit channels so that a smooth lookup of the picture still adds up: the
// first holds whole steps (255 of them over `range` from `from`), the second what is left of a
// step. Between texels both are mixed by the same weights, so their sum is the mix of the heights.
vec2 split8(float v, float from, float range) {
	float s = clamp((v - from) / range * 255.0, 0.0, 255.99);
	float whole = floor(s);
	return vec2(whole / 255.0, s - whole);
}
float joined8(vec2 c, float from, float range) { return from + (c.x * 255.0 + c.y) * (range / 255.0); }
// A height kept exactly in two 8-bit channels, sixteen bits over `range` from `from`, for a picture
// read a texel at a time; both channels 0 says there is none (read back as -100).
vec2 packed16(float v, float from, float range) {
	float n = floor(clamp((v - from) / range, 0.0, 1.0) * 65534.0 + 1.5);
	float hi = floor(n / 256.0);
	return vec2(hi, n - hi * 256.0) / 255.0;
}
float unpacked16(vec2 c, float from, float range) {
	float n = floor(c.x * 255.0 + 0.5) * 256.0 + floor(c.y * 255.0 + 0.5);
	return n < 0.5 ? -100.0 : from + (n - 1.0) / 65534.0 * range;
}
