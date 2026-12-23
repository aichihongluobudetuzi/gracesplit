#!/bin/sh
# Builds gracesplit for this device with the toolchain Apelin prepared.
#
# The upstream Makefile expects Theos and a $THEOS that is not here. What
# matters in it is kept: the same sources, the same flags, the two dylibs and
# the preferences bundle, then tools/objc_isa.py and tools/pac.py over the
# arm64e slices, an ad hoc signature on every Mach-O, and one rootless or
# roothide package.
set -eu
: "${APELIN_PACKAGE_DIR:?run this through apelin_project_build}"
: "${APELIN_PROJECT_ROOT:?}" "${APELIN_BOOTSTRAP:?}" "${APELIN_ARCHITECTURE:?}"
: "${APELIN_BUILD_ID:?}" "${TMPDIR:?}"
: "${APELIN_PREFIX?}"

cd "${APELIN_PROJECT_ROOT:?}"
stage="$(mktemp -d "${TMPDIR:?}stage.XXXXXX")"
obj="$(mktemp -d "${TMPDIR:?}obj.XXXXXX")"
trap 'rm -rf -- "${stage:?}" "${obj:?}"' EXIT

PAC="-fptrauth-objc-isa -fno-ptrauth-objc-class-ro -Xclang -objc-relative-method-lists"
WARN="-Wno-unused-variable -Wno-unused-but-set-variable -Wno-unused-function -Wno-unused-parameter -Wno-arc-retain-cycles -Wno-error=arc-performSelector-leaks -Wno-error=deprecated-declarations -Wno-error=incompatible-pointer-types -Wno-error=implicit-function-declaration -Wno-error=nontrivial-memaccess -Wno-error=unused-result"

if [ "$APELIN_BOOTSTRAP" = roothide ]; then
    archs="arm64e"
else
    archs="arm64 arm64e"
fi

dylib_dir="$APELIN_PREFIX/Library/MobileSubstrate/DynamicLibraries"
bundle_dir="$APELIN_PREFIX/Library/PreferenceBundles/gracesplitprefs.bundle"

for a in $archs; do
    mkdir -p "$obj/$a"
    for f in gracesplit/*.m; do
        clang -c -arch "$a" -fobjc-arc -miphoneos-version-min=15.0 -fvisibility=hidden \
            $PAC $WARN -Igracesplit "$f" -o "$obj/$a/sb-$(basename "$f" .m).o"
    done
    for f in gracesplitprefs/*.m; do
        clang -c -arch "$a" -fobjc-arc -miphoneos-version-min=15.0 \
            $PAC $WARN -Igracesplitprefs "$f" -o "$obj/$a/pref-$(basename "$f" .m).o"
    done
    clang -c -arch "$a" -fobjc-arc -miphoneos-version-min=15.0 -fvisibility=hidden \
        $PAC $WARN -Igracesplit-app gracesplit-app/gracesplit-app.m -o "$obj/$a/app.o"

    clang -dynamiclib -arch "$a" -miphoneos-version-min=15.0 -fobjc-arc -Wl,-x \
        -Wl,-install_name,"$dylib_dir/gracesplit.dylib" \
        "$obj/$a"/sb-*.o -o "$obj/$a/gracesplit.dylib" \
        -framework UIKit -framework QuartzCore -framework CoreGraphics \
        -framework CoreImage -framework IOSurface -framework Foundation
    clang -dynamiclib -arch "$a" -miphoneos-version-min=15.0 -fobjc-arc -Wl,-x \
        -Wl,-install_name,"$dylib_dir/gracesplit-app.dylib" \
        "$obj/$a/app.o" -o "$obj/$a/gracesplit-app.dylib" \
        -framework UIKit -framework QuartzCore -framework CoreGraphics \
        -framework IOKit -framework Foundation
    clang -bundle -arch "$a" -miphoneos-version-min=15.0 -fobjc-arc -Wl,-x \
        -F"${SDKROOT:?}/System/Library/PrivateFrameworks" \
        -Wl,-unexported_symbol,'_OBJC_IVAR_$_GSLinkListCell._accessory' \
        -Wl,-unexported_symbol,'_OBJC_IVAR_$_GSLinkListCell._chevron' \
        -Wl,-unexported_symbol,'_OBJC_IVAR_$_GSLinkListCell._valueLabel' \
        -Wl,-unexported_symbol,'_OBJC_IVAR_$_GSSegmentCell._seg' \
        "$obj/$a"/pref-*.o -o "$obj/$a/gracesplitprefs" \
        -framework UIKit -framework Preferences -framework Foundation
done

merge() {
    out=$1
    set --
    for a in $archs; do
        if [ ! -f "$obj/$a/$out" ]; then
            echo "missing $obj/$a/$out" >&2
            exit 1
        fi
        set -- "$@" "$obj/$a/$out"
    done
    if [ $# -gt 1 ]; then
        lipo -create "$@" -output "$obj/packed-$out"
        mv "$obj/packed-$out" "$obj/$out"
    else
        mv "$1" "$obj/$out"
    fi
}

for out in gracesplit.dylib gracesplit-app.dylib gracesplitprefs; do
    merge "$out"
done

if command -v python3 >/dev/null 2>&1; then
    python3 tools/objc_isa.py "$obj/gracesplit.dylib" "$obj/gracesplit-app.dylib" \
        "$obj/gracesplitprefs"
    python3 tools/pac.py "$obj/gracesplit.dylib" "$obj/gracesplit-app.dylib" \
        "$obj/gracesplitprefs"
else
    echo "python3 is not here; the isa rewrites and the pac check are skipped"
fi

ldid -S "$obj/gracesplit.dylib"
ldid -S "$obj/gracesplit-app.dylib"
ldid -S "$obj/gracesplitprefs"

install -d "$stage$dylib_dir" "$stage$bundle_dir" \
    "$stage$APELIN_PREFIX/Library/PreferenceLoader/Preferences" "$stage/DEBIAN"
install -m 0755 "$obj/gracesplit.dylib" "$stage$dylib_dir/gracesplit.dylib"
install -m 0755 "$obj/gracesplit-app.dylib" "$stage$dylib_dir/gracesplit-app.dylib"
install -m 0644 gracesplit.plist "$stage$dylib_dir/gracesplit.plist"
install -m 0644 gracesplit-app.plist "$stage$dylib_dir/gracesplit-app.plist"
install -m 0755 "$obj/gracesplitprefs" "$stage$bundle_dir/gracesplitprefs"
install -m 0644 gracesplitprefs/Resources/Info.plist "$stage$bundle_dir/Info.plist"
install -m 0644 gracesplitprefs/Resources/GraceSplit.plist "$stage$bundle_dir/GraceSplit.plist"
for png in gracesplitprefs/Resources/*.png; do
    install -m 0644 "$png" "$stage$bundle_dir/$(basename "$png")"
done
install -m 0644 layout/Library/PreferenceLoader/Preferences/gracesplit.plist \
    "$stage$APELIN_PREFIX/Library/PreferenceLoader/Preferences/gracesplit.plist"
if [ -f layout/DEBIAN/postrm ]; then
    install -m 0755 layout/DEBIAN/postrm "$stage/DEBIAN/postrm"
fi

sed -e "s/^Architecture:.*/Architecture: $APELIN_ARCHITECTURE/" control > "$stage/DEBIAN/control"

dpkg-deb -b --root-owner-group "$stage" "$APELIN_PACKAGE_DIR/"
echo "built package in $APELIN_PACKAGE_DIR for $APELIN_BOOTSTRAP ($APELIN_ARCHITECTURE), build $APELIN_BUILD_ID"
ls -l "$APELIN_PACKAGE_DIR"