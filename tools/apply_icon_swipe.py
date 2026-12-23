#!/usr/bin/env python3
"""Apply the desktop-icon swipe-to-split feature to the GraceSplit sources."""
from pathlib import Path
import plistlib
import sys

ROOT = Path(__file__).resolve().parent.parent


def replace(path, old, new):
    p = ROOT / path
    text = p.read_text(encoding="utf-8")
    if new in text:
        return
    if old not in text:
        sys.exit(f"anchor missing in {path}: {old[:80]!r}")
    p.write_text(text.replace(old, new, 1), encoding="utf-8")


HOOK = r'''static IMP gsOrigIconViewLayoutSubviews;

static NSString *gsBundleIdFromIconView(UIView *view) {
    id icon = nil;
    SEL iconSelector = NSSelectorFromString(@"icon");
    @try {
        if ([view respondsToSelector:iconSelector]) {
            icon = ((id (*)(id, SEL))objc_msgSend)(view, iconSelector);
        }
    } @catch (NSException *exception) {
    }
    for (NSString *name in @[@"applicationBundleID", @"bundleIdentifier", @"bundleID"]) {
        SEL selector = NSSelectorFromString(name);
        @try {
            id value = [icon respondsToSelector:selector]
                           ? ((id (*)(id, SEL))objc_msgSend)(icon, selector)
                           : nil;
            if ([value isKindOfClass:[NSString class]] && [value length]) {
                return value;
            }
        } @catch (NSException *exception) {
        }
    }
    return nil;
}

static void gsIconSwipeSplitFired(UIPanGestureRecognizer *gesture) {
    if (gsPrefEnabled != YES || gsPrefIconSwipeSplit != YES ||
        gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }
    CGPoint translation = [gesture translationInView:gesture.view];
    if (translation.y > -48.0 || fabs(translation.y) < fabs(translation.x) * 1.2) {
        return;
    }
    NSString *bundleId = gsBundleIdFromIconView(gesture.view);
    if (!bundleId.length || [bundleId isEqualToString:@"com.apple.springboard"]) {
        return;
    }
    UIView *view = gesture.view;
    CGPoint point = CGPointMake(CGRectGetMidX(view.bounds), CGRectGetMidY(view.bounds));
    if (view.window) {
        point = [view convertPoint:point toCoordinateSpace:view.window.screen.coordinateSpace];
    }
    gsOpenAppAtPoint(point, bundleId, 20, NO, YES);
}

static void gsIconViewLayoutSubviewsHook(id self, SEL _cmd) {
    if (gsOrigIconViewLayoutSubviews) {
        ((void (*)(id, SEL))gsOrigIconViewLayoutSubviews)(self, _cmd);
    }
    if (gsPrefEnabled != YES || gsPrefIconSwipeSplit != YES ||
        ![self isKindOfClass:[UIView class]]) {
        return;
    }
    UIView *view = self;
    const void *key = @selector(gsIconSwipeSplitFired:);
    if (objc_getAssociatedObject(view, key)) {
        return;
    }
    _G61912705 *target = [_G61912705 new];
    __weak UIView *weakView = view;
    __weak _G61912705 *weakTarget = target;
    target.block = ^{
        UIView *iconView = weakView;
        _G61912705 *strongTarget = weakTarget;
        UIPanGestureRecognizer *recognizer =
            objc_getAssociatedObject(iconView, @selector(gsIconSwipeSplitFired:));
        if (recognizer && strongTarget) {
            gsIconSwipeSplitFired(recognizer);
        }
    };
    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc] initWithTarget:target action:@selector(fire:)];
    pan.cancelsTouchesInView = NO;
    pan.delaysTouchesBegan = NO;
    objc_setAssociatedObject(view, key, pan, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(pan, key, target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [view addGestureRecognizer:pan];
}

void gsInstallIconSwipeHook(void) {
    Class iconViewClass = NSClassFromString(@"SBIconView");
    Method layout = class_getInstanceMethod(iconViewClass, @selector(layoutSubviews));
    if (layout && !gsOrigIconViewLayoutSubviews) {
        gsOrigIconViewLayoutSubviews =
            method_setImplementation(layout, (IMP)gsIconViewLayoutSubviewsHook);
    }
}

'''


def patch_makefile():
    for name in ("Makefile", "gracesplitprefs/Makefile"):
        p = ROOT / name
        lines = []
        for line in p.read_text(encoding="utf-8").splitlines(True):
            if "_CFLAGS :=" in line and line.lstrip().startswith(tuple(
                f"{t}_CFLAGS :=" for t in ("gracesplit", "gracesplit-app", "gracesplitprefs")
            )):
                line = line.replace(" -Wno-unused-but-set-global", "")
                if "Wno-error=unknown-warning-option" not in line:
                    line = line.rstrip("\n") + " -Wno-error=unknown-warning-option\n"
            lines.append(line)
        p.write_text("".join(lines), encoding="utf-8")


def add_preference():
    p = ROOT / "gracesplitprefs/Resources/GraceSplit.plist"
    data = plistlib.loads(p.read_bytes())
    items = data["items"]
    if any(item.get("key") == "iconSwipeSplit" for item in items):
        return
    index = next(i for i, item in enumerate(items) if item.get("key") == "iconMenu")
    items.insert(
        index + 1,
        {
            "subtitle": "在桌面图标上向上滑动，直接打开该 App 的分屏。",
            "sfSymbol": "arrow.up.to.line.compact",
            "defaults": "com.zer0.gracesplit",
            "cell": "PSSwitchCell",
            "cellClass": "GSSwitchCell",
            "label": "图标上滑分屏",
            "key": "iconSwipeSplit",
            "PostNotification": "com.zer0.gracesplit.settingschanged",
            "default": True,
        },
    )
    p.write_bytes(plistlib.dumps(data, fmt=plistlib.FMT_BINARY, sort_keys=False))


def main():
    replace(
        "gracesplit/Globals.m",
        "BOOL gsPrefIconMenu;\nBOOL gsPrefHoldPair = YES;",
        "BOOL gsPrefIconMenu;\nBOOL gsPrefIconSwipeSplit = YES;\nBOOL gsPrefHoldPair = YES;",
    )
    replace(
        "gracesplit/GraceSplit.h",
        "extern BOOL gsPrefIconMenu;\nextern BOOL gsPrefHoldPair;",
        "extern BOOL gsPrefIconMenu;\nextern BOOL gsPrefIconSwipeSplit;\nextern BOOL gsPrefHoldPair;",
    )
    replace(
        "gracesplit/GraceSplit.h",
        "void gsRegisterIconActions(void);",
        "void gsInstallIconSwipeHook(void);\nvoid gsRegisterIconActions(void);",
    )
    replace(
        "gracesplit/GraceSplit04.m",
        "    gsInstallSwitcherHooks();\n    static const uint8_t classCipher[10] = {",
        "    gsInstallSwitcherHooks();\n    gsInstallIconSwipeHook();\n    static const uint8_t classCipher[10] = {",
    )
    replace(
        "gracesplit/GraceSplit04.m",
        '    BOOL iconMenu = gsPrefBool(@"iconMenu", YES);\n    BOOL holdPair = gsPrefBool(@"holdPair", YES);',
        '    BOOL iconMenu = gsPrefBool(@"iconMenu", YES);\n'
        '    BOOL iconSwipeSplit = gsPrefBool(@"iconSwipeSplit", YES);\n'
        '    BOOL holdPair = gsPrefBool(@"holdPair", YES);',
    )
    replace(
        "gracesplit/GraceSplit04.m",
        "    gsPrefIconMenu = iconMenu;\n    gsPrefHoldPair = holdPair;",
        "    gsPrefIconMenu = iconMenu;\n    gsPrefIconSwipeSplit = iconSwipeSplit;\n    gsPrefHoldPair = holdPair;",
    )
    replace(
        "gracesplit/GraceSplit12.m",
        "#import <fcntl.h>\n#import <netinet/in.h>",
        "#import <fcntl.h>\n#import <math.h>\n#import <netinet/in.h>",
    )
    replace(
        "gracesplit/GraceSplit12.m",
        "void gsRegisterIconActions(void) {",
        HOOK + "void gsRegisterIconActions(void) {",
    )
    add_preference()
    patch_makefile()
    print("icon swipe-to-split feature applied")


if __name__ == "__main__":
    main()