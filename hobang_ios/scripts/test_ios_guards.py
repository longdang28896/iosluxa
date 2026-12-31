#!/usr/bin/env python3
"""
Automated CI guard & contract tests for HoBang iOS.
Runs on Linux before cross-compiling Rootless & Rootful .deb packages.
"""

import os
import plistlib
import re
import shutil
import subprocess
import sys
from pathlib import Path

IOS_DIR = Path(__file__).resolve().parents[1]
ROOT = IOS_DIR.parent


def fail(msg: str) -> None:
    print(f"[FAIL] {msg}", file=sys.stderr)
    sys.exit(1)


def test_no_unsupported_available_guards() -> None:
    """
    Clang 21 on Linux lacks ___isPlatformVersionAtLeast when targeting iOS 13.0 (Rootful).
    Disallow @available(iOS 14+) in ios/src and ios/prefs.
    """
    pattern = re.compile(r"@available\s*\(\s*iOS\s+(1[4-9]|[2-9][0-9])")
    checked = 0
    for sub in ("src", "prefs", "include"):
        base = IOS_DIR / sub
        if not base.exists():
            continue
        for path in base.rglob("*"):
            if path.suffix not in {".h", ".m", ".mm", ".xm"}:
                continue
            checked += 1
            text = path.read_text(encoding="utf-8", errors="ignore")
            for lineno, line in enumerate(text.splitlines(), start=1):
                if pattern.search(line):
                    fail(
                        f"{path.relative_to(ROOT)}:{lineno} uses unsupported @available(iOS 14+): "
                        f"'{line.strip()}' — use respondsToSelector:/objc_msgSend instead."
                    )
    assert checked > 0, "No iOS source files scanned!"
    print(f"[PASS] Scanned {checked} iOS source files: zero unsupported @available(iOS 14+) guards.")


def test_plists_and_resources() -> None:
    required_plists = [
        IOS_DIR / "HoBang.plist",
        IOS_DIR / "prefs" / "entry.plist",
        IOS_DIR / "prefs" / "Resources" / "Info.plist",
        IOS_DIR / "prefs" / "Resources" / "Root.plist",
    ]
    for p in required_plists:
        if not p.is_file():
            fail(f"Missing required plist: {p.relative_to(ROOT)}")
        try:
            with p.open("rb") as f:
                plistlib.load(f)
        except Exception as exc:
            fail(f"Invalid plist {p.relative_to(ROOT)}: {exc}")

    # Verify HoBang.plist bundle filter includes SpringBoard & CarPlayApp
    with (IOS_DIR / "HoBang.plist").open("rb") as f:
        hb_plist = plistlib.load(f)
    bundles = set(hb_plist.get("Filter", {}).get("Bundles", []))
    for req_bid in ("com.apple.springboard", "com.apple.CarPlayApp"):
        if req_bid not in bundles:
            fail(f"HoBang.plist missing required target bundle: {req_bid}")

    required_resources = [
        IOS_DIR / "prefs" / "Resources" / "HoBangDonateQR.jpg",
        IOS_DIR / "prefs" / "Resources" / "HoBangIcon.png",
        IOS_DIR / "prefs" / "Resources" / "HoBangIcon@2x.png",
        IOS_DIR / "prefs" / "Resources" / "HoBangIcon@3x.png",
    ]
    for res in required_resources:
        if not res.is_file() or res.stat().st_size == 0:
            fail(f"Missing or empty iOS resource: {res.relative_to(ROOT)}")

    print(f"[PASS] All {len(required_plists)} plists valid and {len(required_resources)} bundle resources present.")


def test_layout_mode_parity() -> None:
    types_text = (IOS_DIR / "include" / "HBTypes.h").read_text(encoding="utf-8")
    enum_matches = re.findall(r"(HBLayoutMode\w+)\s*=\s*(\d+)", types_text)
    if len(enum_matches) != 10:
        fail(f"Expected 10 HBLayoutMode enum values in HBTypes.h, found {len(enum_matches)}")

    ids = [int(v) for _, v in enum_matches]
    if ids != list(range(10)):
        fail(f"HBLayoutMode enum IDs are not contiguous 0..9: {ids}")

    engine_text = (IOS_DIR / "src" / "Core" / "HBLayoutEngine.m").read_text(encoding="utf-8")
    for name, _ in enum_matches:
        count = engine_text.count(f"case {name}:")
        if count < 4:
            fail(f"HBLayoutEngine.m only handles {name} in {count} switch blocks (expected >= 4)")

    with (IOS_DIR / "prefs" / "Resources" / "Root.plist").open("rb") as f:
        root_plist = plistlib.load(f)
    layout_item = next(
        (it for it in root_plist.get("items", []) if it.get("key") == "layoutMode"),
        None,
    )
    if not layout_item:
        fail("Root.plist missing layoutMode specifier")
    valid_vals = layout_item.get("validValues", [])
    valid_titles = layout_item.get("validTitles", [])
    expected_vals = [4, 3, 6, 2, 0]
    if valid_vals != expected_vals or len(valid_titles) != len(expected_vals):
        fail(f"Root.plist layoutMode mismatch: values={valid_vals}, expected={expected_vals}, titles={len(valid_titles)}")

    print("[PASS] All 10 internal HBLayoutMode cases and 5 streamlined Root.plist modes are consistent.")


def test_prefs_detail_controllers_inherit_ps() -> None:
    """
    Every custom detail controller referenced by PSLinkCell in Root.plist
    must inherit from PSViewController or PSListController so Preferences.app
    does not crash with unrecognized selector on PSController protocol methods.
    """
    with (IOS_DIR / "prefs" / "Resources" / "Root.plist").open("rb") as f:
        root_plist = plistlib.load(f)
    for item in root_plist.get("items", []):
        if item.get("cell") == "PSLinkCell" and item.get("isController"):
            detail = item.get("detail", "")
            if not detail or detail.startswith("PS"):
                continue
            hdr = IOS_DIR / "prefs" / f"{detail}.h"
            if not hdr.is_file():
                fail(f"Root.plist references detail controller {detail} but {hdr.relative_to(ROOT)} is missing")
            text = hdr.read_text(encoding="utf-8")
            if not re.search(rf"@interface\s+{re.escape(detail)}\s*:\s*PS(View|List)Controller\b", text):
                fail(f"{hdr.relative_to(ROOT)} must inherit from PSViewController or PSListController")
    print("[PASS] All Root.plist custom detail controllers inherit from PSViewController/PSListController.")


def test_tweak_logos_groups_and_hooks() -> None:
    """
    Verify Logos %group / %hook / %end balance and %init coverage in Tweak.xm.
    """
    tweak_path = IOS_DIR / "src" / "Tweak.xm"
    text = tweak_path.read_text(encoding="utf-8")

    groups = re.findall(r"^\s*%group\s+(\w+)\b", text, flags=re.MULTILINE)
    if len(groups) != len(set(groups)):
        fail(f"Duplicate %group declaration in Tweak.xm: {groups}")
    if "SpringBoardSceneHooks" not in groups:
        fail("Tweak.xm missing required SpringBoardSceneHooks group for FBScene protection")

    inits = set(re.findall(r"%init\s*\(\s*(\w+)\s*\)", text))
    missing_inits = [g for g in groups if g not in inits]
    if missing_inits:
        fail(f"Tweak.xm declares %group without matching %init(...): {missing_inits}")

    hooks = re.findall(r"^\s*%hook\s+(\w+)\b", text, flags=re.MULTILINE)
    ends = re.findall(r"^\s*%end\b", text, flags=re.MULTILINE)
    if len(groups) + len(hooks) != len(ends):
        fail(
            f"Unbalanced Logos directives in Tweak.xm: "
            f"{len(groups)} %group + {len(hooks)} %hook != {len(ends)} %end"
        )
    print(f"[PASS] Tweak.xm Logos directives balanced ({len(groups)} groups, {len(hooks)} hooks, all initialized).")


def test_ios13_18_scene_and_viewport_contracts() -> None:
    """
    Verify critical iOS 13-18 CarPlay scene hosting & shrunk viewport safeguards stay intact.
    """
    shm = (IOS_DIR / "src" / "Core" / "HBSceneHostManager.m").read_text(encoding="utf-8")
    for token in (
        "HBIsModernScenePresentationView",
        "wrapperView",
        "keyboardWrapperView",
        "protectedSettingsForScene:",
        "isMainThread",
        "isApplyingOwnSettings",
        "pendingPortraitReturnUntil",
        "lastObservedClientOrientation",
        "keepNativeAppLayout",
        "lastAppliedNativeLayout",
        "HBIsLegacyFixedBoundsIOS",
        "capScale",
        "CGAffineTransformMakeScale(sx, sy)",
    ):
        if token not in shm:
            fail(f"HBSceneHostManager.m missing required iOS 13-18 safeguard token: {token}")

    if "if (mode == 100) return YES;" in shm:
        fail("HBSceneHostManager.m must not force mode == 100 into fixed bounds (breaks iOS 16-18 full-pane resize)")

    with (IOS_DIR / "prefs" / "Resources" / "Root.plist").open("rb") as f:
        root_plist = plistlib.load(f)
    has_keep_native = any(it.get("key") == "keepNativeAppLayout" for it in root_plist.get("items", []))
    if not has_keep_native:
        fail("Root.plist missing keepNativeAppLayout toggle specifier")

    prefs_m = (IOS_DIR / "src" / "Core" / "HBPreferences.m").read_text(encoding="utf-8")
    if "kHBPrefKeepNativeAppLayout" not in prefs_m or "louhoangPrefsV3Migrated" not in prefs_m:
        fail("HBPreferences.m missing keepNativeAppLayout persistence or v3 uniform-aspect migration")

    pane_m = (IOS_DIR / "src" / "UI" / "HBPaneView.m").read_text(encoding="utf-8")
    if "_floatingCloseButton.hidden = YES;" not in pane_m or "_closeButton.hidden = YES;" not in pane_m:
        fail("HBPaneView.m must keep pane close X buttons hidden")

    dash = (IOS_DIR / "src" / "UI" / "HBDashboardController.m").read_text(encoding="utf-8")
    for token in ("self.view.clipsToBounds = YES", "win.clipsToBounds = YES", "effectiveCarViewportFrame"):
        if token not in dash:
            fail(f"HBDashboardController.m missing required viewport clipping token: {token}")

    build_sh = IOS_DIR / "scripts" / "build_all.sh"
    bash_exe = shutil.which("bash")
    if os.name == "nt":
        git_bash = Path(r"C:\Program Files\Git\bin\bash.exe")
        if git_bash.exists():
            bash_exe = str(git_bash)
        elif bash_exe and "system32" in bash_exe.lower():
            bash_exe = None
    if bash_exe:
        res = subprocess.run([bash_exe, "-n", str(build_sh)], capture_output=True, text=True)
        if res.returncode != 0:
            fail(f"build_all.sh bash syntax check failed: {res.stderr.strip()}")
    else:
        print("[WARN] bash not available on Windows; skipped build_all.sh syntax check.")

    print("[PASS] iOS 13-18 scene hosting, viewport clipping, and build_all.sh syntax contracts verified.")


def main() -> None:
    test_no_unsupported_available_guards()
    test_plists_and_resources()
    test_layout_mode_parity()
    test_prefs_detail_controllers_inherit_ps()
    test_tweak_logos_groups_and_hooks()
    test_ios13_18_scene_and_viewport_contracts()
    print("[OK] All iOS CI guard tests passed!")


if __name__ == "__main__":
    main()
