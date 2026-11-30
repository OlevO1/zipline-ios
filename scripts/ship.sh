#!/usr/bin/env bash
# Release build, writing the version into the Info.plist of the app and the share extension, checks,
# unsigned IPA into $IPA_DIR (Feather signs it).
#
# Usage: scripts/ship.sh [--bump]
#   --bump  increments the patch part of VERSION (1.0.0 → 1.0.1) before the build
# Output: $IPA_DIR/Zipline-<version>.ipa (build/ipa by default). Per-machine settings: scripts/ship.local.env
# (not in the repo), e.g. IPA_DIR=/path/to/ipa and IPA_LINK_BASE=http://<host>:<port>
set -euo pipefail

scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$scripts/.." && pwd)
if [[ -f "$root/scripts/ship.local.env" ]]; then source "$root/scripts/ship.local.env"; fi
dest=${IPA_DIR:-$root/build/ipa}
min_sdk=27.0

fail() { echo "ship: $*" >&2; exit 1; }

cd "$root"
if [ "${1:-}" = "--bump" ]; then
  IFS=. read -r major minor patch < VERSION
  echo "$major.$minor.$((patch + 1))" > VERSION
  echo "ship: VERSION → $(cat VERSION)"
fi
version=$(tr -d '[:space:]' < VERSION)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "invalid VERSION: '$version'"
build=$(git rev-list --count HEAD)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

xtool dev build --configuration release 2>&1 | tee "$tmp/build.log"
app=$(sed -n 's/.*Wrote to //p' "$tmp/build.log" | tr -d '\r' | tail -n 1)
[ -d "$app" ] || fail "no .app path in the xtool output"

mkdir "$tmp/Payload"
cp -a "$app" "$tmp/Payload/Zipline.app"
bundle="$tmp/Payload/Zipline.app"
appex="$bundle/PlugIns/ZiplineShare.appex"
[ -d "$appex" ] || fail "PlugIns/ZiplineShare.appex is missing"

# Same version in the app and the extension, otherwise iOS won't install it.
python3 - "$version" "$build" "$bundle/Info.plist" "$appex/Info.plist" <<'EOF'
import plistlib, sys
version, build = sys.argv[1], sys.argv[2]
for path in sys.argv[3:]:
    raw = open(path, "rb").read()
    info = plistlib.loads(raw)
    info["CFBundleShortVersionString"] = version
    info["CFBundleVersion"] = build
    fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
    open(path, "wb").write(plistlib.dumps(info, fmt=fmt))
EOF

plist() { python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))[sys.argv[2]])' "$1" "$2"; }

# 1. The appex isn't empty (xtool #313: the linker may drop the target's code). Size is not a good
# signal (the release skeleton's appex is ~76 KB yet complete), so we look for the principal class's
# ObjC name in the binary. For the "Module.Class" form the runtime name is _TtC<n>Module<n>Class.
appex_exe="$appex/$(plist "$appex/Info.plist" CFBundleExecutable)"
principal=$(python3 -c 'import plistlib, sys; print(plistlib.load(open(sys.argv[1], "rb"))["NSExtension"]["NSExtensionPrincipalClass"])' "$appex/Info.plist")
if [[ "$principal" == *.* ]]; then
  mod=${principal%%.*}; cls=${principal#*.}
  principal="_TtC${#mod}${mod}${#cls}${cls}"
fi
# > /dev/null instead of grep -q: -q exits early, strings gets SIGPIPE, and pipefail treats it as a failure.
strings -a "$appex_exe" | grep -xF "$principal" > /dev/null \
  || fail "the appex does not contain the principal class ($principal), the linker dropped the code"
echo "ship: appex $(stat -c %s "$appex_exe") bytes, principal class: $principal"

# 2. sdk ≥ 27.0 in both binaries (below that there's no Liquid Glass).
for dir in "$bundle" "$appex"; do
  exe="$dir/$(plist "$dir/Info.plist" CFBundleExecutable)"
  read -r _ minos _ sdk <<<"$(python3 "$scripts/macho-sdk-version.py" "$exe")"
  echo "ship: $(basename "$exe") minos $minos sdk $sdk"
  [ "$(printf '%s\n' "$min_sdk" "$sdk" | sort -V | head -n 1)" = "$min_sdk" ] \
    || fail "$(basename "$exe") sdk $sdk < $min_sdk; set platforms to .iOS(\"$min_sdk\")"
done

# 3. The app and appex versions match.
app_v=$(plist "$bundle/Info.plist" CFBundleShortVersionString)
appex_v=$(plist "$appex/Info.plist" CFBundleShortVersionString)
[ "$app_v" = "$appex_v" ] || fail "version mismatch: app $app_v, appex $appex_v"
echo "ship: version $app_v ($build)"

ipa="Zipline-$version.ipa"
(cd "$tmp" && zip -qry "$ipa" Payload)
mkdir -p "$dest"
cp "$tmp/$ipa" "$dest/$ipa"
echo "IPA: $dest/$ipa"
if [[ -n "${IPA_LINK_BASE:-}" ]]; then echo "Link: ${IPA_LINK_BASE%/}/$ipa"; fi
if [ "${1:-}" = "--bump" ]; then
  echo "Reminder: commit VERSION: git commit -m \"chore: v$version\" VERSION"
fi
