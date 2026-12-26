#!/usr/bin/env bash
set -euo pipefail

PACKAGE_NAME="${1:-ru.dublgis.dgismobile}"
SERIAL="${ANDROID_SERIAL:-}"

adb_cmd() {
  if [[ -n "$SERIAL" ]]; then
    adb -s "$SERIAL" "$@"
  else
    adb "$@"
  fi
}

echo "=== 2GIS Android Auto Fix ==="

if ! command -v adb >/dev/null 2>&1; then
  echo "[!] adb not found. Install Android SDK Platform-Tools first:"
  echo "    https://developer.android.com/tools/releases/platform-tools"
  exit 1
fi

if [[ -z "$SERIAL" ]]; then
  READY="$(adb devices | awk 'NR>1 && $2=="device" {print $1}')"
  COUNT="$(echo "$READY" | sed '/^$/d' | wc -l | tr -d ' ')"
  if [[ "$COUNT" -eq 0 ]]; then
    if adb devices | awk 'NR>1 && $2=="unauthorized" {found=1} END{exit !found}'; then
      echo "[!] Phone found but unauthorized. Unlock it and allow USB debugging."
    else
      echo "[!] No device found. Connect your phone via USB and enable USB debugging."
    fi
    exit 1
  fi
  if [[ "$COUNT" -gt 1 ]]; then
    echo "[!] Multiple devices found. Set ANDROID_SERIAL=<id> and re-run."
    exit 1
  fi
  SERIAL="$READY"
fi

echo "[+] Device: $SERIAL"

PATHS=()
while IFS= read -r line; do
  line="${line//$'\r'/}"
  if [[ "$line" == package:* ]]; then
    PATHS+=("${line#package:}")
  fi
done < <(adb_cmd shell pm path "$PACKAGE_NAME")

if [[ "${#PATHS[@]}" -eq 0 ]]; then
  echo "[!] Package '$PACKAGE_NAME' is not installed on this device."
  exit 1
fi

DUMP="$(adb_cmd shell dumpsys package "$PACKAGE_NAME" | tr -d '\r')"
VERSION="$(echo "$DUMP" | grep -m1 'versionName=' | sed 's/^ *//' || true)"
INSTALLER="$(echo "$DUMP" | grep -m1 'installerPackageName=' | sed 's/^ *//' || true)"
[[ -n "$VERSION" ]] && echo "    $VERSION"
[[ -n "$INSTALLER" ]] && echo "    Before: $INSTALLER"

if [[ "$INSTALLER" == "installerPackageName=com.android.vending" ]]; then
  echo "[ok] Installer is already Google Play (com.android.vending). Nothing to do."
  exit 0
fi

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

LOCAL_APKS=()
echo "[*] Pulling APK files (${#PATHS[@]})..."
for i in "${!PATHS[@]}"; do
  remote="${PATHS[$i]}"
  name="$(basename "$remote")"
  [[ -z "$name" ]] && name="split_$((i + 1)).apk"
  local_file="$TMPDIR/$name"
  adb_cmd pull "$remote" "$local_file"
  LOCAL_APKS+=("$local_file")
done

echo "[*] Reinstalling in place with installer=com.android.vending..."
if [[ "${#LOCAL_APKS[@]}" -eq 1 ]]; then
  adb_cmd install -r -i com.android.vending "${LOCAL_APKS[0]}"
else
  adb_cmd install-multiple -r -i com.android.vending "${LOCAL_APKS[@]}"
fi

AFTER="$(adb_cmd shell dumpsys package "$PACKAGE_NAME" | tr -d '\r' | grep -m1 'installerPackageName=' | sed 's/^ *//' || true)"
[[ -n "$AFTER" ]] && echo "    After:  $AFTER"

echo
echo "[ok] Done! Data and offline maps are preserved."
echo "     Disable auto-updates for 2GIS in Galaxy Store / RuStore so the tag isn't overwritten."
echo "     Verify in your car (or via Android Auto Desktop Head Unit)."
