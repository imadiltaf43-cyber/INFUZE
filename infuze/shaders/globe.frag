#version 460 core
// INFUZE launch globe: renders a lit 3D Earth per pixel.
//
// Every pixel inside the disc is turned into a point on the unit sphere, rotated by the
// globe's current orientation (any axis, so it can be viewed from every side) and mapped to
// the equirectangular Earth texture. Nothing is pre-wrapped around a mesh, so there is no
// texture seam, and the poles render correctly.

#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uCenter;     // globe centre in logical pixels
uniform float uRadius;    // globe radius in logical pixels
uniform vec3 uRot0;       // rows of the world -> view rotation matrix
uniform vec3 uRot1;
uniform vec3 uRot2;
uniform vec3 uLight;      // light direction in view space (normalised)
uniform vec3 uAtmo;       // atmosphere colour
uniform sampler2D uEarth; // equirectangular Earth texture

out vec4 fragColor;

const float PI = 3.14159265359;

void main() {
  vec2 p = (FlutterFragCoord().xy - uCenter) / uRadius;
  p.y = -p.y; // view space: y up
  float d = length(p);
  float aa = 1.5 / uRadius;

  // Atmosphere halo outside the disc, brighter on the lit side.
  vec2 dir = d > 0.0 ? p / d : vec2(0.0);
  float litSide = 0.35 + 0.65 * clamp(dot(dir, uLight.xy) + 0.4, 0.0, 1.0);
  float halo = pow(clamp(1.0 - (d - 1.0) / 0.16, 0.0, 1.0), 2.4) * 0.55 * litSide;

  float cover = 1.0 - smoothstep(1.0 - aa, 1.0, d);
  vec3 col = vec3(0.0);
  if (cover > 0.0) {
    float z = sqrt(max(0.0, 1.0 - d * d));
    vec3 n = vec3(p, z);
    // view -> world: transpose of the rotation matrix.
    vec3 w = uRot0 * n.x + uRot1 * n.y + uRot2 * n.z;
    float lat = asin(clamp(w.y, -1.0, 1.0));
    float lon = atan(w.x, w.z);
    vec2 uv = vec2(lon / (2.0 * PI) + 0.5, 0.5 - lat / PI);
    vec3 tex = texture(uEarth, uv).rgb;

    float diff = dot(n, uLight);
    vec3 day = tex * (0.42 + 0.95 * max(diff, 0.0));
    vec3 night = tex * vec3(0.26, 0.32, 0.48);
    col = mix(night, day, smoothstep(-0.25, 0.30, diff));

    // Sun glint on the oceans.
    float ocean = smoothstep(0.02, 0.18, tex.b - tex.r);
    vec3 h = normalize(uLight + vec3(0.0, 0.0, 1.0));
    col += vec3(0.85, 0.92, 1.0) * pow(max(dot(n, h), 0.0), 48.0) * 0.45 * ocean;

    // Atmospheric scattering towards the edge.
    float fres = pow(1.0 - z, 2.6);
    col = mix(col, uAtmo, fres * 0.7 * (0.3 + 0.7 * clamp(diff + 0.35, 0.0, 1.0)));
  }

  // Premultiplied output: sphere over its halo.
  vec3 rgb = col * cover + uAtmo * halo * (1.0 - cover);
  float a = cover + halo * (1.0 - cover);
  fragColor = vec4(rgb, a);
}
