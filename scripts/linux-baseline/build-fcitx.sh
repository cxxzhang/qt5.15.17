#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
version=5.1.3
archive="$root/build-temp/fcitx5-qt-$version.tar.gz"
digest=fbf5060e94632cdb80cbe8352c217821ebf7bb961b057ab34153f5e53290109e
if [[ ! -f "$archive" ]]; then
  mkdir -p "$root/build-temp"
  curl -fLsS --retry 4 "https://codeload.github.com/fcitx/fcitx5-qt/tar.gz/refs/tags/$version" -o "$archive.tmp"
  mv "$archive.tmp" "$archive"
fi
echo "$digest  $archive" | sha256sum -c -
if [[ "$1" == --fetch ]]; then exit 0; fi

sdk="${1:?SDK required}"
work="${2:?build directory required}"
variant="${3:?variant required}"
plugins="$sdk/plugins/platforminputcontexts"
test -s "$plugins/libibusplatforminputcontextplugin.so"
mkdir -p "$work"
cd "$work"
tar -xzf "$archive" --strip-components=1
cp "$root/scripts/linux-baseline/fcitx.pro" .
printf '#define FCITX5QT5DBUSADDONS_EXPORT\n' >fcitx5qt5dbusaddons_export.h
sed 's/@FCITX5_QT_EXTRA_PLUGIN_NAME@/"fcitx",/' qt5/platforminputcontext/fcitx5.json.in >qt5/platforminputcontext/fcitx5.json
sed -i 's/FCITX_PLUGIN_DATA_FILE_PATH/"fcitx5.json"/' qt5/platforminputcontext/main.h
sed -i 's/std::conditional_t<\(.*TYPE>\)/typename std::conditional<\1::type/' qt5/dbusaddons/fcitxqtdbustypes.h
for source in qt5/platforminputcontext/{fcitxcandidatewindow,qfcitxplatforminputcontext}.cpp; do
  sed -i 's/std::make_unique</makeFcitxUnique</g; 1i#include "fcitxunique.h"' "$source"
done
cat >fcitxunique.h <<'EOF'
#include <memory>
#include <utility>
template<class Value, class... Args>
std::unique_ptr<Value> makeFcitxUnique(Args&&... args) {
    return std::unique_ptr<Value>(new Value(std::forward<Args>(args)...));
}
EOF
qmake="$sdk/bin/qmake"
args=("QMAKE_CC=$CC" "QMAKE_CXX=$CXX" "QMAKE_LINK_SHLIB=$CXX")
if [[ -x "$sdk/host/bin/qmake" ]]; then
  qmake="$sdk/host/bin/qmake"
  args=()
fi
"$qmake" fcitx.pro "CONFIG+=$variant" "${args[@]}"
make -j"${QT_BUILD_JOBS:-$(nproc)}"
install -m 755 libfcitx5platforminputcontextplugin.so "$plugins/"
sources="$sdk/share/fcitx5-qt"
mkdir -p "$sources"
cp "$archive" fcitx.pro "$root/scripts/linux-baseline/build-fcitx.sh" "$root/qtbase/LICENSE.GPL2" "$sources/"
cp -r LICENSES "$sources/"
