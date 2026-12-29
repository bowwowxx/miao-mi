#!/bin/bash
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

# 喵米建置／安裝工具
# 用法: ./miaomi.sh            編譯 + 安裝
#       ./miaomi.sh build      只編譯
#       ./miaomi.sh install    只安裝（已編譯過）
#       ./miaomi.sh uninstall  移除
#       ./miaomi.sh pkg        編譯並打包成 MiaoMi-版本.pkg
# 只支援 Apple Silicon（arm64）

G='\033[32m'; Y='\033[33m'; R='\033[31m'; C='\033[36m'; N='\033[0m'
ok()   { printf "${G}[OK] %s${N}\n" "$1"; }
warn() { printf "${Y}[!!] %s${N}\n" "$1"; }
err()  { printf "${R}[ERR] %s${N}\n" "$1"; exit 1; }

IM_SRC="$ROOT/MiaoMiIM/Sources"
IM_RES="$ROOT/MiaoMiIM/Resources"
IM_BUILD="$ROOT/MiaoMiIM/build"
IM_APP="$IM_BUILD/MiaoMiIM.app"
INSTALL_DIR="/Library/Input Methods"
USER_DIR="$HOME/Library/Application Support/MiaoMi"
IM_BUNDLE_ID="tips.bowwow.inputmethod.miaomi"
HELPER_SRC="$ROOT/MiaoMiHelper"
HELPER_APP="$HELPER_SRC/build/MiaoMiHelper.app"
HELPER_DIR="$HOME/Applications"
HELPER_BUNDLE_ID="tips.bowwow.miaomi.helper"
# macOS 27 把「輔助使用」改名了
ACCESS_NAME="輔助使用"
[ "$(sw_vers -productVersion | cut -d. -f1)" -lt 27 ] || ACCESS_NAME="裝置控制和資料取用"
[ "$(uname -m)" = "arm64" ] || err "喵米只支援 Apple Silicon（arm64），目前是 $(uname -m)"

check_xcode() {
    if ! xcode-select -p &>/dev/null; then
        warn "需要 Xcode Command Line Tools，正在安裝..."
        xcode-select --install
        err "安裝完成後請重新執行 ./miaomi.sh"
    fi
}

build_im() {
    printf "${C}> 編譯輸入法（arm64）...${N}\n"
    rm -rf "$IM_BUILD"
    mkdir -p "$IM_APP/Contents/MacOS" "$IM_APP/Contents/Resources"

    cp "$IM_RES/Info.plist" "$IM_APP/Contents/Info.plist"
    local VER; VER=$(grep -m1 '^## \[' "$ROOT/CHANGELOG.md" | sed 's/.*\[\(.*\)\].*/\1/')
    local HASH; HASH=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")
    local STAMP; STAMP=$(date +%Y%m%d.%H%M)
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VER}" "$IM_APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${VER}.${STAMP}.${HASH}" "$IM_APP/Contents/Info.plist"

    for f in icon.icns \
             zhuyin_data.json t2s.json s2t.json char_freq.json \
             miaomi_capture.sh commands-example.json; do
        [ -f "$IM_RES/$f" ] && cp "$IM_RES/$f" "$IM_APP/Contents/Resources/"
    done
    cp -R "$IM_RES/mascot" "$IM_APP/Contents/Resources/"
    [ -d "$IM_RES/tables" ] && cp -R "$IM_RES/tables" "$IM_APP/Contents/Resources/"
    for d in "$IM_RES"/*.lproj; do
        [ -d "$d" ] && cp -R "$d" "$IM_APP/Contents/Resources/"
    done
    echo -n "APPL????" > "$IM_APP/Contents/PkgInfo"

    xcrun --sdk macosx swiftc -module-name MiaoMiIM \
        -target arm64-apple-macos14.0 \
        -sdk "$(xcrun --sdk macosx --show-sdk-path)" -O \
        -o "$IM_APP/Contents/MacOS/MiaoMiIM" \
        $(find "$IM_SRC" -name "*.swift" | sort)

    # 連結器的臨時簽章識別碼是執行檔名，與 bundle id 不符時 imklaunchagent 會拒絕註冊
    # （輸入法選得到卻不能用）。必須對整個 app 重新簽章，之後不可再修改 app 內容。
    codesign --force --sign - --identifier "$IM_BUNDLE_ID" "$IM_APP"
    codesign --verify --strict "$IM_APP" || err "簽章驗證失敗"

    ok "MiaoMiIM.app (arm64, build $STAMP.$HASH, $(du -sh "$IM_APP" | cut -f1))"
}

# 小幫手：連網、預覽與「輔助使用」權限都在這裡，不在輸入法
build_helper() {
    rm -rf "$HELPER_SRC/build"
    mkdir -p "$HELPER_APP/Contents/MacOS" "$HELPER_APP/Contents/Resources"
    cp "$HELPER_SRC/Resources/Info.plist" "$HELPER_APP/Contents/Info.plist"
    cp "$IM_RES/icon.icns" "$HELPER_APP/Contents/Resources/"
    cp -R "$IM_RES/mascot" "$HELPER_APP/Contents/Resources/"
    local VER; VER=$(grep -m1 '^## \[' "$ROOT/CHANGELOG.md" | sed 's/.*\[\(.*\)\].*/\1/')
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VER}" "$HELPER_APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${VER}.$(date +%Y%m%d.%H%M)" "$HELPER_APP/Contents/Info.plist"
    xcrun --sdk macosx swiftc -module-name MiaoMiHelper -parse-as-library \
        -target arm64-apple-macos14.0 \
        -sdk "$(xcrun --sdk macosx --show-sdk-path)" -O \
        -o "$HELPER_APP/Contents/MacOS/MiaoMiHelper" \
        "$IM_SRC/Shared/Constants.swift" "$IM_SRC/Shared/HelperLink.swift" \
        $(find "$HELPER_SRC/Sources" -name "*.swift" | sort)
    # 固定憑證簽章，重編後才不必重新授權「輔助使用」；沒有憑證的電腦退回臨時簽章
    if ! codesign --force --sign "Apple Development" "$HELPER_APP" 2>/dev/null; then
        warn "沒有 Apple Development 憑證，小幫手改用臨時簽章，每次重裝都要重新授權「$ACCESS_NAME」"
        codesign --force --sign - "$HELPER_APP"
    fi
    codesign --verify --strict "$HELPER_APP" || err "小幫手簽章驗證失敗"
    ok "MiaoMiHelper.app（小幫手）"
}

build_all() {
    build_helper & local helper=$!
    build_im
    wait $helper || err "小幫手編譯失敗"
}

is_adhoc() { codesign -dv "$1" 2>&1 | grep '^Signature=adhoc' >/dev/null; }

do_install() {
    [ -d "$HELPER_APP" ] || err "請先執行 ./miaomi.sh build"
    [ -d "$IM_APP" ] || err "請先執行 ./miaomi.sh build"
    # 裝到本機前先確認架構相符
    local built; built="$(lipo -archs "$IM_APP/Contents/MacOS/MiaoMiIM" 2>/dev/null || true)"
    [ "$built" = "arm64" ] || err "build/ 是「$built」版，不是 arm64，請改跑 ./miaomi.sh 重編再安裝"
    printf "${C}> 安裝輸入法（需要管理員密碼）...${N}\n"
    killall MiaoMiIM 2>/dev/null || true; sleep 1

    sudo rm -rf "$INSTALL_DIR/MiaoMiIM.app"
    sudo cp -R "$IM_APP" "$INSTALL_DIR/"
    sudo chmod -R a+rX "$INSTALL_DIR/MiaoMiIM.app"
    # 輸入密碼時系統可能又把舊版叫起來，複製完要再關一次，否則會繼續跑舊程式
    killall MiaoMiIM 2>/dev/null || true; sleep 1
    ok "輸入法已安裝"

    killall MiaoMiHelper 2>/dev/null && sleep 1
    mkdir -p "$HELPER_DIR"
    # 臨時簽章的授權綁定程式雜湊，重編或換成憑證簽章後就失效，系統設定卻仍顯示已開啟。
    # 新舊版只要有一個是臨時簽章就清掉舊授權，小幫手啟動時才會重新引導；前後都用憑證簽章的仍有效，不清。
    local reauth=""
    is_adhoc "$HELPER_DIR/MiaoMiHelper.app" && reauth=1
    rm -rf "$HELPER_DIR/MiaoMiHelper.app"
    cp -R "$HELPER_APP" "$HELPER_DIR/"
    is_adhoc "$HELPER_DIR/MiaoMiHelper.app" && reauth=1
    if [ -n "$reauth" ]; then
        tccutil reset Accessibility "$HELPER_BUNDLE_ID" >/dev/null 2>&1 \
            || warn "無法清除舊的「$ACCESS_NAME」授權，請在系統設定手動移除喵米小幫手"
    fi
    open "$HELPER_DIR/MiaoMiHelper.app"
    ok "喵米小幫手已安裝到 $HELPER_DIR"

    printf "${C}> 重新啟動輸入法...${N}\n"
    if [ -x /System/Library/Frameworks/InputMethodKit.framework/Versions/A/Resources/imklaunchagent ]; then
        /System/Library/Frameworks/InputMethodKit.framework/Versions/A/Resources/imklaunchagent 2>/dev/null || true
    fi
    open "$INSTALL_DIR/MiaoMiIM.app" 2>/dev/null || true
    sleep 2

    if pgrep -q MiaoMiIM; then
        ok "輸入法已啟動"
        ok "到 系統設定 → 鍵盤 → 輸入方式 → + → 繁體中文 → 喵米"
    else
        warn "系統未自動啟動，請登出再登入"
    fi
    [ -f "$USER_DIR/liu.cin" ] || [ -f "$USER_DIR/liu.bin" ] || warn "首次切換到喵米時會引導匯入 liu.cin 字表"
    if [ -n "$reauth" ]; then
        warn "請重新授權：在小幫手視窗按「前往開啟⋯」，再到「$ACCESS_NAME」打開喵米小幫手，否則 ,,AI、,,CM、,,SH、,,RE 不能用"
    fi
}

# 安裝檔會給別人下載，小幫手一律改用臨時簽章：開發憑證的名稱含有開發者信箱
do_pkg() {
    build_all
    local VER; VER=$(grep -m1 '^## \[' "$ROOT/CHANGELOG.md" | sed 's/.*\[\(.*\)\].*/\1/')
    local W; W=$(mktemp -d)
    mkdir -p "$W/root/Library/Input Methods" "$W/res"
    cp -R "$IM_APP" "$W/root/Library/Input Methods/"
    cp -R "$ROOT/packaging/scripts" "$W/scripts"
    cp -R "$HELPER_APP" "$W/scripts/"
    codesign --force --sign - "$W/scripts/MiaoMiHelper.app" 2>/dev/null
    cp "$ROOT/packaging/resources/conclusion.html" "$W/res/"
    cp "$ROOT/LICENSE" "$W/res/LICENSE.txt"
    # 關掉 relocatable，否則安裝程式可能改裝到其他同 bundle id 的位置（例如 build/）
    pkgbuild --analyze --root "$W/root" "$W/c.plist" >/dev/null
    /usr/libexec/PlistBuddy -c "Add :0:BundleIsRelocatable bool false" "$W/c.plist"
    # 不比較版本，重裝或換回舊版時才不會被略過
    /usr/libexec/PlistBuddy -c "Set :0:BundleIsVersionChecked false" "$W/c.plist"
    pkgbuild --root "$W/root" --component-plist "$W/c.plist" --scripts "$W/scripts" \
        --identifier tips.bowwow.miaomi.pkg --version "$VER" --install-location / "$W/miaomi.pkg" >/dev/null
    sed "s/__VERSION__/$VER/g" "$ROOT/packaging/distribution.xml" > "$W/d.xml"
    productbuild --distribution "$W/d.xml" --resources "$W/res" --package-path "$W" "$ROOT/MiaoMi-$VER.pkg" >/dev/null
    rm -rf "$W"
    ok "MiaoMi-$VER.pkg"
}

do_uninstall() {
    printf "確定要移除喵米？[y/N] "; read -r c
    [[ "$c" =~ ^[Yy]$ ]] || { echo "已取消。"; return; }
    killall MiaoMiIM 2>/dev/null || true; sleep 0.5
    sudo rm -rf "$INSTALL_DIR/MiaoMiIM.app"
    killall MiaoMiHelper 2>/dev/null || true
    rm -rf "$HELPER_DIR/MiaoMiHelper.app"
    defaults delete $IM_BUNDLE_ID 2>/dev/null || true
    printf "一併刪除使用者資料（字表、固定排序）？[y/N] "; read -r c
    [[ "$c" =~ ^[Yy]$ ]] && rm -rf "$USER_DIR" && echo "已刪除 $USER_DIR"
    ok "移除完成，請登出再登入"
}

check_xcode
case "${1:-}" in
    build)     build_all;;
    install)   do_install;;
    uninstall) do_uninstall;;
    pkg)       do_pkg;;
    "")        build_all; do_install;;
    *)         echo "用法: $0 [build|install|uninstall|pkg]"; exit 1;;
esac
