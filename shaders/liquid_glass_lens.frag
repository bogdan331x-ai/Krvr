#include <flutter/runtime_effect.glsl>

// Backdrop lens used through ImageFilter.shader. The engine sets uSize and
// uBackdrop. All other values are in physical pixels of the backdrop texture.
uniform vec2 uSize;
uniform vec4 uRect;
uniform float uRadius;
uniform vec2 uTouch;
uniform float uRipple;
uniform float uFrost;
uniform float uRefraction;
uniform sampler2D uBackdrop;

out vec4 fragColor;

vec4 sampleBackdrop(vec2 position) {
  vec2 uv = clamp(position / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv);
}

// Keeps a sample point inside the rounded surface, a few pixels from its edge,
// so corners never pull in pixels from outside the capsule.
vec2 clampToCapsule(vec2 position, vec2 halfSize, float radius) {
  const float inset = 3.0;
  vec2 innerHalf = max(halfSize - inset, vec2(0.0));
  float innerRadius = clamp(radius - inset, 0.0, min(innerHalf.x, innerHalf.y));
  vec2 core = innerHalf - innerRadius;
  vec2 centered = position - uRect.xy - halfSize;
  vec2 nearest = clamp(centered, -core, core);
  vec2 outward = centered - nearest;
  float reach = length(outward);
  if (reach > innerRadius) {
    outward *= innerRadius / reach;
  }
  return uRect.xy + halfSize + nearest + outward;
}

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 halfSize = max(uRect.zw * 0.5, vec2(1.0));
  vec2 centered = position - uRect.xy - halfSize;
  float radius = min(uRadius, min(halfSize.x, halfSize.y));
  vec2 corner = abs(centered) - (halfSize - radius);
  float distanceToEdge =
      length(max(corner, vec2(0.0))) + min(max(corner.x, corner.y), 0.0) - radius;
  // Outside the surface rect nothing is displaced, so a coordinate mismatch
  // degrades to plain frosting instead of visible artifacts.
  float inside = 1.0 - step(0.5, distanceToEdge);
  float meniscus = max(min(halfSize.x, halfSize.y) * 0.55, 1.0);
  float edge =
      inside * pow(clamp(1.0 + distanceToEdge / meniscus, 0.0, 1.0), 2.5);

  vec2 normal = corner.x > corner.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
  if (corner.x > 0.0 && corner.y > 0.0) {
    normal = normalize(corner);
  }
  normal *= sign(centered);

  // Meniscus bend at the rim plus a slight radial distortion.
  vec2 offset = -normal * edge * uRefraction -
                centered / halfSize * edge * uRefraction * 0.3;

  if (uRipple > 0.0 && uRipple < 1.0) {
    vec2 fromTouch = centered + halfSize - uTouch * uRect.zw;
    float travelled = (length(fromTouch) - uRipple * length(uRect.zw)) /
                      max(uRefraction * 1.6, 1.0);
    float wave = exp(-travelled * travelled) * (1.0 - uRipple) * inside;
    offset += normalize(fromTouch + vec2(0.001)) * wave * uRefraction;
  }

  // Refraction fades out over the last two pixels.
  offset *= clamp(-distanceToEdge / 2.0, 0.0, 1.0);

  // Single-pass frost on a golden-angle disk; sharper at the rim.
  float frost = uFrost * (1.0 - 0.7 * edge);
  bool clipped = distanceToEdge <= 0.5;
  vec4 color = vec4(0.0);
  for (int i = 0; i < 28; i++) {
    float ring = float(i);
    float angle = ring * 2.39996;
    vec2 tap = vec2(cos(angle), sin(angle)) * sqrt(ring / 28.0) * frost;
    vec2 point = position + offset + tap;
    if (clipped) {
      point = clampToCapsule(point, halfSize, radius);
    }
    color += sampleBackdrop(point);
  }
  color /= 28.0;

  // The rim catches more light over dark backgrounds than over snow.
  float luminance = dot(color.rgb, vec3(0.2126, 0.7152, 0.0722));
  color.rgb += vec3(edge * 0.09 * (1.0 - luminance)) * color.a;
  fragColor = color;
}
