#!/usr/bin/env python3
"""CI orchestrator for exteraGram on Telegram-iOS 13.2.1."""

from __future__ import annotations

import argparse
import json
import os
import platform
import py_compile
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
EXTERAKIT_CORE_SOURCES = [
    "Swiftgram/ExteraKit/Sources/ExteraConfig.swift",
    "Swiftgram/ExteraKit/Sources/ExteraFeedFilters.swift",
    "Swiftgram/ExteraKit/Sources/ExteraInlineEngine.swift",
    "Swiftgram/ExteraKit/Sources/ExteraTextTools.swift",
    "Swiftgram/ExteraKit/Sources/ExteraPillStackEngine.swift",
    "Swiftgram/ExteraKit/Sources/ExteraAIEngine.swift",
    "Swiftgram/ExteraKit/Sources/ExteraJSPluginEngine.swift",
    "Swiftgram/ExteraKit/Sources/ExteraDataExport.swift",
    "Swiftgram/SGTranslate/Sources/SGTranslationRanges.swift",
    "ci/tests/ExteraKitTests.swift",
    "ci/tests/ExteraPortableTests.swift",
]


def run(cmd: list[str], cwd: Path = REPO_ROOT, check: bool = True) -> subprocess.CompletedProcess:
    print(f"[ci] $ {' '.join(cmd)}", flush=True)
    return subprocess.run(cmd, cwd=str(cwd), check=check)


def verify_python_scripts() -> None:
    scripts = [
        REPO_ROOT / "ci" / "extera_branding.py",
        REPO_ROOT / "ci" / "extera_sideload.py",
        REPO_ROOT / "ci" / "extera_ci.py",
        REPO_ROOT / "server" / "exteragram-push-relay" / "relay.py",
    ]
    for path in scripts:
        py_compile.compile(str(path), doraise=True)
    print(f"[ci] Compiled {len(scripts)} Python scripts cleanly.")


def run_exterakit_tests() -> None:
    if platform.system() != "Darwin":
        print("[ci] Skipping Swift host test on non-macOS host.")
        return
    with tempfile.TemporaryDirectory() as tmp:
        out_bin = Path(tmp) / "ExteraKitTests"
        srcs = [str(REPO_ROOT / p) for p in EXTERAKIT_CORE_SOURCES]
        run([
            "xcrun",
            "swiftc",
            "-parse-as-library",
            "-warnings-as-errors",
            "-framework",
            "Foundation",
            "-framework",
            "JavaScriptCore",
            "-framework",
            "CryptoKit",
            *srcs,
            "-o",
            str(out_bin),
        ])
        run([str(out_bin)])


def cmd_verify() -> int:
    verify_python_scripts()
    run_exterakit_tests()
    run([sys.executable, str(REPO_ROOT / "ci" / "extera_branding.py")])
    print("[ci] Pre-flight verification PASSED.")
    return 0


def ensure_xcode_and_metal() -> None:
    if not os.environ.get("DEVELOPER_DIR"):
        versions = json.loads((REPO_ROOT / "versions.json").read_text(encoding="utf-8"))
        target_xcode = versions.get("xcode", "27.1")
        candidates = [
            Path(f"/Applications/Xcode_{target_xcode}.app"),
            Path("/Applications/Xcode.app"),
        ] + sorted(Path("/Applications").glob("Xcode*.app"), reverse=True)
        chosen = next((p for p in candidates if p.is_dir()), None)
        if chosen is not None:
            dev_dir = chosen / "Contents" / "Developer"
            print(f"[ci] Selecting Xcode at {dev_dir}", flush=True)
            subprocess.run(["sudo", "xcode-select", "-s", str(dev_dir)], check=False)
    run(["xcodebuild", "-version"])

    metal_check = subprocess.run(["xcrun", "metal", "--version"], capture_output=True)
    if metal_check.returncode != 0:
        print("[ci] Metal toolchain not active, downloading component...", flush=True)
        run(["xcodebuild", "-downloadComponent", "MetalToolchain"])


def patch_rules_apple_unsigned() -> None:
    ios_rules = REPO_ROOT / "build-system" / "bazel-rules" / "rules_apple" / "apple" / "internal" / "ios_rules.bzl"
    if not ios_rules.is_file():
        raise FileNotFoundError(f"rules_apple ios_rules.bzl missing: {ios_rules}")
    src = ios_rules.read_text(encoding="utf-8")
    profile_guard = (
        "    if platform_prerequisites.platform.is_device:\n"
        "        processor_partials.append(\n"
        "            partials.provisioning_profile_partial("
    )
    patched_guard = profile_guard.replace(
        "platform.is_device:",
        'platform.is_device and "disable_legacy_signing" not in features:',
    )
    if patched_guard in src:
        print("[ci] rules_apple ios_rules.bzl already patched for unsigned arm64 CI.")
        return
    if profile_guard not in src:
        raise RuntimeError("Could not find expected provisioning_profile_partial guard in ios_rules.bzl")
    ios_rules.write_text(src.replace(profile_guard, patched_guard), encoding="utf-8")
    print("[ci] Patched rules_apple ios_rules.bzl for unsigned arm64 CI builds.")


def patch_bazelrc_for_ci() -> None:
    bazelrc = REPO_ROOT / ".bazelrc"
    existing = bazelrc.read_text(encoding="utf-8") if bazelrc.is_file() else ""
    marker = "# exteraGram CI overrides"
    if marker in existing:
        return
    extra = "\n".join([
        "",
        marker,
        "build --action_env=PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
        "build --//Telegram:disableProvisioningProfiles=true",
        "build --features=disable_legacy_signing",
        "build --jobs=2",
        "build --worker_max_instances=SwiftCompile=1",
        "build --experimental_ui_max_stdouterr_bytes=-1",
        "build --@build_bazel_rules_swift//swift:copt=-no-warnings-as-errors",
        "",
    ])
    bazelrc.write_text(existing + extra, encoding="utf-8")
    print("[ci] Appended exteraGram CI Bazel flags to .bazelrc.")


def write_build_config(bundle_id: str) -> Path:
    api_id = os.environ.get("TELEGRAM_API_ID", "").strip()
    api_hash = os.environ.get("TELEGRAM_API_HASH", "").strip()
    if not api_id or not api_hash:
        # Fallback to official open-source Telegram-iOS build credentials from build-system/appstore-configuration.json
        appstore_cfg = json.loads((REPO_ROOT / "build-system" / "appstore-configuration.json").read_text(encoding="utf-8"))
        api_id = str(appstore_cfg["api_id"]).strip()
        api_hash = str(appstore_cfg["api_hash"]).strip()
        print("[ci] Using default open-source Telegram-iOS API credentials (override via TELEGRAM_API_ID/TELEGRAM_API_HASH secrets anytime).")
    try:
        int(api_id)
    except ValueError as exc:
        raise RuntimeError("TELEGRAM_API_ID must be a numeric integer.") from exc

    config_path = REPO_ROOT / "ci" / ".extera-build-config.json"
    payload = {
        "bundle_id": bundle_id,
        "api_id": api_id,
        "api_hash": api_hash,
        "team_id": "C67CF9S4VU",
        "is_internal_build": "false",
        "is_appstore_build": "false",
        "appstore_id": "0",
        "app_specific_url_scheme": "exteragram",
        "premium_iap_product_id": "",
        "enable_siri": False,
        "enable_icloud": False,
        "sg_config": "",
    }
    config_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"[ci] Wrote temporary build config for bundle_id={bundle_id} (credentials redacted).")
    return config_path


def cmd_build(args: argparse.Namespace) -> int:
    cmd_verify()
    ensure_xcode_and_metal()
    patch_rules_apple_unsigned()
    patch_bazelrc_for_ci()
    config_path = write_build_config(args.bundle_id)

    try:
        run([
            sys.executable,
            "build-system/Make/ImportCertificates.py",
            "--path",
            "build-system/fake-codesigning/certs",
        ])

        artifacts_dir = REPO_ROOT / "artifacts"
        artifacts_dir.mkdir(parents=True, exist_ok=True)
        cache_dir = Path(args.cache_dir).expanduser()
        cache_dir.mkdir(parents=True, exist_ok=True)

        make_cmd = [
            sys.executable,
            "-u",
            "build-system/Make/Make.py",
            "--overrideXcodeVersion",
            f"--cacheDir={cache_dir}",
            "build",
            f"--configurationPath={config_path}",
            "--codesigningInformationPath=build-system/fake-codesigning",
            "--disableProvisioningProfiles",
            f"--configuration={args.configuration}",
            f"--buildNumber={args.build_number}",
            f"--outputBuildArtifactsPath={artifacts_dir}",
        ]
        if args.bazel_user_root:
            make_cmd.insert(3, f"--bazelUserRoot={args.bazel_user_root}")
        if args.simulator_screenshots:
            # Make.py's artifact exporter assumes a device IPA. Leave Bazel's
            # simulator .app/.ipa untouched for simctl instead of repackaging it.
            make_cmd = [arg for arg in make_cmd if not arg.startswith("--outputBuildArtifactsPath=")]
            rc = REPO_ROOT / ".bazelrc"
            with rc.open("a", encoding="utf-8") as file:
                file.write("\nbuild --@build_bazel_rules_swift//swift:copt=-DEXTERA_SCREENSHOT_CAPTURE\n")
        run(make_cmd)

        if args.simulator_screenshots:
            run(["bash", "ci/extera_simulator_screenshots.sh", args.bundle_id])
            return 0

        raw_ipa = artifacts_dir / "Swiftgram.ipa"
        if not raw_ipa.is_file():
            candidates = sorted(artifacts_dir.glob("*.ipa")) + sorted((REPO_ROOT / "bazel-bin" / "Telegram").glob("*.ipa"))
            candidates = [c for c in candidates if c.name != "exteraGram-unsigned.ipa"]
            if candidates:
                raw_ipa = candidates[0]
            else:
                raise FileNotFoundError(f"Built IPA not found in {artifacts_dir} or bazel-bin/Telegram")

        out_ipa = artifacts_dir / "exteraGram-unsigned.ipa"
        run([
            sys.executable,
            str(REPO_ROOT / "ci" / "extera_sideload.py"),
            "--input",
            str(raw_ipa),
            "--output",
            str(out_ipa),
        ])
    finally:
        if config_path.exists():
            config_path.unlink()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("verify", help="Run ExteraKit tests and icon branding verification.")

    build_p = sub.add_parser("build", help="Build full Telegram-iOS 13.2.1 + exteraGram unsigned IPA.")
    build_p.add_argument("--bundle-id", default=os.environ.get("APP_BUNDLE_ID", "com.klanva.exteragram"))
    build_p.add_argument("--configuration", default="release_arm64")
    build_p.add_argument("--simulator-screenshots", action="store_true")
    build_p.add_argument("--build-number", default=os.environ.get("GITHUB_RUN_NUMBER", "1322"))
    build_p.add_argument("--cache-dir", default=str(Path.home() / "telegram-bazel-cache"))
    build_p.add_argument("--bazel-user-root", default="/private/var/tmp/_bazel_exteragram")

    args = parser.parse_args()
    if args.command == "verify":
        return cmd_verify()
    if args.simulator_screenshots and args.configuration != "debug_sim_arm64":
        parser.error("--simulator-screenshots requires --configuration debug_sim_arm64")
    return cmd_build(args)


if __name__ == "__main__":
    sys.exit(main())
