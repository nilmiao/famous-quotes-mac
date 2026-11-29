#!/bin/bash
# 编译并打包成 dist/名人名言.app。
#
# 产物里带一个桌面小组件扩展（Contents/PlugIns/QuoteWidget.appex），只有 --install 装进
# 「应用程序」的那份会登记给系统。
#
# 用法：
#   scripts/build_app.sh             只打包
#   scripts/build_app.sh --run       打包后退出正在运行的旧实例，启动 dist 里的新包
#   scripts/build_app.sh --install   打包后安装或更新到「应用程序」并从那里启动
#
# 更新应用就是重新跑一次 --install（或 --run）。收藏和语言设置存在系统偏好里，不在应用包内，更新不会丢。
# --install 会用新包整体替换 /Applications/名人名言.app；想装到别处可设环境变量 INSTALL_DIR。
#
# 只需要 Command Line Tools，不需要完整 Xcode。每次都会重建 dist 里的 .app。
# 自检：打包前先跑 scripts/check_data.py（数据和肖像是否齐全），编译后再跑应用自带的
# --selftest（收藏与翻页逻辑），任何一项不过就中止，不会产出半成品。
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="名人名言"
APP="dist/${APP_NAME}.app"
VERSION="1.4"
MODE="${1:-}"
case "$MODE" in
    ""|--run|--install) ;;
    *) echo "不认识的参数: $MODE（可用: --run、--install）" >&2; exit 2 ;;
esac
PYTHON="${PYTHON:-/opt/homebrew/bin/python3}"
command -v "$PYTHON" >/dev/null 2>&1 || PYTHON=python3

"$PYTHON" scripts/check_data.py

swift build -c release 2>&1 | grep -v "ld: warning: search path" || true
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/FamousPeople"
WIDGET_BIN="$BIN_DIR/QuoteWidget"
[ -x "$BIN" ] || { echo "编译产物不存在: $BIN" >&2; exit 1; }
[ -x "$WIDGET_BIN" ] || { echo "小组件编译产物不存在: $WIDGET_BIN" >&2; exit 1; }
"$BIN" --selftest

# 图标不存在，或图标脚本比现有图标新，就重新生成
if [ ! -f Resources/AppIcon.icns ] || [ scripts/make_icon.swift -nt Resources/AppIcon.icns ]; then
    WORK="$(mktemp -d)"
    swift scripts/make_icon.swift "$WORK/icon-1024.png"
    mkdir "$WORK/AppIcon.iconset"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$WORK/icon-1024.png" --out "$WORK/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z "$double" "$double" "$WORK/icon-1024.png" --out "$WORK/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$WORK/AppIcon.iconset" -o Resources/AppIcon.icns
    rm -rf "$WORK"
    echo "已生成 Resources/AppIcon.icns"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/FamousPeople"
cp Resources/quotes.json Resources/CREDITS.json Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/Portraits "$APP/Contents/Resources/Portraits"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>local.famouspeople.quotes</string>
    <key>CFBundleExecutable</key><string>FamousPeople</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key><string>local.famouspeople.quotes</string>
            <key>CFBundleURLSchemes</key><array><string>famouspeople</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

# ---- 桌面小组件扩展 ----
# 小组件进程内存很紧，肖像缩到长边 600 像素再放进扩展；语录数据直接复制一份。
APPEX="$APP/Contents/PlugIns/QuoteWidget.appex"
mkdir -p "$APPEX/Contents/MacOS" "$APPEX/Contents/Resources/Portraits"
cp "$WIDGET_BIN" "$APPEX/Contents/MacOS/QuoteWidget"
cp Resources/quotes.json "$APPEX/Contents/Resources/"
for f in Resources/Portraits/*.jpg; do
    sips -Z 600 -s formatOptions 80 "$f" --out "$APPEX/Contents/Resources/Portraits/$(basename "$f")" >/dev/null
done

cat > "$APPEX/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>QuoteWidget</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key><string>local.famouspeople.quotes.widget</string>
    <key>CFBundleExecutable</key><string>QuoteWidget</string>
    <key>CFBundlePackageType</key><string>XPC!</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
PLIST

# 小组件必须在沙盒里运行；只额外开一条只读例外，读主程序写的 widget-settings.json
ENTITLEMENTS="$(mktemp)"
cat > "$ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key><true/>
    <key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key>
    <array><string>/Library/Application Support/FamousPeople/</string></array>
</dict>
</plist>
PLIST

# 先签里层的扩展再签外层的应用，外层签名会把里层的签名一起封进去
codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APPEX" >/dev/null 2>&1
rm -f "$ENTITLEMENTS"
codesign --force --sign - "$APP" >/dev/null 2>&1
codesign --verify --deep --strict "$APP"
echo "已打包 $APP  ($(du -sh "$APP" | cut -f1))"

# 退出正在运行的旧实例。不退的话 open 只会把旧进程切到前台，看到的还是旧版本。
quit_running() {
    if pkill -x FamousPeople 2>/dev/null; then
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            pgrep -x FamousPeople >/dev/null || break
            sleep 0.3
        done
    fi
}

if [ "$MODE" = "--run" ]; then
    quit_running
    open "$APP"
    echo "已启动 $APP"
elif [ "$MODE" = "--install" ]; then
    DEST="${INSTALL_DIR:-/Applications}/${APP_NAME}.app"
    quit_running
    mkdir -p "$DEST"
    # --delete 让目标和新包完全一致，旧版本里已经删掉的文件不会残留
    rsync -a --delete "$APP/" "$DEST/"
    codesign --verify --deep --strict "$DEST"
    # 只让「应用程序」里这份提供小组件：撤掉 dist 里那份的登记，再登记安装的这份
    LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
    pluginkit -r "$PWD/$APP/Contents/PlugIns/QuoteWidget.appex" 2>/dev/null || true
    "$LSREGISTER" -u "$PWD/$APP" 2>/dev/null || true
    "$LSREGISTER" -f "$DEST"
    pluginkit -a "$DEST/Contents/PlugIns/QuoteWidget.appex"
    open "$DEST"
    echo "已安装并启动 $DEST（版本 $VERSION）"
fi
