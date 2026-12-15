#!/usr/bin/env python3
"""General-purpose OrbPet skin packer.

Converts an animated GIF / APNG / WebP OR a directory of PNG frames into a
standard OrbPet external skin pack (spritesheet.png + skin.json).

Examples:
  python3 tools/pack_skin.py --input my_pet.gif --id my_pet --name "我的桌宠" --install
  python3 tools/pack_skin.py --input ./frames_dir --id cat_orb --name "小猫球" --output ./out/cat_orb
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

from PIL import Image, ImageSequence

SUPPORTED_ANIM_EXTS = {".gif", ".apng", ".webp", ".png"}
SUPPORTED_FRAME_EXTS = {".png", ".webp", ".gif", ".jpg", ".jpeg"}


def natural_sort_key(path: Path) -> list[int | str]:
    parts = re.split(r"(\d+)", path.name)
    return [int(p) if p.isdigit() else p.lower() for p in parts]


def sanitize_id(raw_id: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_-]+", "_", raw_id.strip()).strip("_")
    if not cleaned:
        raise ValueError("Skin --id must contain at least one alphanumeric character.")
    return cleaned


def load_frames(input_path: Path) -> list[Image.Image]:
    if not input_path.exists():
        raise FileNotFoundError(f"Input path does not exist: {input_path}")

    frames: list[Image.Image] = []
    if input_path.is_dir():
        files = sorted(
            [
                p
                for p in input_path.iterdir()
                if p.is_file()
                and not p.name.startswith(".")
                and p.suffix.lower() in SUPPORTED_FRAME_EXTS
            ],
            key=natural_sort_key,
        )
        if not files:
            raise ValueError(f"No image frames found in directory: {input_path}")
        for f in files:
            with Image.open(f) as im:
                frames.append(im.convert("RGBA"))
        return frames

    if input_path.suffix.lower() not in SUPPORTED_ANIM_EXTS:
        raise ValueError(
            f"Unsupported input file '{input_path.suffix}'. "
            "Use .gif, .apng, .webp, .png, or a directory of image frames."
        )

    with Image.open(input_path) as im:
        for frame in ImageSequence.Iterator(im):
            frames.append(frame.convert("RGBA"))

    if not frames:
        raise ValueError(f"No readable frames found in: {input_path}")
    return frames


def downsample_frames(frames: list[Image.Image], max_frames: int) -> list[Image.Image]:
    if max_frames <= 0 or len(frames) <= max_frames:
        return frames
    n = len(frames)
    indices = [int(round(i * (n - 1) / max(1, max_frames - 1))) for i in range(max_frames)]
    # Ensure strict monotonicity & exact count when possible
    selected: list[Image.Image] = []
    for idx in indices:
        selected.append(frames[min(max(idx, 0), n - 1)])
    return selected


def pack_frames_to_sheet(
    frames: list[Image.Image], cell_size: int, padding_ratio: float = 0.04
) -> Image.Image:
    """Aspect-fit and center all frames consistently into 1 row x N cols RGBA sheet."""
    max_w = max(f.width for f in frames)
    max_h = max(f.height for f in frames)
    usable = max(1, int(round(cell_size * (1.0 - 2.0 * padding_ratio))))
    shared_scale = min(usable / max(1, max_w), usable / max(1, max_h))

    sheet = Image.new("RGBA", (cell_size * len(frames), cell_size), (0, 0, 0, 0))
    for i, frame in enumerate(frames):
        new_w = max(1, int(round(frame.width * shared_scale)))
        new_h = max(1, int(round(frame.height * shared_scale)))
        resized = frame.resize((new_w, new_h), Image.Resampling.LANCZOS)
        off_x = (cell_size - new_w) // 2
        off_y = (cell_size - new_h) // 2
        sheet.paste(resized, (i * cell_size + off_x, off_y), resized)
    return sheet


def default_install_dir(skin_id: str) -> Path:
    env_dir = os.environ.get("ORBPET_SKINS_DIR", "").strip()
    if env_dir:
        base = Path(env_dir).expanduser()
    elif sys.platform == "win32":
        appdata = os.environ.get("APPDATA", "").strip()
        if appdata:
            base = Path(appdata) / "OrbPet" / "Skins"
        else:
            base = Path.home() / "AppData" / "Roaming" / "OrbPet" / "Skins"
    elif sys.platform == "darwin":
        base = Path.home() / "Library" / "Application Support" / "OrbPet" / "Skins"
    else:
        base = Path.home() / ".local" / "share" / "OrbPet" / "Skins"
    return base / skin_id


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(
        description="Pack an animated GIF/APNG/WebP or PNG frame directory into an OrbPet skin pack."
    )
    p.add_argument(
        "--input",
        required=True,
        help="Path to an animated .gif/.apng/.webp file or a directory of .png frames.",
    )
    p.add_argument("--id", required=True, dest="skin_id", help="Unique skin identifier (e.g. my_pet).")
    p.add_argument("--name", required=True, help="Display name shown in OrbPet menu.")
    p.add_argument(
        "--cell-size", type=int, default=256, help="Square cell size in pixels (default: 256)."
    )
    p.add_argument(
        "--max-frames",
        type=int,
        default=24,
        help="Maximum frames to keep; longer animations are evenly sampled (default: 24).",
    )
    p.add_argument(
        "--fps", type=float, default=12.0, help="Playback frame rate in FPS (default: 12)."
    )
    p.add_argument(
        "--scale",
        type=float,
        default=0.9,
        help="Relative visual scaleFactor for OrbPet (default: 0.9).",
    )
    p.add_argument(
        "--group",
        help="Optional menu group name for standalone skins.",
    )
    p.add_argument(
        "--dialogue-json",
        help="Optional path to a JSON file containing custom SkinDialogue fields to embed in skin.json.",
    )
    p.add_argument(
        "--output",
        help="Target output directory for spritesheet.png and skin.json.",
    )
    p.add_argument(
        "--install",
        action="store_true",
        help=(
            "Install directly into the user's OrbPet Skins directory "
            "(macOS: ~/Library/Application Support/OrbPet/Skins/<SKIN_ID>, "
            "Windows: %%APPDATA%%\\OrbPet\\Skins\\<SKIN_ID>, "
            "Linux: ~/.local/share/OrbPet/Skins/<SKIN_ID>, or $ORBPET_SKINS_DIR)."
        ),
    )
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    skin_id = sanitize_id(args.skin_id)

    if args.cell_size < 32 or args.cell_size > 1024:
        print("Error: --cell-size must be between 32 and 1024.", file=sys.stderr)
        return 2
    if args.max_frames < 1 or args.max_frames > 120:
        print("Error: --max-frames must be between 1 and 120.", file=sys.stderr)
        return 2
    if args.fps <= 0 or args.fps > 60:
        print("Error: --fps must be between 0 and 60.", file=sys.stderr)
        return 2
    if args.scale <= 0.1 or args.scale > 3.0:
        print("Error: --scale must be between 0.1 and 3.0.", file=sys.stderr)
        return 2

    dialogue_obj = None
    if args.dialogue_json:
        dialogue_path = Path(args.dialogue_json).expanduser()
        if not dialogue_path.is_file():
            print(f"Error: --dialogue-json file does not exist: {dialogue_path}", file=sys.stderr)
            return 2
        try:
            loaded_dlg = json.loads(dialogue_path.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"Error: failed to parse --dialogue-json: {exc}", file=sys.stderr)
            return 2
        if not isinstance(loaded_dlg, dict):
            print("Error: --dialogue-json must contain a top-level JSON object.", file=sys.stderr)
            return 2
        dialogue_obj = loaded_dlg

    if args.output:
        out_dir = Path(args.output).expanduser()
    elif args.install:
        out_dir = default_install_dir(skin_id)
    else:
        out_dir = Path.cwd() / skin_id

    input_path = Path(args.input).expanduser()
    raw_frames = load_frames(input_path)
    frames = downsample_frames(raw_frames, args.max_frames)
    sheet = pack_frames_to_sheet(frames, cell_size=args.cell_size)

    out_dir.mkdir(parents=True, exist_ok=True)
    sheet_path = out_dir / "spritesheet.png"
    sheet.save(sheet_path, format="PNG", optimize=True)

    manifest: dict[str, object] = {
        "id": skin_id,
        "name": args.name,
        "image": "spritesheet.png",
        "cellSize": args.cell_size,
        "cols": len(frames),
        "rows": 1,
        "rowNames": ["idle"],
        "scaleFactor": round(float(args.scale), 3),
        "fps": round(float(args.fps), 2),
    }
    if args.group and args.group.strip():
        manifest["group"] = args.group.strip()
    if dialogue_obj is not None:
        manifest["dialogue"] = dialogue_obj
    manifest_path = out_dir / "skin.json"
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )

    print(
        f"Packed skin '{skin_id}' ({args.name}): {len(frames)}/{len(raw_frames)} frames "
        f"-> {sheet_path} ({sheet.width}x{sheet.height})"
    )
    print(f"Manifest written: {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
