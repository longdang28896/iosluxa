#!/usr/bin/env bash
set -euo pipefail

# Tạo kho Sileo chuẩn APT (chạy mượt trên CẢ macOS và Linux, đầy đủ MD5Sum/SHA1/SHA256/SHA512)

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
REPO_DIR="$ROOT_DIR/sileo-repo"
IOS_VER="${HOBANG_IOS_VERSION:-1.5.0}"

rm -rf "$REPO_DIR"
mkdir -p "$REPO_DIR/debs" "$REPO_DIR/depictions"

if ! ls "$DIST_DIR"/*.deb >/dev/null 2>&1; then
  echo "[!] Không tìm thấy file .deb trong $DIST_DIR. Hãy chạy scripts/build_all.sh trước."
  exit 1
fi

cp "$DIST_DIR"/*.deb "$REPO_DIR/debs/"
if [ -f "$ROOT_DIR/CydiaIcon.png" ]; then
  cp "$ROOT_DIR/CydiaIcon.png" "$REPO_DIR/CydiaIcon.png"
fi

cd "$REPO_DIR"

# Sinh file Packages bằng dpkg-scanpackages (hoặc fallback python3 + dpkg-deb trên macOS)
if command -v dpkg-scanpackages >/dev/null 2>&1 && dpkg-scanpackages -m debs > Packages 2>/dev/null && [ -s Packages ]; then
  echo "[*] Đã sinh Packages bằng dpkg-scanpackages"
else
  echo "[*] Sinh Packages bằng python3 + dpkg-deb..."
  python3 - <<'PYEOF'
import glob, hashlib, os, subprocess

entries = []
for deb in sorted(glob.glob("debs/*.deb")):
    ctrl = subprocess.check_output(["dpkg-deb", "-f", deb]).decode("utf-8").strip()
    data = open(deb, "rb").read()
    size = len(data)
    md5 = hashlib.md5(data).hexdigest()
    sha1 = hashlib.sha1(data).hexdigest()
    sha256 = hashlib.sha256(data).hexdigest()
    block = f"{ctrl}\nFilename: {deb}\nSize: {size}\nMD5sum: {md5}\nSHA1: {sha1}\nSHA256: {sha256}\n"
    entries.append(block)

with open("Packages", "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(entries) + "\n")
PYEOF
fi

gzip -9kc Packages > Packages.gz
bzip2 -9kc Packages > Packages.bz2
xz -9kc Packages > Packages.xz
if command -v zstd >/dev/null 2>&1; then
  zstd -19 -k -f Packages -o Packages.zst
fi

# Sinh file Release chuẩn APT/Sileo 2.x (đủ Date + MD5Sum + SHA1 + SHA256 + SHA512 trên cả macOS & Linux)
IOS_VER="$IOS_VER" python3 - <<'PYEOF'
import email.utils, hashlib, os

ver = os.environ.get("IOS_VER", "1.5.0")
now = email.utils.formatdate(usegmt=True)
targets = [f for f in ["Packages", "Packages.bz2", "Packages.gz", "Packages.xz", "Packages.zst"] if os.path.isfile(f)]

def section(algo_name, header):
    lines = [f"{header}:"]
    for fn in targets:
        data = open(fn, "rb").read()
        h = hashlib.new(algo_name, data).hexdigest()
        lines.append(f" {h} {len(data):16d} {fn}")
    return "\n".join(lines)

content = "\n".join([
    "Origin: HoBang CarPlay",
    "Label: HoBang CarPlay",
    "Suite: stable",
    f"Version: {ver}",
    "Codename: ios",
    f"Date: {now}",
    "Architectures: iphoneos-arm iphoneos-arm64 iphoneos-arm64e",
    "Components: main",
    "Description: HoBang CarPlay Split-Screen Official Sileo Repo",
    section("md5", "MD5Sum"),
    section("sha1", "SHA1"),
    section("sha256", "SHA256"),
    section("sha512", "SHA512"),
]) + "\n"

with open("Release", "w", encoding="utf-8", newline="\n") as f:
    f.write(content)
PYEOF

cat > depictions/com.hobang.carplay.json <<EOF
{
  "minVersion": "0.1",
  "headerImage": "",
  "tintColor": "#2563EB",
  "tabs": [
    {
      "tabname": "Giới thiệu",
      "class": "DepictionStackView",
      "views": [
        {
          "class": "DepictionHeaderView",
          "title": "HoBang CarPlay v${IOS_VER}"
        },
        {
          "class": "DepictionMarkdownView",
          "markdown": "Ứng dụng chia màn hình CarPlay siêu nhẹ trên màn hình zin ô tô dành cho iPhone đã Jailbreak (arm64 & arm64e New PAC ABI).\\n\\n- Mở mọi ứng dụng trên iPhone (YouTube, Google Maps, Vietmap, Zalo, Spotify...) lên màn hình CarPlay.\\n- 10 kiểu chia màn hình (kèm PiP 4 góc, 3 cột ngang, 2+1) + kéo tự do vách ngăn + Setup chia màn hình gần nhất (1 chạm).\\n- Tùy chỉnh thu nhỏ màn hình 4 cạnh (bật/tắt + nút +/- và thanh trượt) để tránh thanh điều hòa / nút cứng trên xe zin.\\n- Màn hình khởi động **HoBang**, cụm đồng hồ tốc độ GPS, nút Siri, điều khiển nhạc, tự ghim vị trí đỗ xe."
        }
      ]
    },
    {
      "tabname": "Phiên bản",
      "class": "DepictionStackView",
      "views": [
        {
          "class": "DepictionSubheaderView",
          "title": "v${IOS_VER}"
        },
        {
          "class": "DepictionMarkdownView",
          "markdown": "- Biên dịch với LLVM Clang 21 (chuẩn arm64e ObjC PAC DA 0x80000002 cho Rootless iOS 15–18 & arm64 iOS 13–14 Rootful).\\n- Sửa tương thích icon iOS 13, bảo vệ kích thước dialog trên màn hình thu nhỏ, khôi phục JSON an toàn và tối ưu chọn lại scene.\\n- Đóng gói đầy đủ PreferenceLoader (hiện mục HoBang trong Cài đặt iOS)."
        }
      ]
    }
  ],
  "class": "DepictionTabView"
}
EOF

echo "[OK] Đã tạo Sileo Repo chuẩn APT v${IOS_VER}:"
cat Release
