#!/usr/bin/env python3
"""Generate official exteraGram iOS app icons (Liquid Glass + 10 alternate icons) from WebP sources."""

from __future__ import annotations

import argparse
import json
import os
import platform
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
SOURCE_DIR = REPO_ROOT / "Swiftgram" / "ExteraBranding" / "SourceIcons"
IOS_RESOURCES = REPO_ROOT / "Telegram" / "Telegram-iOS"

ALTERNATE_ICONS: list[tuple[str, str]] = [
    ("ExteraClassic", "ic_launcher.webp"),
    ("ExteraAmethyst", "ic_launcher_amethyst.webp"),
    ("ExteraAurora", "ic_launcher_aurora.webp"),
    ("ExteraSpace", "ic_launcher_space.webp"),
    ("ExteraOrbit", "ic_launcher_orbit.webp"),
    ("ExteraSunset", "ic_launcher_sunset.webp"),
    ("ExteraCyberpunk", "ic_launcher_cyberpunk.webp"),
    ("ExteraCandy", "ic_launcher_candy.webp"),
    ("ExteraWinter", "ic_launcher_winter.webp"),
    ("ExteraNasa", "ic_launcher_nasa.webp"),
]

SWIFT_CONVERTER = r'''
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Job: Decodable {
    let src: String
    let dst: String
    let size: Int
    let opaque: Bool
}

let args = CommandLine.arguments
guard args.count == 2 else {
    fputs("Usage: converter <jobs.json>\n", stderr)
    exit(2)
}

let data = try Data(contentsOf: URL(fileURLWithPath: args[1]))
let jobs = try JSONDecoder().decode([Job].self, from: data)

for job in jobs {
    let srcURL = URL(fileURLWithPath: job.src)
    guard let source = CGImageSourceCreateWithURL(srcURL as CFURL, nil),
          let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fputs("Failed to decode image: \(job.src)\n", stderr)
        exit(1)
    }

    let size = job.size
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let alphaInfo: CGImageAlphaInfo = job.opaque ? .noneSkipLast : .premultipliedLast
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: alphaInfo.rawValue
    ) else {
        fputs("Failed to create CGContext for \(job.dst)\n", stderr)
        exit(1)
    }

    ctx.interpolationQuality = .high
    if job.opaque {
        ctx.setFillColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }
    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

    guard let outImage = ctx.makeImage() else {
        fputs("Failed to render CGImage for \(job.dst)\n", stderr)
        exit(1)
    }

    let dstURL = URL(fileURLWithPath: job.dst)
    try FileManager.default.createDirectory(at: dstURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(dstURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fputs("Failed to create PNG destination: \(job.dst)\n", stderr)
        exit(1)
    }
    CGImageDestinationAddImage(dest, outImage, nil)
    guard CGImageDestinationFinalize(dest) else {
        fputs("Failed to write PNG: \(job.dst)\n", stderr)
        exit(1)
    }
}
print("Converted \(jobs.count) exteraGram icon assets successfully.")
'''


def verify_sources() -> None:
    required = [fname for _, fname in ALTERNATE_ICONS] + ["ic_launcher_foreground.webp"]
    missing = [name for name in required if not (SOURCE_DIR / name).is_file()]
    if missing:
        raise FileNotFoundError(f"Missing official exteraGram icons in {SOURCE_DIR}: {missing}")
    print(f"[branding] Verified {len(required)} official exteraGram WebP source icons.")


def update_liquid_glass_icon_json() -> None:
    icon_dir = IOS_RESOURCES / "Swiftgram.icon"
    icon_json = icon_dir / "icon.json"
    if not icon_json.is_file():
        return
    payload = {
        "fill": {
            "linear-gradient": [
                "display-p3:0.95686,0.24706,0.36863,1.00000",
                "display-p3:0.54510,0.09020,0.22353,1.00000",
            ],
            "orientation": {
                "start": {"x": 0.5, "y": 0.0},
                "stop": {"x": 0.5, "y": 1.0},
            },
        },
        "groups": [
            {
                "layers": [
                    {
                        "blend-mode-specializations": [
                            {"value": "normal"},
                            {"appearance": "dark", "value": "normal"},
                        ],
                        "fill-specializations": [
                            {"value": "automatic"},
                            {"appearance": "dark", "value": "none"},
                        ],
                        "glass": True,
                        "image-name": "ExteraForeground.png",
                        "name": "ExteraForeground",
                        "opacity-specializations": [
                            {"value": 1},
                            {"appearance": "dark", "value": 0.92},
                        ],
                    }
                ],
                "shadow": {"kind": "neutral", "opacity": 0.45},
                "translucency": {"enabled": True, "value": 0.5},
            }
        ],
        "supported-platforms": {
            "circles": ["watchOS"],
            "squares": "shared",
        },
    }
    icon_json.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"[branding] Updated Liquid Glass icon manifest: {icon_json}")


def render_icons_macos() -> None:
    jobs: list[dict[str, object]] = []
    for name, src_name in ALTERNATE_ICONS:
        src = str(SOURCE_DIR / src_name)
        alt_dir = IOS_RESOURCES / f"{name}.alticon"
        jobs.append({"src": src, "dst": str(alt_dir / f"{name}@2x.png"), "size": 120, "opaque": True})
        jobs.append({"src": src, "dst": str(alt_dir / f"{name}@3x.png"), "size": 180, "opaque": True})

    # Fallback 1024x1024 opaque AppIcon
    jobs.append({
        "src": str(SOURCE_DIR / "ic_launcher.webp"),
        "dst": str(IOS_RESOURCES / "DefaultAppIcon.xcassets" / "AppIconLLC.appiconset" / "Swiftgram.png"),
        "size": 1024,
        "opaque": True,
    })

    # iOS 26/27 Liquid Glass foreground emblem (transparent PNG)
    jobs.append({
        "src": str(SOURCE_DIR / "ic_launcher_foreground.webp"),
        "dst": str(IOS_RESOURCES / "Swiftgram.icon" / "Assets" / "ExteraForeground.png"),
        "size": 1024,
        "opaque": False,
    })

    with tempfile.TemporaryDirectory() as tmp:
        swift_file = Path(tmp) / "convert_icons.swift"
        jobs_file = Path(tmp) / "jobs.json"
        swift_file.write_text(SWIFT_CONVERTER, encoding="utf-8")
        jobs_file.write_text(json.dumps(jobs), encoding="utf-8")

        subprocess.run(["xcrun", "swift", str(swift_file), str(jobs_file)], check=True)

    update_liquid_glass_icon_json()

    # Verify all output PNGs exist and are non-empty
    for job in jobs:
        dst = Path(str(job["dst"]))
        if not dst.is_file() or dst.stat().st_size == 0:
            raise RuntimeError(f"Generated icon missing or empty: {dst}")
    print(f"[branding] Verified all {len(jobs)} rendered PNG icons.")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--verify-only", action="store_true", help="Only verify source WebP files exist.")
    args = parser.parse_args()

    verify_sources()
    if args.verify_only:
        return 0

    if platform.system() != "Darwin":
        print("[branding] Non-macOS host detected; skipping CoreGraphics PNG rendering.")
        return 0

    render_icons_macos()
    return 0


if __name__ == "__main__":
    sys.exit(main())
