// Lets a tree, log or rock fade in when it first comes into view instead of popping up (managers/streaming.gd
// fade_in_new sets `appear` from 0 to 1 over about a second). A dither, so the thing stays solid and sorts like
// any other: more and more of its pixels are drawn. Call appear_dither() first thing in fragment().
instance uniform float appear : hint_range(0.0, 1.0) = 1.0;
void appear_dither(vec2 frag) {
	if (appear < 1.0 && fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715)))) > appear) {
		discard;
	}
}
