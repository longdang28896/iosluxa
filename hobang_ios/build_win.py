#!/usr/bin/env python3
"""
Cross-compile & package hobang_ios (arm64 Rootless Sileo .deb) natively on Windows
using LLVM (clang + ld64.lld), Strawberry Perl (logos.pl), Theos iOS 16.5 SDK, and ldid.exe.
Note: arm64e (A12+ PAC DA) requires Apple ld64 on macOS/Ubuntu CI (.github/workflows/build-ios.yml).
"""
import io
import os
import re
import shutil
import struct
import subprocess
import sys
import tarfile

ROOT_DIR = os.path.dirname(os.path.abspath(__file__))
THEOS_WIN = os.path.join(os.path.expanduser("~"), ".theos-win")

PERL = os.path.join(THEOS_WIN, "perl", "perl", "bin", "perl.exe")
LOGOS_PL = os.path.join(THEOS_WIN, "theos", "vendor", "logos", "bin", "logos.pl")
LLVM_BIN = os.path.join(THEOS_WIN, "llvm", "LLVM", "bin")
CLANG = os.path.join(LLVM_BIN, "clang.exe")
LDID = os.path.join(THEOS_WIN, "bin", "ldid.exe")
SDK = os.path.join(THEOS_WIN, "theos", "sdks", "iPhoneOS16.5.sdk")
THEOS_INC = os.path.join(THEOS_WIN, "theos", "vendor", "include")
ROOTLESS_LIB = os.path.join(THEOS_WIN, "theos", "vendor", "lib", "iphone", "rootless")
THEOS_FALLBACK_LIB = os.path.join(THEOS_WIN, "theos", "vendor", "lib")

BUILD_DIR = os.path.join(ROOT_DIR, ".build_win")
PKG_DIR = os.path.join(ROOT_DIR, "packages")


def run(cmd, cwd=None, quiet_stdout=False):
    print("+", " ".join(cmd))
    res = subprocess.run(cmd, cwd=cwd, text=True, capture_output=True)
    if res.stdout and not quiet_stdout:
        print(res.stdout.rstrip())
    if res.stderr:
        print(res.stderr.rstrip(), file=sys.stderr)
    if res.returncode != 0:
        raise RuntimeError(f"Command failed ({res.returncode}): {' '.join(cmd)}")
    return res


def check_tools():
    missing = [p for p in [PERL, LOGOS_PL, CLANG, LDID, SDK] if not os.path.exists(p)]
    if missing:
        raise FileNotFoundError("Missing toolchain files:\n  " + "\n  ".join(missing))


def parse_control():
    with open(os.path.join(ROOT_DIR, "control"), "r", encoding="utf-8") as f:
        text = f.read()
    meta = {}
    for line in text.splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            meta[k.strip()] = v.strip()
    return text, meta


def preprocess_logos(xm_rel_path, out_mm_path):
    res = run([PERL, LOGOS_PL, xm_rel_path.replace("\\", "/")], cwd=ROOT_DIR, quiet_stdout=True)
    content = re.sub(
        r'^(#line\s+\d+\s+")([^"]+)(")',
        lambda m: m.group(1) + m.group(2).replace("\\", "/") + m.group(3),
        res.stdout,
        flags=re.M,
    )
    with open(out_mm_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(content)


def compile_and_link_arch(arch, sources, out_bin, is_bundle=False):
    target = f"{arch}-apple-ios15.0"
    obj_dir = os.path.join(BUILD_DIR, "objs", f"{os.path.basename(out_bin)}_{arch}")
    os.makedirs(obj_dir, exist_ok=True)
    objs = []

    cflags = [
        "-target", target,
        "-isysroot", SDK,
        "-fobjc-arc",
        "-Os",
        "-Wall",
        "-Wno-deprecated-declarations",
        "-Wno-unused-value",
        f"-I{os.path.join(ROOT_DIR, 'include')}",
        f"-I{os.path.join(ROOT_DIR, 'src')}",
        f"-I{THEOS_INC}",
        f"-F{ROOTLESS_LIB}",
        f"-F{THEOS_FALLBACK_LIB}",
    ]

    for src in sources:
        obj = os.path.join(obj_dir, os.path.basename(src) + ".o")
        lang_flag = ["-x", "objective-c++", "-std=c++17"] if src.endswith(".mm") else ["-x", "objective-c"]
        run([CLANG, *lang_flag, *cflags, "-c", src, "-o", obj])
        objs.append(obj)

    sub_fw_dir = os.path.join(BUILD_DIR, "frameworks", "CydiaSubstrate.framework")
    os.makedirs(sub_fw_dir, exist_ok=True)
    with open(os.path.join(sub_fw_dir, "CydiaSubstrate.tbd"), "w", encoding="utf-8", newline="\n") as f:
        f.write(
            "--- !tapi-tbd\n"
            "tbd-version:     4\n"
            "targets:         [ arm64-ios, arm64e-ios ]\n"
            "install-name:    '@rpath/CydiaSubstrate.framework/CydiaSubstrate'\n"
            "exports:\n"
            "  - targets:         [ arm64-ios, arm64e-ios ]\n"
            "    symbols:         [ _MSCloseImage, _MSDebug, _MSFindAddress, _MSFindSymbol,\n"
            "                       _MSGetImageByName, _MSHookClassPair, _MSHookFunction,\n"
            "                       _MSHookMemory, _MSHookMessageEx, _MSImageAddress,\n"
            "                       _MSMapImage ]\n"
            "...\n"
        )

    ldflags = [
        "-target", target,
        "-isysroot", SDK,
        "-fuse-ld=lld",
        "-fobjc-arc",
        "-ObjC",
        "-Wl,-platform_version,ios,15.0,16.5",
        f"-F{os.path.join(BUILD_DIR, 'frameworks')}",
        f"-L{ROOTLESS_LIB}",
        f"-L{THEOS_FALLBACK_LIB}",
        f"-F{ROOTLESS_LIB}",
        f"-F{THEOS_FALLBACK_LIB}",
        "-framework", "UIKit",
        "-framework", "Foundation",
        "-framework", "CoreGraphics",
    ]

    if is_bundle:
        ldflags.extend([
            "-bundle",
            "-Wl,-rpath,/var/jb/Library/Frameworks",
            f"-F{os.path.join(SDK, 'System', 'Library', 'PrivateFrameworks')}",
            "-framework", "Preferences",
        ])
    else:
        ldflags.extend([
            "-dynamiclib",
            "-Wl,-install_name,/var/jb/Library/MobileSubstrate/DynamicLibraries/HoBang.dylib",
            "-Wl,-rpath,/var/jb/Library/Frameworks",
            "-framework", "QuartzCore",
            "-framework", "CoreLocation",
            "-framework", "ImageIO",
            "-framework", "CarPlay",
            "-framework", "AVFoundation",
            "-framework", "MediaPlayer",
            "-framework", "CydiaSubstrate",
        ])

    run([CLANG, *ldflags, *objs, "-o", out_bin])


def make_fat_and_sign(thin_bins, out_fat):
    slices = []
    for tb in thin_bins:
        run([LDID, "-S", tb])
        with open(tb, "rb") as f:
            buf = f.read()
        magic, cputype, cpusubtype = struct.unpack("<III", buf[:12])
        assert magic == 0xFEEDFACF, f"Expected 64-bit Mach-O in {tb}"
        slices.append((cputype, cpusubtype, buf))

    align_bits = 14
    align_sz = 1 << align_bits
    offset = align_sz
    arch_headers = []
    chunks = []
    for cputype, cpusubtype, buf in slices:
        arch_headers.append(struct.pack(">IIIII", cputype, cpusubtype, offset, len(buf), align_bits))
        chunks.append((offset, buf))
        offset = ((offset + len(buf) + align_sz - 1) // align_sz) * align_sz

    out = bytearray(offset)
    out[0:8] = struct.pack(">II", 0xCAFEBABE, len(slices))
    for i, hdr in enumerate(arch_headers):
        out[8 + i * 20 : 28 + i * 20] = hdr
    for off, buf in chunks:
        out[off : off + len(buf)] = buf

    with open(out_fat, "wb") as f:
        f.write(out)


def add_dir_to_tar(tf, arcname):
    ti = tarfile.TarInfo(arcname)
    ti.type = tarfile.DIRTYPE
    ti.mode = 0o755
    ti.uid = 0
    ti.gid = 0
    ti.uname = "root"
    ti.gname = "wheel"
    tf.addfile(ti)


def add_file_to_tar(tf, local_path, arcname, mode=0o644):
    with open(local_path, "rb") as f:
        data = f.read()
    ti = tarfile.TarInfo(arcname)
    ti.size = len(data)
    ti.mode = mode
    ti.uid = 0
    ti.gid = 0
    ti.uname = "root"
    ti.gname = "wheel"
    tf.addfile(ti, io.BytesIO(data))


def write_ar_deb(out_deb, members):
    with open(out_deb, "wb") as f:
        f.write(b"!<arch>\n")
        for name, data in members:
            hdr = (
                f"{name:<16}"
                f"{'0':<12}"
                f"{'0':<6}"
                f"{'0':<6}"
                f"{'100644':<8}"
                f"{len(data):<10}"
                "`\n"
            ).encode("ascii")
            assert len(hdr) == 60
            f.write(hdr)
            f.write(data)
            if len(data) % 2 == 1:
                f.write(b"\n")


def main():
    check_tools()
    raw_ctrl, meta = parse_control()
    ver = meta.get("Version", "1.6.0")

    if os.path.exists(BUILD_DIR):
        shutil.rmtree(BUILD_DIR)
    os.makedirs(BUILD_DIR, exist_ok=True)
    os.makedirs(PKG_DIR, exist_ok=True)

    tweak_mm = os.path.join(BUILD_DIR, "Tweak.xm.mm")
    preprocess_logos("src/Tweak.xm", tweak_mm)

    tweak_sources = [
        tweak_mm,
        os.path.join(ROOT_DIR, "src", "Core", "HBPreferences.m"),
        os.path.join(ROOT_DIR, "src", "Core", "HBLayoutEngine.m"),
        os.path.join(ROOT_DIR, "src", "Core", "HBDriverAssist.m"),
        os.path.join(ROOT_DIR, "src", "Core", "HBSceneHostManager.m"),
        os.path.join(ROOT_DIR, "src", "UI", "HBPaneView.m"),
        os.path.join(ROOT_DIR, "src", "UI", "HBAppPickerOverlay.m"),
        os.path.join(ROOT_DIR, "src", "UI", "HBDockBar.m"),
        os.path.join(ROOT_DIR, "src", "UI", "HBDashboardController.m"),
    ]

    prefs_sources = [
        os.path.join(ROOT_DIR, "prefs", "HBRootListController.m"),
        os.path.join(ROOT_DIR, "prefs", "HBAppSelectorController.m"),
        os.path.join(ROOT_DIR, "prefs", "HBScreenShrinkController.m"),
    ]

    dylib_thins = []
    prefs_thins = []
    for arch in ["arm64"]:
        d_thin = os.path.join(BUILD_DIR, f"HoBang.{arch}.dylib")
        compile_and_link_arch(arch, tweak_sources, d_thin, is_bundle=False)
        dylib_thins.append(d_thin)

        p_thin = os.path.join(BUILD_DIR, f"HoBangPrefs.{arch}")
        compile_and_link_arch(arch, prefs_sources, p_thin, is_bundle=True)
        prefs_thins.append(p_thin)

    dylib_fat = os.path.join(BUILD_DIR, "HoBang.dylib")
    prefs_fat = os.path.join(BUILD_DIR, "HoBangPrefs")
    make_fat_and_sign(dylib_thins, dylib_fat)
    make_fat_and_sign(prefs_thins, prefs_fat)

    data_txz = os.path.join(BUILD_DIR, "data.tar.xz")
    installed_bytes = 0
    with tarfile.open(data_txz, "w:xz") as tf:
        for d in [
            ".", "./var", "./var/jb", "./var/jb/Library",
            "./var/jb/Library/MobileSubstrate",
            "./var/jb/Library/MobileSubstrate/DynamicLibraries",
            "./var/jb/Library/PreferenceBundles",
            "./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle",
            "./var/jb/Library/PreferenceLoader",
            "./var/jb/Library/PreferenceLoader/Preferences",
        ]:
            add_dir_to_tar(tf, d)

        files = [
            (dylib_fat, "./var/jb/Library/MobileSubstrate/DynamicLibraries/HoBang.dylib", 0o755),
            (os.path.join(ROOT_DIR, "HoBang.plist"), "./var/jb/Library/MobileSubstrate/DynamicLibraries/HoBang.plist", 0o644),
            (prefs_fat, "./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle/HoBangPrefs", 0o755),
            (os.path.join(ROOT_DIR, "prefs", "Resources", "Info.plist"), "./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle/Info.plist", 0o644),
            (os.path.join(ROOT_DIR, "prefs", "Resources", "Root.plist"), "./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle/Root.plist", 0o644),
            (os.path.join(ROOT_DIR, "prefs", "Resources", "HoBangDonateQR.jpg"), "./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle/HoBangDonateQR.jpg", 0o644),
            (os.path.join(ROOT_DIR, "prefs", "entry.plist"), "./var/jb/Library/PreferenceLoader/Preferences/HoBang.plist", 0o644),
        ]
        for icon in ["HoBangIcon.png", "HoBangIcon@2x.png", "HoBangIcon@3x.png"]:
            ip = os.path.join(ROOT_DIR, "prefs", "Resources", icon)
            files.append((ip, f"./var/jb/Library/PreferenceBundles/HoBangPrefs.bundle/{icon}", 0o644))
            files.append((ip, f"./var/jb/Library/PreferenceLoader/Preferences/{icon}", 0o644))

        for local_p, arc_p, mode in files:
            add_file_to_tar(tf, local_p, arc_p, mode)
            installed_bytes += os.path.getsize(local_p)

    ctrl_lines = []
    for line in raw_ctrl.splitlines():
        if line.startswith("Architecture:"):
            ctrl_lines.append("Architecture: iphoneos-arm64")
        else:
            ctrl_lines.append(line)
    ctrl_lines.append(f"Installed-Size: {max(1, installed_bytes // 1024)}")
    control_path = os.path.join(BUILD_DIR, "control")
    with open(control_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(ctrl_lines) + "\n")

    control_txz = os.path.join(BUILD_DIR, "control.tar.xz")
    with tarfile.open(control_txz, "w:xz") as tf:
        add_dir_to_tar(tf, ".")
        add_file_to_tar(tf, control_path, "./control", 0o644)

    out_deb = os.path.join(PKG_DIR, f"HoBang_SoftUI_v{ver}_arm64_Rootless.deb")
    with open(control_txz, "rb") as f:
        c_bytes = f.read()
    with open(data_txz, "rb") as f:
        d_bytes = f.read()

    write_ar_deb(out_deb, [
        ("debian-binary", b"2.0\n"),
        ("control.tar.xz", c_bytes),
        ("data.tar.xz", d_bytes),
    ])
    print(f"\n[SUCCESS] Built HoBang SoftUI Rootless .deb (arm64): {out_deb} ({os.path.getsize(out_deb)} bytes)")


if __name__ == "__main__":
    main()
