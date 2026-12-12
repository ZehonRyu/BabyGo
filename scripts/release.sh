#!/usr/bin/env bash
# 一键发版：以 pubspec.yaml 为唯一版本源，构建 APK 并生成 release.json。
# 用法：
#   ./scripts/release.sh "本次更新说明"
#   API_BASE_URL=http://192.168.1.8:8000/api ./scripts/release.sh "更新说明"
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FRONT="$ROOT/BabyGo-front"
RELEASE_DIR="$ROOT/BabyGo-backend/data/releases"
NOTES="${1:-体验优化与稳定性提升}"
API_URL="${API_BASE_URL:-http://192.168.10.103:8000/api}"
FLUTTER="${FLUTTER:-/Users/lzh/Project/flutter_sdk/flutter/bin/flutter}"
JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home}"
ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/Users/lzh/Project/android-sdk}"
export JAVA_HOME ANDROID_SDK_ROOT

# 1. 从 pubspec.yaml 读版本（唯一真源）
VERSION_LINE="$(grep -m1 '^version:' "$FRONT/pubspec.yaml")"
VERSION="${VERSION_LINE#version: }"
VERSION="$(echo "$VERSION" | tr -d ' ')"
APP_VERSION="${VERSION%+*}"
BUILD_NUMBER="${VERSION##*+}"
if [ -z "$APP_VERSION" ] || [ -z "$BUILD_NUMBER" ]; then
  echo "无法从 pubspec.yaml 解析版本号（应为 x.y.z+build）" >&2
  exit 1
fi
echo "版本：$APP_VERSION ($BUILD_NUMBER)"

# 2. 同步 app_version.dart（避免五处手改）
cat > "$FRONT/lib/config/app_version.dart" <<EOF
/// 与 pubspec.yaml 的 version 保持同步（由 scripts/release.sh 自动生成，勿手改）
class AppVersion {
  static const String version = '$APP_VERSION';
  static const int buildNumber = $BUILD_NUMBER;
  static String get label => '\$version+\$buildNumber';
}
EOF

# 3. 构建
echo "构建 APK（API=${API_URL}）..."
cd "$FRONT"
"$FLUTTER" build apk --release \
  --target-platform android-arm64 \
  --android-skip-build-dependency-validation \
  --dart-define="API_BASE_URL=$API_URL"

# 4. 拷贝 + 生成 release.json
mkdir -p "$RELEASE_DIR"
APK_SRC="$FRONT/build/app/outputs/flutter-apk/app-release.apk"
APK_DST="$RELEASE_DIR/app-release.apk"
cp -f "$APK_SRC" "$APK_DST"
SHA256="$(shasum -a 256 "$APK_DST" | awk '{print $1}')"

NOTES_JSON="$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1], ensure_ascii=False))' "$NOTES")"
cat > "$RELEASE_DIR/release.json" <<EOF
{
  "latest_version": "$APP_VERSION",
  "latest_build": $BUILD_NUMBER,
  "min_supported_build": 1,
  "force_update": false,
  "apk_url": "",
  "sha256": "$SHA256",
  "release_notes": $NOTES_JSON
}
EOF

echo "完成：$APK_DST"
echo "sha256: $SHA256"
echo "提示：如需改 min_supported_build / force_update，直接编辑 release.json（即时生效）"
