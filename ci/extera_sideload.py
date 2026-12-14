#!/usr/bin/env python3
"""Prepare a clean unsigned exteraGram IPA ready for SideStore / AltStore / Sideloadly."""

from __future__ import annotations

import argparse
import plistlib
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path


def inspect_and_repack(input_ipa: Path, output_ipa: Path) -> None:
    if not input_ipa.is_file():
        raise FileNotFoundError(f"Input IPA not found: {input_ipa}")

    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        if shutil.which("unzip"):
            subprocess.run(["unzip", "-q", str(input_ipa), "-d", str(work)], check=True)
        else:
            with zipfile.ZipFile(input_ipa, "r") as zf:
                zf.extractall(work)

        payload_dir = work / "Payload"
        app_dirs = list(payload_dir.glob("*.app"))
        if len(app_dirs) != 1:
            raise RuntimeError(f"Expected 1 .app bundle in Payload, found: {app_dirs}")
        app_bundle = app_dirs[0]

        info_plist_path = app_bundle / "Info.plist"
        with info_plist_path.open("rb") as f:
            info = plistlib.load(f)

        display_name = info.get("CFBundleDisplayName") or info.get("CFBundleName")
        print(f"[sideload] Bundle: {app_bundle.name}, DisplayName={display_name}, BundleID={info.get('CFBundleIdentifier')}")
        if display_name != "exteraGram":
            info["CFBundleDisplayName"] = "exteraGram"
            info["CFBundleName"] = "exteraGram"
            with info_plist_path.open("wb") as f:
                plistlib.dump(info, f)
            print("[sideload] Patched CFBundleDisplayName -> exteraGram")

        url_schemes = {
            s
            for entry in info.get("CFBundleURLTypes", [])
            for s in entry.get("CFBundleURLSchemes", [])
        }
        if "exteragram" not in url_schemes:
            raise RuntimeError(f"Missing exteragram:// URL scheme in Info.plist (found: {sorted(url_schemes)})")

        alt_icons = info.get("CFBundleIcons", {}).get("CFBundleAlternateIcons", {})
        extera_icons = sorted(k for k in alt_icons if k.startswith("Extera"))
        print(f"[sideload] Verified URL schemes ({len(url_schemes)}) and {len(extera_icons)} exteraGram alternate icons.")

        # Strip fake signatures & fake provisioning profiles so SideStore/AltStore re-signs cleanly
        for target_name in ("_CodeSignature", "embedded.mobileprovision"):
            for found in app_bundle.rglob(target_name):
                if found.is_dir():
                    shutil.rmtree(found)
                elif found.is_file():
                    found.unlink()

        output_ipa.parent.mkdir(parents=True, exist_ok=True)
        if output_ipa.exists():
            output_ipa.unlink()
        if shutil.which("zip"):
            top_entries = sorted(p.name for p in work.iterdir())
            subprocess.run(
                ["zip", "-qyr", str(output_ipa.resolve()), *top_entries],
                cwd=str(work),
                check=True,
            )
        else:
            with zipfile.ZipFile(output_ipa, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as out_zf:
                for item in sorted(work.rglob("*")):
                    arcname = item.relative_to(work).as_posix()
                    if item.is_dir():
                        continue
                    out_zf.write(item, arcname)

    size_mb = output_ipa.stat().st_size / (1024 * 1024)
    print(f"[sideload] Wrote clean unsigned IPA: {output_ipa} ({size_mb:.1f} MiB)")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    inspect_and_repack(args.input, args.output)
    return 0


if __name__ == "__main__":
    sys.exit(main())
