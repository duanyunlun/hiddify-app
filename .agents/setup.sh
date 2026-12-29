#!/usr/bin/env bash
set -euo pipefail

# Ensure non-interactive shells load PATH / env exports from ~/.bashrc.
touch "$HOME/.bashrc"
sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true

if ! grep -qF '$HOME/.pub-cache/bin' "$HOME/.bashrc"; then
  echo 'export PATH="$HOME/.local/bin:$HOME/.pub-cache/bin:$PATH"' >> "$HOME/.bashrc"
fi

NDK_VER="$(sed -n 's/.*ndkVersion[[:space:]]*"\([^"]*\)".*/\1/p' android/app/build.gradle | head -n 1)"
NDK_VER="${NDK_VER:-28.2.13676358}"
NDK_DIR="${ANDROID_HOME:-/opt/android-sdk}/ndk/${NDK_VER}"
NDK_LINE="export ANDROID_NDK_HOME=\"${NDK_DIR}\""
grep -qxF "$NDK_LINE" "$HOME/.bashrc" || echo "$NDK_LINE" >> "$HOME/.bashrc"

export PATH="$HOME/.local/bin:$HOME/.pub-cache/bin:$PATH"
export ANDROID_NDK_HOME="$NDK_DIR"

# Rewrite GitHub SSH URLs to HTTPS (needed for hiddify-core submodule) and trust /opt/flutter.
(git config --global --get-all url."https://github.com/".insteadOf 2>/dev/null || true) | grep -qxF "ssh://git@github.com/" \
  || git config --global --add url."https://github.com/".insteadOf "ssh://git@github.com/"
(git config --global --get-all url."https://github.com/".insteadOf 2>/dev/null || true) | grep -qxF "git@github.com:" \
  || git config --global --add url."https://github.com/".insteadOf "git@github.com:"
if [ -d /opt/flutter ]; then
  (git config --global --get-all safe.directory 2>/dev/null || true) | grep -qxF "/opt/flutter" \
    || git config --global --add safe.directory /opt/flutter
fi

# Install Ubuntu 24.04-compatible Linux desktop and protobuf dependencies.
APT_PKGS=(
  libgtk-3-dev
  libx11-dev
  libayatana-appindicator3-dev
  libcurl4-openssl-dev
  libglib2.0-dev
  libstdc++-12-dev
  lld
  rsync
  protobuf-compiler
  patchelf
)
MISSING_PKGS=()
for pkg in "${APT_PKGS[@]}"; do
  if ! dpkg -s "$pkg" >/dev/null 2>&1; then
    MISSING_PKGS+=("$pkg")
  fi
done
if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
  DEBIAN_FRONTEND=noninteractive sudo apt-get update -y
  DEBIAN_FRONTEND=noninteractive sudo apt-get install -y --no-install-recommends "${MISSING_PKGS[@]}"
fi

# Sync preinstalled /opt/flutter SDK to the version required by pubspec.yaml.
FLUTTER_VER="$(sed -n '/environment:/,/flutter:/ s/.*flutter:[[:space:]]*//p' pubspec.yaml | tr -d " '^\"")"
FLUTTER_VER="${FLUTTER_VER:-3.50.3}"
if [ -d /opt/flutter/.git ]; then
  if [ "$(git -C /opt/flutter describe --tags --exact-match 2>/dev/null || true)" != "$FLUTTER_VER" ]; then
    git -C /opt/flutter fetch --tags origin "refs/tags/${FLUTTER_VER}:refs/tags/${FLUTTER_VER}"
    git -C /opt/flutter checkout "$FLUTTER_VER"
  fi
fi
flutter config --no-analytics
flutter --version

# Activate Dart global CLI tools used by Makefile targets.
command -v protoc-gen-dart >/dev/null 2>&1 || dart pub global activate protoc_plugin
command -v fastforge >/dev/null 2>&1 || dart pub global activate fastforge

# Install Android NDK matching android/app/build.gradle if sdkmanager is available.
if command -v sdkmanager >/dev/null 2>&1 && [ ! -d "$NDK_DIR" ]; then
  (yes || true) | sdkmanager --install "ndk;${NDK_VER}"
  (yes || true) | sdkmanager --licenses >/dev/null || true
fi

# Initialize hiddify-core submodule BEFORE extracting prebuilt binaries into hiddify-core/bin/.
git submodule update --init --jobs 8 hiddify-core

# Fetch Dart packages, generate translations and code, and download prebuilt core libraries.
flutter pub get
dart run slang
dart run build_runner build
if [ ! -f hiddify-core/bin/lib/hiddify-core.so ] || [ ! -f hiddify-core/bin/HiddifyCli ]; then
  make linux-amd64-libs
fi
if [ ! -f android/app/libs/hiddify-core.aar ]; then
  make android-libs
fi
