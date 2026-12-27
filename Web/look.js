// What Centipede looks like: its own Metal shaders (Shaders.swift), translated. BBCGameKit/Web/page/render.js has the rest.
export const bloom = { threshold: 1.45, knee: 0.3, gain: 0.7 };
// The BBC picture's sprites are drawn with the smooth sampler too.
export const smooth = true;

export const backdrop = `void main() {
  vec2 w = vec2(cam.x + (uv.x - 0.5) * cam.z, cam.y + (0.5 - uv.y) * cam.w), arena = level.xy;
  float t = params.x;
  colour = vec4(0.0, 0.0, 0.0, 1.0);
  if (max(max(-w.x, w.x - arena.x), max(-w.y, w.y - arena.y)) > 0.0) return;

  // Dark slate tiles, one for each cell of the game.
  vec2 cell = floor(w / 24.0), f = fract(w / 24.0);
  float bevel = smoothstep(0.0, 0.065, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
  float vary = (hash21(cell + params.w * 7.0) - 0.5) * 0.045 + mod(cell.x + cell.y, 2.0) * 0.014;
  vec3 col = mix(vec3(0.022, 0.028, 0.036), rockB.rgb * 0.22, 0.32) * (0.94 + vary);
  col = mix(col * 0.62, col * 1.03, bevel);

  // Dashes along the top of the player's zone.
  float zone = step(w.y, level.z) * step(0.0, w.y);
  col += edge.rgb * (0.28 * step(0.35, fract(w.x / 18.0)) * exp(-abs(w.y - level.z) / 0.85));

  vec3 lit = vec3(0.0);
  for (int i = 0; i < 6; i++) {
    vec4 lp = lightPos(i);
    if (lp.w <= 0.0) continue;
    float dist = length(lp.xy - w);
    if (dist > lp.z) continue;
    float att = 1.0 - dist / lp.z;
    lit += lightCol(i).rgb * lp.w * att * att * att;
  }
  col += col * lit * 0.65 + lit * 0.022;

  // A red pulse while the centipede is in the player's zone.
  col += vec3(0.55, 0.06, 0.08) * level.w * (0.5 + 0.5 * sin(t * 8.0)) * 0.08 * zone;
  colour.rgb = col;
}`;

export const composite = `void main() {
  if (int(a.x + 0.5) == 2) {          // BBC Micro: straight from the sprites
    colour = vec4(clamp(drawn(scene, uv).rgb + flash.rgb, 0.0, 1.0) * a.w, 1.0);
    return;
  }
  vec3 col = aces((drawn(scene, uv).rgb + drawn(bloom, uv).rgb * a.y + flash.rgb) * 1.04);
  vec2 dir = uv - 0.5;
  colour = vec4(col * (1.0 - dot(dir, dir) * 0.16) * a.w, 1.0);
}`;
