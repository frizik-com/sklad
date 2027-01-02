#version 460 core
// Жидкое стекло. Оптика (форма края и закон Снеллиуса) взята из библиотеки
// Liquid Glass, Copyright (c) 2026 millkivey, MIT: https://github.com/millkivey/liquid-glass
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;    // размер стекла
uniform vec2 uOrigin;  // где оно на экране
uniform vec2 uScreen;  // размер экрана
uniform vec2 uImage;   // размер картинки фона
uniform float uRadius;
uniform float uBezel;  // ширина скруглённого края
uniform float uDepth;  // толщина стекла
uniform float uFrost;  // матовость середины, 0..1
uniform vec4 uTint;    // цвет стекла
uniform float uZoom;
uniform float uBright;
uniform float uDpr;
uniform sampler2D uSharp;
uniform sampler2D uSoft;

out vec4 fragColor;

float box(vec2 p, vec2 half_, float r) {
  vec2 q = abs(p) - half_ + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// точка экрана -> точка картинки, как BoxFit.cover
vec2 cover(vec2 p) {
  float s = max(uScreen.x / uImage.x, uScreen.y / uImage.y);
  vec2 size = uImage * s;
  return clamp((p - (uScreen - size) * 0.5) / size, 0.001, 0.999);
}

void main() {
  vec2 local = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  vec2 p = local - halfSize;
  float r = min(uRadius, min(halfSize.x, halfSize.y));
  float sd = box(p, halfSize, r);
  float alpha = clamp(0.5 - sd * uDpr, 0.0, 1.0);
  if (alpha <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  float d = max(-sd, 0.0);
  float bezel = max(1.0, min(uBezel, min(halfSize.x, halfSize.y)));

  // направление наружу
  vec2 e = vec2(0.5, 0.0);
  vec2 n = vec2(box(p + e.xy, halfSize, r) - box(p - e.xy, halfSize, r),
                box(p + e.yx, halfSize, r) - box(p - e.yx, halfSize, r));
  n /= max(length(n), 0.0001);

  // изгиб луча: sin(a) = 1.5 * sin(b)
  float bend = 0.0;
  if (d < bezel) {
    float t = clamp(d / bezel, 0.04, 0.999);
    float u = 1.0 - t;
    float base = 1.0 - u * u * u * u;
    float h = pow(base, 0.25);
    float slope = pow(base, -0.75) * u * u * u * uDepth / bezel;
    float a = atan(slope);
    float b = asin(sin(a) / 1.5);
    bend = (h * uDepth + 10.0) * tan(a - b);
  }

  vec2 at = uOrigin + halfSize + p / uZoom - n * bend;
  // радуга у края
  vec2 ca = n * 2.2 * clamp(1.0 - d / bezel, 0.0, 1.0);
  vec3 sharp = vec3(texture(uSharp, cover(at - ca)).r,
                    texture(uSharp, cover(at)).g,
                    texture(uSharp, cover(at + ca)).b);
  vec3 soft = texture(uSoft, cover(at)).rgb;
  float inside = smoothstep(0.0, bezel, d);
  vec3 col = mix(sharp, soft, uFrost * inside);

  float grey = dot(col, vec3(0.299, 0.587, 0.114));
  col = mix(vec3(grey), col, 1.4) * uBright;
  col = mix(col, uTint.rgb, uTint.a * (0.45 + 0.55 * inside));

  // свет: яркая линия на краю, сильнее сверху слева и снизу справа
  float facing = abs(dot(n, vec2(-0.6, -0.8)));
  float line = 1.0 - smoothstep(0.4, 1.8, d);
  col += line * (0.12 + 0.55 * facing * facing * facing);
  col += (1.0 - smoothstep(0.0, bezel * 0.6, d)) * 0.05 * facing;

  fragColor = vec4(clamp(col, 0.0, 1.0) * alpha, alpha);
}
