#!/usr/bin/env python3
"""Generate 100% original built-in OrbPet sprite sheets, catalog.json, and reward.wav.

Produces:
  - assets/sprites/starlight_orb.png  ("星核球", 6144x1536, 24 cols x 6 rows x 256px)
  - assets/sprites/aurora_prism.png   ("极光晶核", 6144x1536, 24 cols x 6 rows x 256px)
  - assets/sprites/catalog.json
  - assets/sounds/reward.wav

Pure Python using Pillow + NumPy. Zero external or third-party assets.
"""

from __future__ import annotations

import json
import math
import os
import wave
from pathlib import Path

import numpy as np
from PIL import Image

CELL = 256
COLS = 24
ROWS = 6
ROW_NAMES = [
    "down",
    "rightdown",
    "rightup",
    "downWalk",
    "rightdownWalk",
    "rightupWalk",
]


# ---------------------------------------------------------------------------
# Vectorized Alpha Compositing & SDF Primitives (float32 premul / straight)
# ---------------------------------------------------------------------------


def make_grid(size: int = CELL) -> tuple[np.ndarray, np.ndarray]:
    """Normalized coordinate grid in [-1, 1], with +y pointing UP."""
    lin = (np.arange(size, dtype=np.float32) + 0.5) / size * 2.0 - 1.0
    xx, yy_down = np.meshgrid(lin, lin)
    yy = -yy_down
    return xx, yy


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    denom = edge1 - edge0
    if abs(denom) < 1e-6:
        denom = 1e-6 if denom >= 0 else -1e-6
    t = np.clip((x - edge0) / denom, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def composite_over(
    dst: np.ndarray, rgb: np.ndarray, alpha: np.ndarray
) -> np.ndarray:
    """Porter-Duff source-over compositing on straight-alpha float32 RGBA canvas."""
    a_src = np.clip(alpha, 0.0, 1.0)[..., None]
    a_dst = dst[..., 3:4]
    out_a = a_src + a_dst * (1.0 - a_src)
    safe_a = np.where(out_a > 1e-6, out_a, 1.0)
    out_rgb = (rgb * a_src + dst[..., :3] * a_dst * (1.0 - a_src)) / safe_a
    out = np.empty_like(dst)
    out[..., :3] = np.clip(out_rgb, 0.0, 1.0)
    out[..., 3:4] = np.clip(out_a, 0.0, 1.0)
    return out


def composite_add(
    dst: np.ndarray, rgb: np.ndarray, alpha: np.ndarray
) -> np.ndarray:
    """Additive luminous glow over canvas (increases alpha softly where glow lands)."""
    a = np.clip(alpha, 0.0, 1.0)[..., None]
    out = dst.copy()
    # Blend glow into premultiplied space, then convert back
    premul_rgb = dst[..., :3] * dst[..., 3:4] + rgb * a
    out_a = np.clip(dst[..., 3:4] + a * 0.85 * (1.0 - dst[..., 3:4]), 0.0, 1.0)
    safe_a = np.where(out_a > 1e-6, out_a, 1.0)
    out[..., :3] = np.clip(premul_rgb / safe_a, 0.0, 1.0)
    out[..., 3:4] = out_a
    return out


def rot_y(x: np.ndarray, y: np.ndarray, z: np.ndarray, ang: float):
    c, s = math.cos(ang), math.sin(ang)
    return x * c + z * s, y, -x * s + z * c


def rot_x(x: np.ndarray, y: np.ndarray, z: np.ndarray, ang: float):
    c, s = math.cos(ang), math.sin(ang)
    return x, y * c - z * s, y * s + z * c


def rot_z(x: np.ndarray, y: np.ndarray, z: np.ndarray, ang: float):
    c, s = math.cos(ang), math.sin(ang)
    return x * c - y * s, x * s + y * c, z


def draw_soft_disc(
    canvas: np.ndarray,
    xx: np.ndarray,
    yy: np.ndarray,
    cx: float,
    cy: float,
    radius: float,
    color: tuple[float, float, float],
    alpha: float = 1.0,
    softness: float = 0.015,
    additive: bool = False,
) -> np.ndarray:
    d = np.hypot(xx - cx, yy - cy)
    a = smoothstep(radius + softness, max(0.0, radius - softness), d) * alpha
    rgb = np.broadcast_to(np.array(color, dtype=np.float32), xx.shape + (3,))
    return composite_add(canvas, rgb, a) if additive else composite_over(canvas, rgb, a)


def draw_star_4pt(
    canvas: np.ndarray,
    xx: np.ndarray,
    yy: np.ndarray,
    cx: float,
    cy: float,
    radius: float,
    rot: float,
    color: tuple[float, float, float],
    alpha: float = 1.0,
    glow_color: tuple[float, float, float] | None = None,
) -> np.ndarray:
    dx = xx - cx
    dy = yy - cy
    c, s = math.cos(rot), math.sin(rot)
    ux = dx * c + dy * s
    uy = -dx * s + dy * c
    # Soft glow halo behind star
    if glow_color is not None:
        dist = np.hypot(dx, dy)
        halo = np.exp(-((dist / max(1e-4, radius * 1.1)) ** 2)) * 0.55 * alpha
        canvas = composite_add(
            canvas,
            np.broadcast_to(np.array(glow_color, dtype=np.float32), xx.shape + (3,)),
            halo,
        )
    # 4-point diamond star SDF via L0.55 norm
    ax = np.abs(ux) / max(1e-4, radius)
    ay = np.abs(uy) / max(1e-4, radius)
    star_metric = (ax**0.58 + ay**0.58) ** (1.0 / 0.58)
    mask = smoothstep(1.06, 0.72, star_metric) * alpha
    core = smoothstep(0.55, 0.15, np.hypot(ux, uy) / max(1e-4, radius)) * alpha
    rgb = np.broadcast_to(np.array(color, dtype=np.float32), xx.shape + (3,)).copy()
    rgb = rgb * (1.0 - 0.55 * core[..., None]) + np.array([1.0, 1.0, 1.0], dtype=np.float32) * (
        0.55 * core[..., None]
    )
    return composite_over(canvas, rgb, mask)


def draw_3d_ring(
    canvas: np.ndarray,
    xx: np.ndarray,
    yy: np.ndarray,
    cx: float,
    cy: float,
    radius: float,
    thickness: float,
    tilt_x: float,
    tilt_z: float,
    spin_phase: float,
    color_a: tuple[float, float, float],
    color_b: tuple[float, float, float],
    half: str,  # "back" or "front"
    alpha_scale: float = 0.85,
    bead_count: int = 2,
) -> np.ndarray:
    """Render back or front half of a tilted 3D luminous ring with traveling energy beads."""
    samples = 420
    ts = np.linspace(0.0, 2.0 * math.pi, samples, endpoint=False)
    rx = radius * np.cos(ts)
    ry = np.zeros_like(ts)
    rz = radius * np.sin(ts)

    # Rotate in 3D: tilt around X then around Z
    x1, y1, z1 = rot_x(rx, ry, rz, tilt_x)
    x2, y2, z2 = rot_z(x1, y1, z1, tilt_z)

    mask_half = (z2 <= 0.02) if half == "back" else (z2 >= -0.02)
    pts_x = cx + x2[mask_half]
    pts_y = cy + y2[mask_half]
    pts_z = z2[mask_half]
    pts_t = ts[mask_half]
    if len(pts_x) == 0:
        return canvas

    pad = thickness * 4.5 + 0.08
    x_min = max(0, int(((cx - radius - pad) * 0.5 + 0.5) * CELL))
    x_max = min(CELL, int(((cx + radius + pad) * 0.5 + 0.5) * CELL) + 1)
    y_min = max(0, int((-(cy + radius + pad) * 0.5 + 0.5) * CELL))
    y_max = min(CELL, int((-(cy - radius - pad) * 0.5 + 0.5) * CELL) + 1)
    if x_min >= x_max or y_min >= y_max:
        return canvas

    sub_x = xx[y_min:y_max, x_min:x_max]
    sub_y = yy[y_min:y_max, x_min:x_max]

    dx = sub_x[..., None] - pts_x[None, None, :]
    dy = sub_y[..., None] - pts_y[None, None, :]
    d2 = dx * dx + dy * dy
    idx = np.argmin(d2, axis=-1)
    min_d = np.sqrt(np.take_along_axis(d2, idx[..., None], axis=-1)[..., 0])
    nearest_t = pts_t[idx]
    nearest_z = pts_z[idx]

    depth_fac = 0.72 + 0.28 * np.clip((nearest_z / max(1e-4, radius) + 1.0) * 0.5, 0.0, 1.0)

    wave = 0.5 + 0.5 * np.cos(2.0 * nearest_t - spin_phase)
    ca = np.array(color_a, dtype=np.float32)
    cb = np.array(color_b, dtype=np.float32)
    ring_rgb = ca * (1.0 - wave[..., None]) + cb * wave[..., None]

    core_a = smoothstep(thickness * 1.15, thickness * 0.30, min_d) * alpha_scale * depth_fac
    bloom_a = np.exp(-((min_d / max(1e-4, thickness * 2.8)) ** 2)) * 0.42 * alpha_scale * depth_fac

    sub_canvas = canvas[y_min:y_max, x_min:x_max].copy()
    sub_canvas = composite_add(sub_canvas, ring_rgb, bloom_a)
    bright_rgb = np.clip(ring_rgb * 0.55 + 0.45, 0.0, 1.0)
    sub_canvas = composite_over(sub_canvas, bright_rgb, core_a)
    canvas[y_min:y_max, x_min:x_max] = sub_canvas

    for bi in range(bead_count):
        bt = spin_phase + bi * (2.0 * math.pi / bead_count)
        bx0 = radius * math.cos(bt)
        by0 = 0.0
        bz0 = radius * math.sin(bt)
        bx1, by1, bz1 = rot_x(bx0, by0, bz0, tilt_x)
        bx2, by2, bz2 = rot_z(bx1, by1, bz1, tilt_z)
        if (half == "back" and bz2 <= 0.0) or (half == "front" and bz2 > 0.0):
            canvas = draw_soft_disc(
                canvas, xx, yy, cx + bx2, cy + by2, thickness * 2.9, color_b, alpha=0.55, softness=thickness * 1.8, additive=True
            )
            canvas = draw_soft_disc(
                canvas, xx, yy, cx + bx2, cy + by2, thickness * 1.35, (1.0, 1.0, 1.0), alpha=0.95, softness=0.008
            )
    return canvas


def draw_polygon_2d(
    canvas: np.ndarray,
    xx: np.ndarray,
    yy: np.ndarray,
    pts: list[tuple[float, float]],
    rgb_field: np.ndarray | tuple[float, float, float],
    alpha: float = 1.0,
    aa: float = 0.008,
) -> np.ndarray:
    """Render a convex 2D polygon with analytical anti-aliased edges."""
    n = len(pts)
    # Determine winding so inward normals point inside
    area = 0.0
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        area += x0 * y1 - x1 * y0
    sign = 1.0 if area >= 0 else -1.0

    # Signed distance: positive outside, negative inside
    max_sd = np.full_like(xx, -1e6)
    for i in range(n):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % n]
        ex, ey = x1 - x0, y1 - y0
        elen = max(1e-6, math.hypot(ex, ey))
        # Outward unit normal for CCW polygon is (ey, -ex)/elen
        nx, ny = sign * ey / elen, -sign * ex / elen
        sd = (xx - x0) * nx + (yy - y0) * ny
        max_sd = np.maximum(max_sd, sd)

    mask = smoothstep(aa, -aa, max_sd) * alpha
    if isinstance(rgb_field, tuple):
        rgb = np.broadcast_to(np.array(rgb_field, dtype=np.float32), xx.shape + (3,))
    else:
        rgb = rgb_field
    return composite_over(canvas, rgb, mask)


# ---------------------------------------------------------------------------
# Skin 1: Starlight Orb ("星核球")
# ---------------------------------------------------------------------------


def render_starlight_orb_cell(
    xx: np.ndarray, yy: np.ndarray, row: int, frame: int
) -> Image.Image:
    """Render one 256x256 cell of Starlight Orb."""
    phase = 2.0 * math.pi * (frame / COLS)
    is_walk = row >= 3
    base_dir = row % 3  # 0=down, 1=rightdown, 2=rightup

    # Directional orientation (rot_x positive tilts +z downward, so negative pitch tilts face UP)
    if base_dir == 0:
        yaw = 0.06 * math.sin(phase)
        pitch = 0.04 - (0.04 if is_walk else 0.0)
        lean_x = 0.0
    elif base_dir == 1:
        yaw = 0.48 + 0.05 * math.sin(phase)
        pitch = 0.08
        lean_x = 0.03 if is_walk else 0.015
    else:
        yaw = 0.72 + 0.05 * math.sin(phase)
        pitch = -0.28
        lean_x = 0.035 if is_walk else 0.02

    bob_amp = 0.048 if is_walk else 0.036
    cy = 0.03 + bob_amp * math.sin(phase)
    cx = lean_x
    R = 0.445

    canvas = np.zeros((CELL, CELL, 4), dtype=np.float32)

    # 1. Soft ambient cyan starlight halo behind orb (strictly zeroed before cell boundary)
    d_center = np.hypot(xx - cx, yy - cy)
    halo_strength = 0.24 + (0.08 if is_walk else 0.0) + 0.04 * math.sin(phase * 2.0)
    halo_a = np.exp(-((d_center / 0.62) ** 2.2)) * smoothstep(0.95, 0.68, d_center) * halo_strength
    canvas = composite_add(
        canvas,
        np.broadcast_to(np.array([0.32, 0.88, 1.0], dtype=np.float32), xx.shape + (3,)),
        halo_a,
    )

    # 2. Walk boost ion thruster plume below/behind orb
    if is_walk:
        tx = cx - 0.14 * math.sin(yaw)
        ty = cy - R * 0.92
        plume_len = 0.28 + 0.07 * math.sin(phase * 3.0)
        px_rel = (xx - tx) / 0.16
        py_rel = (ty - yy) / plume_len
        in_plume = (py_rel >= -0.15) & (py_rel <= 1.25)
        taper = np.clip(1.0 - py_rel * 0.72, 0.15, 1.2)
        radial = np.abs(px_rel) / taper
        p_outer = np.where(
            in_plume,
            np.exp(-(radial**2) * 1.9) * smoothstep(1.2, 0.05, py_rel) * smoothstep(-0.15, 0.08, py_rel),
            0.0,
        )
        p_core = np.where(
            in_plume,
            np.exp(-(radial**2) * 5.5) * smoothstep(0.85, 0.0, py_rel) * smoothstep(-0.12, 0.08, py_rel),
            0.0,
        )
        canvas = composite_add(
            canvas,
            np.broadcast_to(np.array([0.16, 0.82, 1.0], dtype=np.float32), xx.shape + (3,)),
            p_outer * 0.68,
        )
        canvas = composite_add(
            canvas,
            np.broadcast_to(np.array([0.85, 0.99, 1.0], dtype=np.float32), xx.shape + (3,)),
            p_core * 0.82,
        )

    # 3. Back halves of dual holographic orbital rings
    ring1_spin = phase * (2.0 if is_walk else 1.0)
    ring2_spin = -phase * (2.0 if is_walk else 1.0) + 1.1
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.69, thickness=0.015,
        tilt_x=1.18, tilt_z=0.32 + 0.05 * math.sin(phase),
        spin_phase=ring1_spin,
        color_a=(0.24, 0.84, 1.0), color_b=(0.74, 0.98, 1.0),
        half="back", alpha_scale=0.86 if is_walk else 0.76, bead_count=2,
    )
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.61, thickness=0.011,
        tilt_x=1.22, tilt_z=-0.46 - 0.04 * math.cos(phase),
        spin_phase=ring2_spin,
        color_a=(0.45, 0.68, 1.0), color_b=(0.45, 0.96, 0.92),
        half="back", alpha_scale=0.72 if is_walk else 0.62, bead_count=1,
    )

    # 4. 3D Side Ear-Cap Pods (depth-sorted: back pod before sphere, front pod after sphere)
    pods = []
    for side in (-1.0, 1.0):
        px0, py0, pz0 = side * (R * 0.94), 0.04, 0.0
        px1, py1, pz1 = rot_x(px0, py0, pz0, pitch)
        px2, py2, pz2 = rot_y(px1, py1, pz1, yaw)
        pods.append((pz2, side, cx + px2, cy + py2))
    pods.sort(key=lambda item: item[0])

    def draw_pod(cv: np.ndarray, px: float, py: float, pz: float) -> np.ndarray:
        pod_r = 0.115 * (0.90 + 0.10 * (pz / R))
        dp = np.hypot((xx - px) / (pod_r * 0.78), (yy - py) / (pod_r * 1.12))
        mask = smoothstep(1.04, 0.90, dp)
        # Metallic cyan-silver pod shading
        nx_p = np.clip((xx - px) / (pod_r * 0.78), -1.0, 1.0)
        ny_p = np.clip((yy - py) / (pod_r * 1.12), -1.0, 1.0)
        nz_p = np.sqrt(np.clip(1.0 - nx_p * nx_p - ny_p * ny_p, 0.0, 1.0))
        ndotl = np.clip(nx_p * (-0.45) + ny_p * 0.65 + nz_p * 0.62, 0.0, 1.0)
        base_c = np.array([0.46, 0.78, 0.92], dtype=np.float32)
        hi_c = np.array([0.92, 0.98, 1.0], dtype=np.float32)
        pod_rgb = base_c * (0.45 + 0.55 * ndotl[..., None]) + hi_c * (ndotl[..., None] ** 5 * 0.55)
        cv = composite_over(cv, pod_rgb, mask)
        # Glowing cyan core dot inside pod
        cv = draw_soft_disc(cv, xx, yy, px, py, pod_r * 0.42, (0.35, 0.95, 1.0), alpha=0.92, softness=0.01)
        return cv

    # Draw back pod(s) behind sphere
    for pz, _, px, py in pods:
        if pz < 0.02:
            canvas = draw_pod(canvas, px, py, pz)

    # 5. Top Floating Crown Gem / Antenna
    ax0, ay0, az0 = 0.0, R + 0.125 + 0.015 * math.sin(phase * 2.0), 0.0
    ax1, ay1, az1 = rot_x(ax0, ay0, az0, pitch * 0.65)
    ax2, ay2, az2 = rot_y(ax1, ay1, az1, yaw * 0.45)
    ant_x, ant_y = cx + ax2, cy + ay2
    # Thin glowing stem
    stem_top_y = ant_y - 0.03
    stem_bot_y = cy + R * 0.88
    in_stem = (yy >= stem_bot_y) & (yy <= stem_top_y)
    stem_t = np.clip((yy - stem_bot_y) / max(1e-4, stem_top_y - stem_bot_y), 0.0, 1.0)
    stem_cx = cx + (ant_x - cx) * stem_t
    stem_a = np.where(in_stem, smoothstep(0.022, 0.008, np.abs(xx - stem_cx)), 0.0)
    canvas = composite_over(
        canvas,
        np.broadcast_to(np.array([0.74, 0.90, 0.98], dtype=np.float32), xx.shape + (3,)),
        stem_a,
    )
    # Glowing crown pearl
    canvas = draw_soft_disc(
        canvas, xx, yy, ant_x, ant_y, 0.095, (0.36, 0.94, 1.0), alpha=0.55, softness=0.06, additive=True
    )
    canvas = draw_soft_disc(
        canvas, xx, yy, ant_x, ant_y, 0.048, (0.76, 0.98, 1.0), alpha=1.0, softness=0.01
    )
    canvas = draw_soft_disc(
        canvas, xx, yy, ant_x - 0.012, ant_y + 0.014, 0.018, (1.0, 1.0, 1.0), alpha=0.95, softness=0.006
    )

    # 6. Main Pearlescent Ceramic Sphere Body (Vectorized 3D Shading)
    sx = (xx - cx) / R
    sy = (yy - cy) / R
    r2 = sx * sx + sy * sy
    r = np.sqrt(r2)
    sphere_mask = smoothstep(1.018, 0.986, r)
    sz = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))

    # Key light (upper-left-front), fill light (bottom-right aqua), Fresnel rim
    l_key = np.array([-0.46, 0.62, 0.64], dtype=np.float32)
    l_key /= np.linalg.norm(l_key)
    ndotl = np.clip(sx * l_key[0] + sy * l_key[1] + sz * l_key[2], 0.0, 1.0)

    # Halfway vector for glossy ceramic specular
    h_vec = l_key + np.array([0.0, 0.0, 1.0], dtype=np.float32)
    h_vec /= np.linalg.norm(h_vec)
    ndoth = np.clip(sx * h_vec[0] + sy * h_vec[1] + sz * h_vec[2], 0.0, 1.0)
    spec_sharp = ndoth**36 * 0.78
    spec_broad = ndoth**9 * 0.22

    # Cool aqua bounce light from underneath/right
    bounce = np.clip(sx * 0.35 - sy * 0.78 + sz * 0.25, 0.0, 1.0) ** 1.6
    fresnel = (1.0 - sz) ** 2.8

    # Base pearlescent white-cyan ceramic gradient
    col_shadow = np.array([0.52, 0.69, 0.84], dtype=np.float32)
    col_mid = np.array([0.86, 0.94, 0.99], dtype=np.float32)
    col_light = np.array([0.99, 1.00, 1.00], dtype=np.float32)

    shade = ndotl[..., None]
    body_rgb = np.where(
        shade < 0.55,
        col_shadow + (col_mid - col_shadow) * (shade / 0.55),
        col_mid + (col_light - col_mid) * ((shade - 0.55) / 0.45),
    )
    # Add aqua underglow bounce + luminous cyan Fresnel rim + crisp specular
    body_rgb = (
        body_rgb
        + np.array([0.16, 0.72, 0.94], dtype=np.float32) * (bounce[..., None] * 0.34)
        + np.array([0.42, 0.93, 1.00], dtype=np.float32) * (fresnel[..., None] * 0.42)
        + np.array([1.0, 1.0, 1.0], dtype=np.float32) * (spec_sharp[..., None] + spec_broad[..., None])
    )

    # Subtle 3D curved tech accent band along lower-equator
    bx_loc, by_loc, bz_loc = rot_y(sx, sy, sz, -yaw)
    bx_loc, by_loc, bz_loc = rot_x(bx_loc, by_loc, bz_loc, -pitch)
    seam = np.exp(-(((by_loc + 0.36) / 0.032) ** 2)) * 0.28
    body_rgb = body_rgb * (1.0 - seam[..., None]) + np.array([0.32, 0.78, 0.96], dtype=np.float32) * seam[..., None]

    # 7. Curved Dark-Sapphire Glass Visor Faceplate (projected in local 3D sphere coords!)
    # Local coords: front face is bz_loc > 0
    vx = bx_loc / 0.67
    vy = (by_loc - 0.04) / 0.45
    # Superellipse (squircle) visor mask
    visor_d = (np.abs(vx) ** 3.2 + np.abs(vy) ** 3.2) ** (1.0 / 3.2)
    in_front = bz_loc > 0.05
    visor_mask = np.where(in_front, smoothstep(1.03, 0.95, visor_d), 0.0)
    bezel_ring = np.where(
        in_front,
        smoothstep(1.10, 1.03, visor_d) * smoothstep(0.92, 0.99, visor_d),
        0.0,
    )

    # Deep navy-indigo glass visor shading with glossy top reflection
    v_grad = np.clip((vy + 1.0) * 0.5, 0.0, 1.0)[..., None]
    visor_rgb = (
        np.array([0.05, 0.11, 0.24], dtype=np.float32) * (1.0 - v_grad)
        + np.array([0.10, 0.22, 0.42], dtype=np.float32) * v_grad
    )
    # Glossy glass reflection arc on upper-left of visor
    gloss = np.exp(-(((vx + 0.28) / 0.48) ** 2 + ((vy - 0.52) / 0.24) ** 2)) * 0.34
    visor_rgb = visor_rgb + np.array([0.75, 0.95, 1.0], dtype=np.float32) * gloss[..., None]

    # Blend visor & cyan metallic bezel onto sphere
    bezel_rgb = np.array([0.34, 0.86, 0.99], dtype=np.float32)
    body_rgb = body_rgb * (1.0 - bezel_ring[..., None] * 0.65) + bezel_rgb * (bezel_ring[..., None] * 0.65)
    body_rgb = body_rgb * (1.0 - visor_mask[..., None]) + visor_rgb * visor_mask[..., None]

    # 8. Expressive Glowing LED Eyes + Cute Cheek Blush inside Visor
    # Blink smoothly at frames 17..19 during idle
    blink_factor = 1.0
    if not is_walk:
        if frame == 17 or frame == 19:
            blink_factor = 0.45
        elif frame == 18:
            blink_factor = 0.14

    eye_color = np.array([0.46, 0.98, 1.00], dtype=np.float32)
    eye_core = np.array([0.95, 1.00, 1.00], dtype=np.float32)
    eye_glow = np.zeros_like(xx)
    eye_solid = np.zeros_like(xx)

    for ex in (-0.33, 0.33):
        dx_e = (vx - ex) / 0.165
        if is_walk:
            # Energetic happy curved smile-arc eyes (^ ^)
            arc_y = 0.08 + 0.07 * (1.0 - np.clip(dx_e * dx_e, 0.0, 1.4))
            dy_e = (vy - arc_y) / 0.095
            dist_e = np.hypot(dx_e * 0.82, dy_e)
            # Clip cleanly to curved crescent
            arc_band = np.abs(vy - (0.04 + 0.10 * np.cos(np.clip(dx_e * 1.15, -1.5, 1.5))))
            mask_e = smoothstep(0.095, 0.042, arc_band) * smoothstep(1.22, 0.92, np.abs(dx_e))
            glow_e = np.exp(-((arc_band / 0.14) ** 2)) * smoothstep(1.55, 0.75, np.abs(dx_e))
            eye_solid = np.maximum(eye_solid, mask_e)
            eye_glow = np.maximum(eye_glow, glow_e * 0.85)
        else:
            # Cute glowing rounded capsule eyes with blink
            ey_h = max(0.055, 0.28 * blink_factor)
            dy_e = (vy - 0.06) / ey_h
            cap_d = (np.abs(dx_e) ** 2.6 + np.abs(dy_e) ** 2.6) ** (1.0 / 2.6)
            eye_solid = np.maximum(eye_solid, smoothstep(1.06, 0.78, cap_d))
            eye_glow = np.maximum(eye_glow, np.exp(-((cap_d / 1.35) ** 2)) * 0.78)

        # Tiny warm-pink cheek LED dots below eyes
        cheek_d = np.hypot((vx - ex * 1.42) / 0.12, (vy + 0.34) / 0.075)
        cheek_a = smoothstep(1.15, 0.45, cheek_d) * visor_mask * 0.55
        body_rgb = body_rgb * (1.0 - cheek_a[..., None]) + np.array([1.0, 0.58, 0.78], dtype=np.float32) * cheek_a[..., None]

    # Tiny happy glowing smile dot/arc between cheeks
    mouth_arc = np.abs(vy + 0.30 - 0.045 * (vx / 0.18) ** 2)
    mouth_a = smoothstep(0.042, 0.016, mouth_arc) * smoothstep(0.19, 0.12, np.abs(vx)) * visor_mask * 0.85

    eye_glow *= visor_mask
    eye_solid *= visor_mask
    body_rgb = np.clip(
        body_rgb
        + eye_color * (eye_glow[..., None] * 0.65)
        + eye_core * (eye_solid[..., None] * 0.92)
        + eye_color * (mouth_a[..., None] * 0.85),
        0.0,
        1.0,
    )

    # Subtle crisp outer rim outline so orb pops cleanly on BOTH light and dark wallpapers!
    outline_band = smoothstep(1.032, 1.008, r) * smoothstep(0.955, 0.985, r)
    outline_rgb = np.array([0.22, 0.44, 0.64], dtype=np.float32)
    body_rgb = body_rgb * (1.0 - outline_band[..., None] * 0.42) + outline_rgb * (outline_band[..., None] * 0.42)

    canvas = composite_over(canvas, np.clip(body_rgb, 0.0, 1.0), sphere_mask)

    # Draw front pod(s) in front of sphere
    for pz, _, px, py in pods:
        if pz >= 0.02:
            canvas = draw_pod(canvas, px, py, pz)

    # 9. Front halves of dual holographic orbital rings (depth-sorted IN FRONT of sphere!)
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.69, thickness=0.015,
        tilt_x=1.18, tilt_z=0.32 + 0.05 * math.sin(phase),
        spin_phase=ring1_spin,
        color_a=(0.24, 0.84, 1.0), color_b=(0.78, 0.99, 1.0),
        half="front", alpha_scale=0.92 if is_walk else 0.82, bead_count=2,
    )
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.61, thickness=0.011,
        tilt_x=1.22, tilt_z=-0.46 - 0.04 * math.cos(phase),
        spin_phase=ring2_spin,
        color_a=(0.45, 0.68, 1.0), color_b=(0.48, 0.98, 0.94),
        half="front", alpha_scale=0.78 if is_walk else 0.68, bead_count=1,
    )

    # 10. Crisp floating specular sparkle near crown
    sp_ang = phase + 0.6
    canvas = draw_star_4pt(
        canvas, xx, yy,
        cx - 0.34 + 0.04 * math.cos(sp_ang),
        cy + 0.42 + 0.04 * math.sin(sp_ang),
        radius=0.068 + 0.016 * math.sin(phase * 2.0),
        rot=phase * 0.5,
        color=(0.86, 0.99, 1.0),
        alpha=0.88,
        glow_color=(0.35, 0.92, 1.0),
    )

    rgba8 = np.clip(np.rint(canvas * 255.0), 0, 255).astype(np.uint8)
    return Image.fromarray(rgba8, mode="RGBA")


# ---------------------------------------------------------------------------
# Skin 2: Aurora Prism ("极光晶核")
# ---------------------------------------------------------------------------


def render_aurora_prism_cell(
    xx: np.ndarray, yy: np.ndarray, row: int, frame: int
) -> Image.Image:
    """Render one 256x256 cell of Aurora Prism (faceted amethyst-gold-teal crystal core)."""
    phase = 2.0 * math.pi * (frame / COLS)
    is_walk = row >= 3
    base_dir = row % 3  # 0=down, 1=rightdown, 2=rightup

    if base_dir == 0:
        yaw = 0.08 * math.sin(phase)
        pitch = 0.04
        lean_x = 0.0
    elif base_dir == 1:
        yaw = 0.44 + 0.05 * math.sin(phase)
        pitch = 0.08
        lean_x = 0.03 if is_walk else 0.015
    else:
        yaw = 0.68 + 0.05 * math.sin(phase)
        pitch = -0.26
        lean_x = 0.035 if is_walk else 0.02

    bob_amp = 0.052 if is_walk else 0.038
    cy = 0.02 + bob_amp * math.sin(phase)
    cx = lean_x

    canvas = np.zeros((CELL, CELL, 4), dtype=np.float32)

    # 1. Iridescent amethyst-teal aurora glow behind crystal (strictly zeroed before cell boundary)
    d_center = np.hypot(xx - cx, yy - cy)
    glow_mix = np.clip((yy - cy + 0.6) / 1.2, 0.0, 1.0)[..., None]
    aura_rgb = (
        np.array([0.18, 0.88, 0.82], dtype=np.float32) * (1.0 - glow_mix)
        + np.array([0.68, 0.36, 0.98], dtype=np.float32) * glow_mix
    )
    aura_a = np.exp(-((d_center / 0.60) ** 2.1)) * smoothstep(0.95, 0.68, d_center) * (0.30 if is_walk else 0.22)
    canvas = composite_add(canvas, aura_rgb, aura_a)

    # 2. Walk aurora stardust tail beneath crystal
    if is_walk:
        tx = cx - 0.10 * math.sin(yaw)
        ty = cy - 0.48
        px_r = (xx - tx) / 0.20
        py_r = (ty - yy) / (0.30 + 0.06 * math.sin(phase * 3.0))
        in_wake = (py_r >= -0.1) & (py_r <= 1.2)
        taper = np.clip(1.0 - py_r * 0.65, 0.2, 1.1)
        wake_a = np.where(
            in_wake,
            np.exp(-((px_r / taper) ** 2) * 2.2) * smoothstep(1.2, 0.05, py_r) * smoothstep(-0.1, 0.1, py_r),
            0.0,
        )
        wake_rgb = (
            np.array([0.22, 0.96, 0.84], dtype=np.float32) * (1.0 - np.clip(py_r, 0, 1)[..., None])
            + np.array([1.00, 0.84, 0.36], dtype=np.float32) * np.clip(py_r, 0, 1)[..., None]
        )
        canvas = composite_add(canvas, wake_rgb, wake_a * 0.64)

    # 3. Golden filigree orbital ring (back half)
    ring_spin = phase * (2.0 if is_walk else 1.0)
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.67, thickness=0.012,
        tilt_x=1.14, tilt_z=-0.26 + 0.04 * math.sin(phase),
        spin_phase=ring_spin,
        color_a=(0.98, 0.82, 0.36), color_b=(0.30, 0.96, 0.86),
        half="back", alpha_scale=0.84, bead_count=2,
    )

    # 4. Orbiting mini-stars (wider orbit so they frame crystal cleanly without colliding with face)
    orbit_stars = []
    for si in range(3):
        st = phase * (2.0 if is_walk else 1.0) + si * (2.0 * math.pi / 3.0) + 0.45
        sr = 0.72 + 0.03 * math.sin(phase + si)
        sx0 = sr * math.cos(st)
        sy0 = 0.14 * math.sin(st * 2.0 + si) + 0.06
        sz0 = sr * math.sin(st)
        sx1, sy1, sz1 = rot_x(sx0, sy0, sz0, 0.35)
        star_cols = [
            ((1.0, 0.92, 0.56), (1.0, 0.78, 0.24)),
            ((0.52, 1.0, 0.92), (0.18, 0.88, 0.82)),
            ((0.88, 0.72, 1.0), (0.68, 0.38, 0.98)),
        ]
        orbit_stars.append((sz1, cx + sx1, cy + sy1, star_cols[si], 0.062 + 0.010 * (sz1 / sr)))
    orbit_stars.sort(key=lambda s: s[0])

    for sz1, sx1, sy1, (sc, gc), srad in orbit_stars:
        if sz1 <= 0.0:
            canvas = draw_star_4pt(canvas, xx, yy, sx1, sy1, srad, phase + sz1, sc, alpha=0.86, glow_color=gc)

    # 5. Floating Crystal Wing-Shards (spaced cleanly outside crystal silhouette)
    flutter = 0.16 * math.sin(phase * (2.0 if is_walk else 1.0))
    sweep = -0.08 if is_walk else 0.0
    shards = []
    for side in (-1.0, 1.0):
        ax, ay, az = side * 0.58, 0.05 + 0.03 * math.sin(phase + side), sweep
        local_pts = [
            (0.0, 0.17, 0.0),
            (side * 0.13, 0.02 + flutter * 0.35, -0.02),
            (0.0, -0.15, 0.0),
            (-side * 0.08, 0.0, 0.04),
        ]
        proj = []
        z_avg = 0.0
        for lx, ly, lz in local_pts:
            px, py, pz = ax + lx, ay + ly, az + lz
            px, py, pz = rot_x(px, py, pz, pitch)
            px, py, pz = rot_y(px, py, pz, yaw)
            proj.append((cx + px, cy + py))
            z_avg += pz
        z_avg /= len(local_pts)
        shards.append((z_avg, side, proj))
    shards.sort(key=lambda s: s[0])

    def draw_shard(cv: np.ndarray, side: float, pts: list[tuple[float, float]]) -> np.ndarray:
        col = (0.34, 0.92, 0.88) if side > 0 else (0.74, 0.52, 0.98)
        # Golden rim slightly expanded or crisp fill
        cv = draw_polygon_2d(cv, xx, yy, pts, col, alpha=0.92, aa=0.008)
        # Inner bright crystal highlight triangle
        inner = [
            ((pts[0][0] * 0.72 + pts[2][0] * 0.28), (pts[0][1] * 0.72 + pts[2][1] * 0.28)),
            ((pts[1][0] * 0.65 + pts[3][0] * 0.35), (pts[1][1] * 0.65 + pts[3][1] * 0.35)),
            ((pts[3][0] * 0.75 + pts[1][0] * 0.25), (pts[3][1] * 0.75 + pts[1][1] * 0.25)),
        ]
        cv = draw_polygon_2d(cv, xx, yy, inner, (0.96, 0.98, 1.0), alpha=0.58, aa=0.01)
        return cv

    for z_avg, side, pts in shards:
        if z_avg < 0.0:
            canvas = draw_shard(canvas, side, pts)

    # 6. Main 3D Faceted Octahedral-Prism Crystal Body (proper back-face culled / depth-sorted facets!)
    # 10-vertex faceted jewel: top apex, bottom apex, upper ring (4 verts), lower ring (4 verts)
    w_top = 0.36
    w_mid = 0.43
    h_apex = 0.56
    h_band = 0.14
    verts_local = [
        (0.0, h_apex, 0.0),          # 0: top apex
        (0.0, -h_apex * 0.92, 0.0),  # 1: bottom apex
        # Upper ring (front-left, front-right, back-right, back-left)
        (-w_top * 0.72, h_band, w_top * 0.74),    # 2
        (w_top * 0.72, h_band, w_top * 0.74),     # 3
        (w_top * 0.72, h_band, -w_top * 0.74),    # 4
        (-w_top * 0.72, h_band, -w_top * 0.74),   # 5
        # Lower ring (slightly wider)
        (-w_mid * 0.72, -h_band, w_mid * 0.74),   # 6
        (w_mid * 0.72, -h_band, w_mid * 0.74),    # 7
        (w_mid * 0.72, -h_band, -w_mid * 0.74),   # 8
        (-w_mid * 0.72, -h_band, -w_mid * 0.74),  # 9
    ]

    # Transform vertices by pitch & yaw
    verts_3d = []
    for vx, vy, vz in verts_local:
        x1, y1, z1 = rot_x(vx, vy, vz, pitch)
        x2, y2, z2 = rot_y(x1, y1, z1, yaw)
        verts_3d.append((x2, y2, z2))

    # Faces with CCW outward winding
    faces = [
        # Top cap triangles
        ([0, 2, 3], "top_front"),
        ([0, 3, 4], "top_right"),
        ([0, 4, 5], "top_back"),
        ([0, 5, 2], "top_left"),
        # Middle band quads
        ([2, 6, 7, 3], "mid_front"),
        ([3, 7, 8, 4], "mid_right"),
        ([4, 8, 9, 5], "mid_back"),
        ([5, 9, 6, 2], "mid_left"),
        # Bottom cap triangles
        ([1, 7, 6], "bot_front"),
        ([1, 8, 7], "bot_right"),
        ([1, 9, 8], "bot_back"),
        ([1, 6, 9], "bot_left"),
    ]

    key_dir = np.array([-0.42, 0.64, 0.64], dtype=np.float32)
    key_dir /= np.linalg.norm(key_dir)

    # Sort visible front-facing facets back-to-front by centroid z
    visible_facets = []
    for f_idx, f_tag in faces:
        v0 = np.array(verts_3d[f_idx[0]], dtype=np.float32)
        v1 = np.array(verts_3d[f_idx[1]], dtype=np.float32)
        v2 = np.array(verts_3d[f_idx[2]], dtype=np.float32)
        normal = np.cross(v1 - v0, v2 - v0)
        nlen = float(np.linalg.norm(normal))
        if nlen < 1e-6:
            continue
        normal /= nlen
        if normal[2] <= 0.06:
            continue  # Strictly back-facing or edge-on
        z_cent = sum(verts_3d[i][2] for i in f_idx) / len(f_idx)
        visible_facets.append((z_cent, f_idx, f_tag, normal))
    visible_facets.sort(key=lambda item: item[0])

    # Render each visible facet with iridescent amethyst -> aurora-teal -> gold specular shading
    for _, f_idx, f_tag, normal in visible_facets:
        pts_2d = [(cx + verts_3d[i][0], cy + verts_3d[i][1]) for i in f_idx]
        ndotl = float(np.clip(np.dot(normal, key_dir), 0.0, 1.0))
        h_vec = key_dir + np.array([0.0, 0.0, 1.0], dtype=np.float32)
        h_vec /= np.linalg.norm(h_vec)
        spec = float(np.clip(np.dot(normal, h_vec), 0.0, 1.0)) ** 18

        if f_tag.startswith("top"):
            base_a = np.array([0.58, 0.36, 0.92], dtype=np.float32)
            base_b = np.array([0.90, 0.72, 1.00], dtype=np.float32)
        elif f_tag == "mid_front":
            # Deep sapphire-amethyst crystal window so glowing golden-aqua eyes pop with crisp contrast
            base_a = np.array([0.08, 0.08, 0.24], dtype=np.float32)
            base_b = np.array([0.16, 0.14, 0.40], dtype=np.float32)
        elif f_tag.startswith("mid"):
            base_a = np.array([0.28, 0.24, 0.66], dtype=np.float32)
            base_b = np.array([0.22, 0.76, 0.86], dtype=np.float32)
        else:
            base_a = np.array([0.12, 0.60, 0.74], dtype=np.float32)
            base_b = np.array([0.32, 0.92, 0.84], dtype=np.float32)

        ys_f = [p[1] for p in pts_2d]
        y_lo, y_hi = min(ys_f), max(ys_f)
        grad = np.clip((yy - y_lo) / max(1e-4, y_hi - y_lo), 0.0, 1.0)[..., None]
        facet_rgb = base_a * (1.0 - grad) + base_b * grad
        shimmer = (0.90 + 0.14 * ndotl) if f_tag == "mid_front" else (0.82 + 0.32 * ndotl + 0.05 * math.sin(phase * 2.0 + normal[0] * 3.0))
        spec_w = 0.18 if f_tag == "mid_front" else 0.50
        facet_rgb = np.clip(
            facet_rgb * shimmer + np.array([1.0, 0.94, 0.76], dtype=np.float32) * (spec * spec_w),
            0.0,
            1.0,
        )
        canvas = draw_polygon_2d(canvas, xx, yy, pts_2d, facet_rgb, alpha=0.98, aa=0.007)

        # Delicate warm-gold crystal facet highlights (soft, non-stark)
        for ei in range(len(pts_2d)):
            x0, y0 = pts_2d[ei]
            x1, y1 = pts_2d[(ei + 1) % len(pts_2d)]
            ex, ey = x1 - x0, y1 - y0
            elen2 = max(1e-6, ex * ex + ey * ey)
            t = np.clip(((xx - x0) * ex + (yy - y0) * ey) / elen2, 0.0, 1.0)
            dist = np.hypot(xx - (x0 + ex * t), yy - (y0 + ey * t))
            edge_a = smoothstep(0.010, 0.002, dist) * (0.38 if f_tag == "mid_front" else 0.24)
            canvas = composite_add(
                canvas,
                np.broadcast_to(np.array([1.0, 0.88, 0.56], dtype=np.float32), xx.shape + (3,)),
                edge_a,
            )

    # 7. Expressive Golden-Aqua Starlight Eyes on Front Facet (mapped cleanly into mid_front 3D plane!)
    # Compute mid_front center & basis vectors in 2D projected space
    fl_top = verts_3d[2]
    fr_top = verts_3d[3]
    fl_bot = verts_3d[6]
    fr_bot = verts_3d[7]
    fc_x = cx + 0.25 * (fl_top[0] + fr_top[0] + fl_bot[0] + fr_bot[0])
    fc_y = cy + 0.25 * (fl_top[1] + fr_top[1] + fl_bot[1] + fr_bot[1])
    fc_z = 0.25 * (fl_top[2] + fr_top[2] + fl_bot[2] + fr_bot[2])

    if fc_z > 0.06:
        # Local right & up axes of front facet in screen coords
        ux = 0.5 * ((fr_top[0] - fl_top[0]) + (fr_bot[0] - fl_bot[0])) * 0.5
        uy = 0.5 * ((fr_top[1] - fl_top[1]) + (fr_bot[1] - fl_bot[1])) * 0.5
        vx_axis = 0.5 * ((fl_top[0] - fl_bot[0]) + (fr_top[0] - fr_bot[0])) * 0.5
        vy_axis = 0.5 * ((fl_top[1] - fl_bot[1]) + (fr_top[1] - fr_bot[1])) * 0.5

        blink_fac = 1.0
        if not is_walk:
            if frame == 14 or frame == 16:
                blink_fac = 0.45
            elif frame == 15:
                blink_fac = 0.14

        for side in (-0.42, 0.42):
            ex = fc_x + ux * side + vx_axis * 0.08
            ey = fc_y + uy * side + vy_axis * 0.08
            # Perspective width based on ux magnitude
            ew = max(0.018, math.hypot(ux, uy) * 0.22)
            eh = max(0.014, math.hypot(vx_axis, vy_axis) * (0.42 if not is_walk else 0.34) * blink_fac)

            if is_walk:
                # Radiant diamond-star happy eyes during flight
                canvas = draw_star_4pt(
                    canvas, xx, yy, ex, ey,
                    radius=ew * 1.35, rot=0.0,
                    color=(1.0, 0.96, 0.72), alpha=0.98,
                    glow_color=(1.0, 0.82, 0.34),
                )
            else:
                # Expressive glowing golden-aqua almond/diamond eyes with crisp contrast
                dx_e = (xx - ex) / (ew * 0.88)
                dy_e = (yy - ey) / (eh * 0.88)
                d_eye = np.hypot(dx_e, dy_e)
                glow = np.exp(-((d_eye / 1.25) ** 2)) * 0.55
                solid = smoothstep(1.02, 0.62, d_eye)
                canvas = composite_add(
                    canvas,
                    np.broadcast_to(np.array([1.0, 0.84, 0.36], dtype=np.float32), xx.shape + (3,)),
                    glow,
                )
                canvas = composite_over(
                    canvas,
                    np.broadcast_to(np.array([1.0, 0.99, 0.90], dtype=np.float32), xx.shape + (3,)),
                    solid,
                )

    # Front wing-shards
    for z_avg, side, pts in shards:
        if z_avg >= 0.0:
            canvas = draw_shard(canvas, side, pts)

    # 8. Front half of golden filigree ring
    canvas = draw_3d_ring(
        canvas, xx, yy, cx, cy,
        radius=0.67, thickness=0.012,
        tilt_x=1.14, tilt_z=-0.26 + 0.04 * math.sin(phase),
        spin_phase=ring_spin,
        color_a=(0.98, 0.84, 0.38), color_b=(0.36, 0.98, 0.88),
        half="front", alpha_scale=0.90, bead_count=2,
    )

    # 9. Front orbiting mini-stars
    for sz1, sx1, sy1, (sc, gc), srad in orbit_stars:
        if sz1 > 0.0:
            canvas = draw_star_4pt(canvas, xx, yy, sx1, sy1, srad, phase + sz1, sc, alpha=0.96, glow_color=gc)

    rgba8 = np.clip(np.rint(canvas * 255.0), 0, 255).astype(np.uint8)
    return Image.fromarray(rgba8, mode="RGBA")


# ---------------------------------------------------------------------------
# Sprite Sheet Assembly & Synthesized Original reward.wav
# ---------------------------------------------------------------------------


def build_sheet(render_fn, out_path: Path) -> None:
    xx, yy = make_grid(CELL)
    sheet = Image.new("RGBA", (CELL * COLS, CELL * ROWS), (0, 0, 0, 0))
    for r in range(ROWS):
        for c in range(COLS):
            cell = render_fn(xx, yy, r, c)
            sheet.paste(cell, (c * CELL, r * CELL))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, format="PNG", optimize=True)
    print(f"wrote {out_path} ({sheet.width}x{sheet.height}, {out_path.stat().st_size:,} bytes)")


def synthesize_reward_wav(out_path: Path) -> None:
    """Synthesize a crisp, pleasant original sparkle-chime reward.wav (44.1kHz, 16-bit mono)."""
    sr = 44100
    duration = 0.88
    n = int(sr * duration)
    t = np.arange(n, dtype=np.float64) / sr
    sig = np.zeros(n, dtype=np.float64)

    # Bright C-major-9 ascending celesta/bell arpeggio: C6, E6, G6, B6, C7
    notes = [
        (0.00, 1046.50, 0.34, 0.38),
        (0.075, 1318.51, 0.30, 0.40),
        (0.150, 1567.98, 0.28, 0.44),
        (0.225, 1975.53, 0.24, 0.48),
        (0.300, 2093.00, 0.36, 0.56),
    ]
    for onset, freq, amp, decay in notes:
        dt = t - onset
        active = dt >= 0.0
        dt_pos = np.where(active, dt, 0.0)
        env = np.where(
            active,
            (1.0 - np.exp(-dt_pos / 0.005)) * np.exp(-dt_pos / decay),
            0.0,
        )
        # Fundamental + warm 2nd harmonic + crystalline 3rd harmonic shimmer
        tone = (
            1.00 * np.sin(2.0 * math.pi * freq * dt_pos)
            + 0.32 * np.sin(2.0 * math.pi * (freq * 2.0) * dt_pos) * np.exp(-dt_pos / (decay * 0.55))
            + 0.14 * np.sin(2.0 * math.pi * (freq * 3.0) * dt_pos) * np.exp(-dt_pos / (decay * 0.30))
        )
        sig += amp * env * tone

    # Gentle master fade-out on final 40ms to guarantee zero click
    fade_n = int(sr * 0.04)
    sig[-fade_n:] *= np.linspace(1.0, 0.0, fade_n)

    # Normalize cleanly to -2 dBFS
    peak = float(np.max(np.abs(sig)))
    if peak > 1e-6:
        sig = sig / peak * 0.78

    pcm = np.clip(np.rint(sig * 32767.0), -32768, 32767).astype("<i2")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())
    print(f"wrote {out_path} ({duration:.2f}s, {out_path.stat().st_size:,} bytes)")


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    sprites_dir = root / "assets" / "sprites"
    sounds_dir = root / "assets" / "sounds"

    build_sheet(render_starlight_orb_cell, sprites_dir / "starlight_orb.png")
    build_sheet(render_aurora_prism_cell, sprites_dir / "aurora_prism.png")

    catalog = {
        "cellSize": CELL,
        "cols": COLS,
        "rows": ROWS,
        "fps": 24,
        "rowNames": ROW_NAMES,
        "skins": [
            {
                "id": "starlight_orb",
                "name": "星核球",
                "image": "starlight_orb.png",
                "cellSize": CELL,
                "cols": COLS,
                "rows": ROWS,
                "rowNames": ROW_NAMES,
                "scaleFactor": 1.0,
                "fps": 24,
            },
            {
                "id": "aurora_prism",
                "name": "极光晶核",
                "image": "aurora_prism.png",
                "cellSize": CELL,
                "cols": COLS,
                "rows": ROWS,
                "rowNames": ROW_NAMES,
                "scaleFactor": 1.0,
                "fps": 24,
            },
        ],
    }
    cat_path = sprites_dir / "catalog.json"
    cat_path.write_text(
        json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"wrote {cat_path}")

    synthesize_reward_wav(sounds_dir / "reward.wav")


if __name__ == "__main__":
    main()
