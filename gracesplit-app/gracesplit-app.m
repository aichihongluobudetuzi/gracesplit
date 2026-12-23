#import "gracesplit-app.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <dlfcn.h>
#import <math.h>
#import <string.h>
#import <unistd.h>

static NSMutableArray *keyboardLog;
static BOOL typingActive;
static CGFloat reportedHeight;
static CGFloat reportedWidth;
static CGFloat reportedX;
static NSHashTable *dockViews;
static _Ge92f0d0e *noopTarget;
static _G42208692 *holdTarget;
static NSMapTable *observerProxies;
static __weak UIView *hostView;
static CFTimeInterval lastModeCheck;
static BOOL resizerHookInstalled;
static CGFloat lastReportedHeight;
static uint64_t lastHeightState;
static NSTimer *compactTimer;
static BOOL isInputUI;
static Class hostClass;
static BOOL assistantHookInstalled;
static Class assistantClass;
static BOOL dictationRunning;
static __weak id lastFirstResponder;
static BOOL markedTextActive;
static int shouldShowCount;
static int debugCount;
static NSTimer *externalTimer;
static BOOL externalGlobeShown;
static NSInteger lastTextOffset = -2;
static CGFloat cachedLayoutX = -1;

static int didShowToken = -1;
static int willHideToken = -1;
static int willShowToken = -1;
static int heightToken = -1;
static int noAvoidToken = -1;
static int modeListToken = -1;
static int compactToken = -1;
static int heightPidToken = -1;
static int radiusToken = -1;
static int orientToken = -1;
static int actionToken = -1;
static int cornersToken = -1;
static int debugToken = -1;
static int externalGlobeToken = -1;

static char savedImageKey;
static char holdGestureKey;

static NSMutableArray *observerTokens;
static id inputModeObserverToken;
static BOOL keyboardObserversAllowed;
static BOOL keyboardObserversActive;
static void (*origHostWillMoveToWindow)(id, SEL, id);

static void (*origApplyInsets)(id, SEL, CGRect, CGFloat);
static void (*origShowSwitcherShouldAutoHide)(id, SEL, BOOL);
static void (*origShowAsPopup)(id, SEL, id, id);
static void (*origShowSwitcherHUD)(id, SEL);
static BOOL (*origShouldBeShown)(id, SEL, id, id);
static void (*origHostLayoutSubviews)(id, SEL);
static id (*origInitWithScreen)(id, SEL, id, NSInteger, BOOL, BOOL);
static BOOL (*origShowsGlobeAndDictation)(id, SEL);
static void (*origAddObserver)(id, SEL, id, SEL, NSNotificationName, id);
static id (*origAddObserverForName)(id, SEL, NSNotificationName, id, NSOperationQueue *, void (^)(NSNotification *));
static void (*origRemoveObserver)(id, SEL, id);
static void (*origRemoveObserverNameObject)(id, SEL, id, NSNotificationName, id);
static CGFloat (*origVerticalOverlapScene)(id, SEL, id, id);
static CGFloat (*origVerticalOverlapResponder)(id, SEL, id, id);
static void (*origSetKeyplaneName)(id, SEL, NSString *);
static NSString *(*origCacheKey)(id, SEL);
static BOOL (*origGlobeKeyDisplaysAsEmoji)(id, SEL);
static UIEdgeInsets (*origDeviceSpecificPadding)(id, SEL, NSInteger, id);
static void (*origDockLayoutSubviews)(id, SEL);
static void (*origDockItemTapped)(id, SEL, id, id);
static void (*origAssistantLayoutSubviews)(id, SEL);
static void (*origWebViewResize)(id, SEL, void (^)(void));

static BOOL featureEnabled(void);
static uint64_t featureFlags(void);
static CGFloat cornerRadiusValue(void);
static BOOL extensionInputMode(void);
static BOOL noAvoidActive(void);
static BOOL compactLayoutActive(void);
static int orientationMode(void);
static void debugReport(uint16_t code);
static NSArray *allWindows(void);
static id firstResponder(void);
static CGFloat accessoryHeight(void);
static id inputModeController(void);
static NSString *sharedInputModeControllerName(void);
static NSString *currentInputModeName(void);
static void reportInputModeIndex(void);
static void reportKeyboardSize(CGFloat width, CGFloat height, CGFloat x);
static void relayoutAssistant(void);
static void refreshHostViews(void);
static void updateHostMask(UIView *view);
static CGRect dockFrame(UIView *view);
static CGRect visibleFrame(UIView *view);
static UIButton *dockButton(UIView *view, NSString *key);
static void updateDockButton(UIButton *button, NSString *imageName, BOOL enabled);
static UIImageView *symbolImageView(NSString *name);
static UIView *findSubview(UIView *view, Class cls, int depth);
static BOOL viewVisible(UIView *view);
static BOOL viewObstructed(UIView *view, UIView *root, CGRect rect, NSArray *exclude);
static void installResizerHook(void);
static void installAssistantHook(void);
static void updateCompactTimer(void);
static void orientationChanged(void);
static void keyboardAction(int token);
static BOOL isKeyboardNotificationName(NSString *name);
static BOOL isSystemImagePath(const char *path);
static void removeObserverProxies(id center, id observer, NSNotificationName name, id object);
static BOOL gsIsServiceOrExtensionProcess(void);
static void gsHandleKeyboardNotification(NSNotification *notification);
static void gsRemoveAllNotificationObservers(void);
static void gsEnsureKeyboardObservers(void);
static void hostWillMoveToWindowHook(UIView *self, SEL _cmd, UIWindow *window);

static BOOL featureEnabled(void) {
    if (compactToken < 0) {
        return NO;
    }
    uint64_t state = 0;
    notify_get_state(compactToken, &state);
    return state != 0;
}

static uint64_t featureFlags(void) {
    if (compactToken < 0) {
        return 0;
    }
    uint64_t state = 0;
    notify_get_state(compactToken, &state);
    if (state & 8) {
        return state;
    }
    return state != 0 ? 0xf1f : 0;
}

static CGFloat cornerRadiusValue(void) {
    if (radiusToken < 0 || !featureEnabled()) {
        return 0;
    }
    uint64_t state = 0;
    notify_get_state(radiusToken, &state);
    return (CGFloat)state / 100.0;
}

static NSString *sharedInputModeControllerName(void) {
    return NSStringFromSelector(@selector(sharedInputModeController));
}

static NSString *currentInputModeName(void) {
    return @"currentInputMode";
}

static id inputModeController(void) {
    Class cls = objc_getClass("UIKeyboardInputModeController");
    SEL sel = NSSelectorFromString(sharedInputModeControllerName());
    if (![cls respondsToSelector:sel]) {
        return nil;
    }
    return ((id (*)(id, SEL))objc_msgSend)(cls, sel);
}

static BOOL extensionInputMode(void) {
    Class cls = objc_getClass("UIKeyboardInputModeController");
    SEL sel = NSSelectorFromString(sharedInputModeControllerName());
    id controller = nil;
    if ([cls respondsToSelector:sel]) {
        controller = ((id (*)(id, SEL))objc_msgSend)(cls, sel);
    }
    sel = NSSelectorFromString(currentInputModeName());
    id mode = nil;
    if ([controller respondsToSelector:sel]) {
        mode = ((id (*)(id, SEL))objc_msgSend)(controller, sel);
    }
    sel = @selector(isExtensionInputMode);
    if (![mode respondsToSelector:sel]) {
        return NO;
    }
    return ((BOOL (*)(id, SEL))objc_msgSend)(mode, sel);
}

static BOOL noAvoidActive(void) {
    if (noAvoidToken < 0) {
        notify_register_check("com.zer0.gracesplit.kbnoavoid", &noAvoidToken);
        if (noAvoidToken < 0) {
            return NO;
        }
    }
    uint64_t state = 0;
    if (notify_get_state(noAvoidToken, &state) != 0 || state == 0) {
        return NO;
    }
    if (!featureEnabled()) {
        return NO;
    }
    pid_t pid = getpid();
    return pid == (pid_t)(state >> 32) || pid == (pid_t)(uint32_t)state;
}

static BOOL compactLayoutActive(void) {
    if (cornerRadiusValue() > 0 || noAvoidActive()) {
        if (extensionInputMode()) {
            return NO;
        }
        return (featureFlags() >> 1) & 1;
    }
    return NO;
}

static int orientationMode(void) {
    if (orientToken < 0) {
        return 0;
    }
    uint64_t state = 0;
    notify_get_state(orientToken, &state);
    uint32_t mode = (uint32_t)state & 0xff;
    int pid = (int)(state >> 8);
    if (pid > 0 && (mode == 1 || mode == 2)) {
        if (isInputUI) {
            return mode;
        }
        if (getpid() == pid) {
            return mode;
        }
    }
    return 0;
}

static void debugReport(uint16_t code) {
    uint64_t state = 0;
    if (orientToken >= 0) {
        notify_get_state(orientToken, &state);
    }
    if (!isInputUI && getpid() != (pid_t)(uint32_t)(state >> 8)) {
        return;
    }
    if (debugToken < 0) {
        notify_register_check("com.zer0.gracesplit.kbdbg", &debugToken);
        if (debugToken < 0) {
            return;
        }
    }
    debugCount++;
    notify_set_state(debugToken, ((uint64_t)(uint32_t)getpid() << 32) | ((uint64_t)(uint32_t)debugCount << 16) | code);
}

static NSArray *allWindows(void) {
    SEL sel = @selector(allWindowsIncludingInternalWindows:onlyVisibleWindows:);
    if ([UIWindow respondsToSelector:sel]) {
        id windows = ((id (*)(id, SEL, BOOL, BOOL))objc_msgSend)([UIWindow class], sel, YES, NO);
        if ([windows isKindOfClass:[NSArray class]]) {
            return windows;
        }
    }
    NSMutableArray *result = [NSMutableArray array];
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            [result addObjectsFromArray:((UIWindowScene *)scene).windows];
        }
    }
    return result;
}

static id firstResponder(void) {
    UIWindow *keyWindow = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene isKindOfClass:[UIWindowScene class]]) {
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) {
                    keyWindow = window;
                }
            }
        }
    }
    SEL sel = @selector(firstResponder);
    id responder = nil;
    if ([keyWindow respondsToSelector:sel]) {
        responder = ((id (*)(id, SEL))objc_msgSend)(keyWindow, sel);
    }
    if (![responder isKindOfClass:[UIResponder class]]) {
        return nil;
    }
    return responder;
}

static CGFloat accessoryHeight(void) {
    UIView *accessory = [firstResponder() inputAccessoryView];
    if (!accessory) {
        return 0;
    }
    CGFloat height = accessory.bounds.size.height;
    if (height < 1) {
        height = accessory.intrinsicContentSize.height;
    }
    return height > 0 && height < 200 ? height : 0;
}

static void reportInputModeIndex(void) {
    CFTimeInterval now = CACurrentMediaTime();
    if (now - lastModeCheck < 0.6) {
        return;
    }
    lastModeCheck = now;
    id keyboards = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("AppleKeyboards"), kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    NSString *identifier = nil;
    @try {
        identifier = [[inputModeController() valueForKey:@"currentInputMode"] valueForKey:@"identifier"];
    } @catch (NSException *exception) {
        identifier = nil;
    }
    NSUInteger index = 0;
    if ([keyboards isKindOfClass:[NSArray class]] && [identifier isKindOfClass:[NSString class]]) {
        NSString *prefix = [identifier componentsSeparatedByString:@";"].firstObject;
        for (NSUInteger i = 1; i <= [keyboards count]; i++) {
            id item = keyboards[i - 1];
            NSString *name = [item isKindOfClass:[NSString class]] ? item : @"";
            if ([name isEqualToString:identifier] || [[name componentsSeparatedByString:@";"].firstObject isEqualToString:prefix]) {
                index = i & 0xff;
                break;
            }
        }
    }
    if (modeListToken < 0) {
        notify_register_check("com.zer0.gracesplit.kbmodelist", &modeListToken);
    }
    if (modeListToken >= 0) {
        notify_set_state(modeListToken, index | ((uint64_t)(uint32_t)getpid() << 8));
        notify_post("com.zer0.gracesplit.kbmodelist");
    }
}

static void reportKeyboardSize(CGFloat width, CGFloat height, CGFloat x) {
    if (!(height <= 0 || height >= 150)) {
        return;
    }
    if (width > 0) {
        reportedWidth = width;
        reportedX = x;
    }
    if (height > 0) {
        lastReportedHeight = height;
    }
    uint64_t state = (uint64_t)(llround(MAX(height, 0)) & 0xffff);
    state |= (uint64_t)(llround(MAX(width, 0)) & 0xffff) << 16;
    state |= (uint64_t)(llround(MAX(x, 0)) & 0xffff) << 32;
    if (compactLayoutActive()) {
        state |= 1ULL << 48;
    }
    if (compactLayoutActive() && typingActive) {
        state |= 1ULL << 49;
    }
    if (compactLayoutActive() && ((featureFlags() >> 4) & 1)) {
        state |= 1ULL << 51;
    }
    if (state == lastHeightState) {
        return;
    }
    lastHeightState = state;
    if (heightPidToken < 0) {
        NSString *name = [NSString stringWithFormat:@"com.zer0.gracesplit.kbheight.%d", getpid()];
        notify_register_check([name UTF8String], &heightPidToken);
        if (heightPidToken < 0) {
            return;
        }
    }
    notify_set_state(heightPidToken, state);
}

static void relayoutAssistant(void) {
    Class cls = objc_getClass("TUISystemInputAssistantView");
    for (UIWindow *window in allWindows()) {
        if (![NSStringFromClass([window class]) containsString:@"RemoteKeyboardWindow"]) {
            continue;
        }
        NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
        for (NSUInteger i = 0; i < stack.count && i < 300; i++) {
            UIView *view = stack[i];
            if (cls && [view isKindOfClass:cls]) {
                [view setNeedsLayout];
                [view layoutIfNeeded];
            } else {
                [stack addObjectsFromArray:view.subviews];
            }
        }
    }
    if (lastReportedHeight > 0) {
        reportKeyboardSize(reportedWidth, lastReportedHeight, reportedX);
    }
}

static void refreshHostViews(void) {
    Class cls = objc_getClass("UIInputSetHostView");
    if (!cls) {
        return;
    }
    for (UIWindow *window in allWindows()) {
        NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
        for (NSUInteger i = 0; i < stack.count; i++) {
            UIView *view = stack[i];
            if (object_getClass(view) == cls) {
                updateHostMask(view);
            } else {
                [stack addObjectsFromArray:view.subviews];
            }
        }
    }
}

static void updateHostMask(UIView *view) {
    if (object_getClass(view) != objc_getClass("UIInputSetHostView")) {
        return;
    }
    if (![NSStringFromClass([view.window class]) containsString:@"RemoteKeyboardWindow"]) {
        return;
    }
    hostView = view;
    CGFloat radius = cornerRadiusValue();
    CAShapeLayer *mask = (CAShapeLayer *)view.layer.mask;
    if (![mask.name isEqualToString:@"hxsKbRound"]) {
        mask = nil;
    }
    if (radius <= 0) {
        if (mask) {
            view.layer.mask = nil;
        }
        return;
    }
    CGFloat top = 0;
    for (UIView *subview in view.subviews) {
        if ([NSStringFromClass([subview class]) containsString:@"RemoteKeyboardPlaceholderView"] &&
            fabs(CGRectGetMinY(subview.frame) - CGRectGetMinY(view.bounds)) < 1) {
            CGFloat value = CGRectGetMaxY(subview.frame) - CGRectGetMinY(view.bounds);
            if (value > top) {
                top = value;
            }
        }
    }
    CGRect bounds = view.bounds;
    CGFloat height = bounds.size.height;
    if (view.window) {
        CGRect rect = [view convertRect:bounds toView:nil];
        CGFloat visible = view.window.bounds.size.height - CGRectGetMinY(rect);
        if (visible < height) {
            height = visible;
        }
    }
    CGFloat maskHeight = MAX(height - top, 0);
    if (!(maskHeight >= 40)) {
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!mask) {
        mask = [CAShapeLayer layer];
        mask.name = @"hxsKbRound";
    }
    mask.frame = view.layer.bounds;
    mask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(bounds.origin.x, top + bounds.origin.y, bounds.size.width, maskHeight) cornerRadius:radius].CGPath;
    if (view.layer.mask != mask) {
        view.layer.mask = mask;
    }
    if (view.layer.cornerRadius != 0) {
        view.layer.cornerRadius = 0;
    }
    [CATransaction commit];
}

static CGRect dockFrame(UIView *view) {
    CGFloat width = view.bounds.size.width;
    CGFloat height = view.bounds.size.height;
    CGSize screen = [UIScreen mainScreen].bounds.size;
    CGFloat narrow = MIN(width, screen.width);
    if (orientationMode() == 1 && width > narrow + 20 && !extensionInputMode()) {
        Class cls = objc_getClass("UIKeyboardImpl");
        id impl = nil;
        if ([cls respondsToSelector:@selector(activeInstance)]) {
            impl = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(activeInstance));
        }
        SEL sel = @selector(_layout);
        id layout = nil;
        if ([impl respondsToSelector:sel]) {
            layout = ((id (*)(id, SEL))objc_msgSend)(impl, sel);
        }
        if ([layout isKindOfClass:[UIView class]] && [layout window]) {
            CGRect rect = [layout convertRect:[layout bounds] toView:view];
            if (fabs(rect.size.width - narrow) < 30 && rect.origin.x >= 0 && CGRectGetMaxX(rect) <= width + 1) {
                cachedLayoutX = round(rect.origin.x);
            }
        }
        CGFloat x = cachedLayoutX >= 0 ? cachedLayoutX : round((width - narrow) * 0.5);
        return CGRectMake(x, 0, narrow, height);
    }
    return CGRectMake(0, 0, width, height);
}

static CGRect visibleFrame(UIView *view) {
    CGRect rect = [view convertRect:view.bounds toView:nil];
    CGFloat height;
    if (view.window) {
        height = view.window.bounds.size.height - CGRectGetMinY(rect);
    } else {
        height = view.bounds.size.height;
    }
    if (view.bounds.size.height < height) {
        height = view.bounds.size.height;
    }
    if (height < 40) {
        height = view.bounds.size.height;
    }
    return CGRectMake(0, 0, view.bounds.size.width, height);
}

static UIButton *dockButton(UIView *view, NSString *key) {
    SEL sel = NSSelectorFromString(key);
    id item = nil;
    if ([view respondsToSelector:sel]) {
        item = ((id (*)(id, SEL))objc_msgSend)(view, sel);
    }
    id button = nil;
    if ([item respondsToSelector:@selector(button)]) {
        button = ((id (*)(id, SEL))objc_msgSend)(item, @selector(button));
    }
    if (![button isKindOfClass:[UIButton class]]) {
        return nil;
    }
    return button;
}

static void updateDockButton(UIButton *button, NSString *imageName, BOOL enabled) {
    if (!button) {
        return;
    }
    UIImage *saved = objc_getAssociatedObject(button, &savedImageKey);
    if (!enabled) {
        if (saved) {
            [button setImage:saved forState:UIControlStateNormal];
            objc_setAssociatedObject(button, &savedImageKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!saved && [button imageForState:UIControlStateNormal]) {
        objc_setAssociatedObject(button, &savedImageKey, [button imageForState:UIControlStateNormal], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIImage *image = [UIImage systemImageNamed:imageName withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular]];
    if ([button imageForState:UIControlStateNormal] != image) {
        [button setImage:image forState:UIControlStateNormal];
    }
}

static UIImageView *symbolImageView(NSString *name) {
    UIImage *image = [UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular]];
    UIImageView *view = [[UIImageView alloc] initWithImage:image];
    view.contentMode = UIViewContentModeCenter;
    view.tintColor = [UIColor labelColor];
    view.userInteractionEnabled = NO;
    return view;
}

static UIView *findSubview(UIView *view, Class cls, int depth) {
    if ([view isKindOfClass:cls]) {
        return view;
    }
    if (depth < 13) {
        for (UIView *subview in view.subviews) {
            UIView *found = findSubview(subview, cls, depth + 1);
            if (found) {
                return found;
            }
        }
    }
    return nil;
}

static BOOL viewVisible(UIView *view) {
    return view && !view.isHidden && view.alpha > 0.01 && view.bounds.size.width > 1 && view.bounds.size.height > 1;
}

static BOOL viewObstructed(UIView *view, UIView *root, CGRect rect, NSArray *exclude) {
    for (UIView *subview in view.subviews) {
        if ([exclude containsObject:subview] || !viewVisible(subview)) {
            continue;
        }
        CGRect frame = [subview convertRect:subview.bounds toView:root];
        if (!CGRectIntersectsRect(CGRectInset(frame, 1, 1), rect)) {
            continue;
        }
        if (frame.size.width < root.bounds.size.width * 0.8) {
            return YES;
        }
        if (viewObstructed(subview, root, rect, exclude)) {
            return YES;
        }
    }
    return NO;
}

@implementation _Ge92f0d0e
- (void)noop:(id)sender {
}
@end

@implementation _G42208692
- (void)hold:(id)sender {
    if ((UIGestureRecognizerState)[sender state] == UIGestureRecognizerStateBegan) {
        reportInputModeIndex();
    }
}
@end

@implementation _G572efb99
- (void)fire:(NSNotification *)notification {
    id target = self.target;
    if (target && !noAvoidActive()) {
        ((void (*)(id, SEL, id))objc_msgSend)(target, self.sel, notification);
    }
}
@end

static void gsHandleKeyboardNotification(NSNotification *notification) {
    BOOL willHide = [notification.name isEqualToString:UIKeyboardWillHideNotification];
    CGRect endFrame = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    installResizerHook();
    if (!keyboardLog) {
        keyboardLog = [NSMutableArray array];
    }
    NSString *name = [notification.name stringByReplacingOccurrencesOfString:@"UIKeyboard" withString:@""];
    id info = [notification.name hasSuffix:@"WillShowNotification"] ? notification.userInfo : @"";
    [keyboardLog addObject:[NSString stringWithFormat:@"%.2f %@ end=%@ info=%@", CACurrentMediaTime(), name, NSStringFromCGRect(endFrame), info]];
    if (keyboardLog.count >= 41) {
        [keyboardLog removeObjectAtIndex:0];
    }
    BOOL willShow = [notification.name isEqualToString:UIKeyboardWillShowNotification];
    BOOL didShow = [notification.name isEqualToString:UIKeyboardDidShowNotification];
    if (willShow || didShow) {
        if (willShow) {
            typingActive = NO;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            relayoutAssistant();
        });
    }
    if (didShow && featureEnabled()) {
        if (didShowToken < 0) {
            notify_register_check("com.zer0.gracesplit.kbdidshow", &didShowToken);
        }
        if (didShowToken >= 0) {
            notify_set_state(didShowToken, (uint64_t)(uint32_t)getpid());
            notify_post("com.zer0.gracesplit.kbdidshow");
        }
    }
    if (willHide && featureEnabled()) {
        if (willHideToken < 0) {
            notify_register_check("com.zer0.gracesplit.kbwillhide", &willHideToken);
        }
        NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
        if (willHideToken >= 0) {
            notify_set_state(willHideToken, ((uint64_t)(uint32_t)getpid() << 16) | (uint64_t)(llround(duration * 1000) & 0xffff));
            notify_post("com.zer0.gracesplit.kbwillhide");
        }
    }
    if (!willShow) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, willHide ? 0 : 150000000), dispatch_get_main_queue(), ^{
            if (willHide) {
                reportedHeight = 0;
                if (heightToken < 0) {
                    notify_register_check("com.zer0.gracesplit.kbheight", &heightToken);
                }
                if (heightToken >= 0) {
                    notify_set_state(heightToken, (uint64_t)(uint32_t)getpid() << 20);
                    notify_post("com.zer0.gracesplit.kbheight");
                }
                return;
            }
            if (!featureEnabled()) {
                return;
            }
            CGFloat height = 0;
            if (endFrame.size.height >= 40) {
                height = MAX(endFrame.size.height - accessoryHeight(), 0);
            }
            reportedHeight = height;
            for (UIView *dock in [dockViews allObjects]) {
                if (dock.window && !dock.isHidden && dock.bounds.size.height > 100) {
                    [dock setNeedsLayout];
                    return;
                }
            }
            if (endFrame.size.height > 40) {
                reportKeyboardSize(endFrame.size.width, reportedHeight, endFrame.origin.x);
            }
        });
    } else if (featureEnabled()) {
        if (endFrame.size.height > 40) {
            CGFloat height = 0;
            if (endFrame.size.height >= 40) {
                height = MAX(endFrame.size.height - accessoryHeight(), 0);
            }
            reportedHeight = height;
            reportKeyboardSize(reportedWidth, height, reportedX);
        }
        if (willShowToken < 0) {
            notify_register_check("com.zer0.gracesplit.kbwillshow", &willShowToken);
        }
        NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
        if (willShowToken >= 0) {
            notify_set_state(willShowToken, ((uint64_t)(uint32_t)getpid() << 16) | (uint64_t)(llround(duration * 1000) & 0xffff));
            notify_post("com.zer0.gracesplit.kbwillshow");
        }
    }
}



static void updateCompactTimer(void) {
    CGFloat radius = cornerRadiusValue();
    if (radius > 0 && !compactTimer) {
        compactTimer = [NSTimer timerWithTimeInterval:0.15 repeats:YES block:^(NSTimer *timer) {
            if (cornerRadiusValue() <= 0) {
                return;
            }
            UIView *host = hostView;
            if (host.window && !host.isHidden) {
                BOOL dockVisible = NO;
                for (UIView *dock in dockViews) {
                    if (dock.window && dock.bounds.size.height > 100) {
                        dockVisible = YES;
                        break;
                    }
                }
                if (!dockVisible) {
                    CGRect rect = [host convertRect:host.bounds toView:nil];
                    CGFloat height = MIN(rect.size.height, host.window.bounds.size.height - CGRectGetMinY(rect));
                    CGFloat x = dockFrame(host).origin.x;
                    height -= accessoryHeight();
                    if (height > 0) {
                        reportKeyboardSize(rect.size.width, height, x + CGRectGetMinX(rect));
                    }
                }
            }
            id responder = firstResponder();
            BOOL marked = NO;
            NSInteger offset = -1;
            @try {
                if ([responder conformsToProtocol:@protocol(UITextInput)]) {
                    id<UITextInput> input = responder;
                    if (input.markedTextRange) {
                        marked = !input.markedTextRange.isEmpty;
                    }
                    if (input.selectedTextRange) {
                        offset = [input offsetFromPosition:input.beginningOfDocument toPosition:input.selectedTextRange.start];
                    }
                }
            } @catch (NSException *exception) {
                marked = NO;
                offset = -1;
            }
            BOOL typing = typingActive;
            if (responder == lastFirstResponder) {
                if (offset != lastTextOffset) {
                    lastTextOffset = offset;
                    typing = offset > 0 || marked;
                }
            } else {
                lastFirstResponder = responder;
                typing = NO;
                lastTextOffset = offset;
            }
            BOOL active = offset == 0 ? marked : (marked || typing);
            Class dictationClass = objc_getClass("UIDictationController");
            BOOL running = NO;
            if ([dictationClass respondsToSelector:@selector(isRunning)]) {
                running = ((BOOL (*)(id, SEL))objc_msgSend)(dictationClass, @selector(isRunning));
                active = !running && active;
            }
            if (typingActive != active || markedTextActive != marked || dictationRunning != running) {
                typingActive = active;
                markedTextActive = marked;
                dictationRunning = running;
                relayoutAssistant();
            }
        }];
        [[NSRunLoop mainRunLoop] addTimer:compactTimer forMode:NSRunLoopCommonModes];
    } else if (!(radius > 0) && compactTimer) {
        [compactTimer invalidate];
        compactTimer = nil;
    }
}

static void orientationChanged(void) {
    for (UIView *dock in [dockViews allObjects]) {
        [dock setNeedsLayout];
    }
    Class cls = objc_getClass("UIKeyboardImpl");
    id impl = nil;
    if ([cls respondsToSelector:@selector(activeInstance)]) {
        impl = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(activeInstance));
    }
    debugReport((impl ? 0x2100 : 0x2000) | orientationMode());
    if (impl) {
        for (NSString *name in @[@"updateLayout", @"updateLayoutToCurrentInterfaceOrientation"]) {
            SEL sel = NSSelectorFromString(name);
            if ([impl respondsToSelector:sel]) {
                ((void (*)(id, SEL))objc_msgSend)(impl, sel);
            }
        }
    }
}

static void keyboardAction(int token) {
    uint64_t state = 0;
    notify_get_state(token, &state);
    if ((pid_t)(uint32_t)(state >> 8) != getpid()) {
        return;
    }
    debugReport((state & 0xff) | ((dockViews.count != 0) << 4) | 0x4000);
    uint32_t action = (uint32_t)state & 0xff;
    @try {
        if (action == 1) {
            Class cls = objc_getClass("UIKeyboardImpl");
            id impl = nil;
            if ([cls respondsToSelector:@selector(activeInstance)]) {
                impl = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(activeInstance));
            }
            SEL sel = @selector(dismissKeyboard);
            @try {
                if ([impl respondsToSelector:sel]) {
                    ((void (*)(id, SEL))objc_msgSend)(impl, sel);
                }
            } @catch (NSException *exception) {
            }
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]]) {
                    for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                        [window endEditing:YES];
                    }
                }
            }
            return;
        }
        if (action == 3) {
            id shared = nil;
            @try {
                Class cls = objc_getClass("UIDictationController");
                BOOL running = NO;
                if ([cls respondsToSelector:@selector(isRunning)]) {
                    running = ((BOOL (*)(id, SEL))objc_msgSend)(cls, @selector(isRunning));
                }
                if ([cls respondsToSelector:@selector(sharedInstance)]) {
                    shared = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(sharedInstance));
                }
                if (!running) {
                    SEL reasonSel = @selector(specificReasonTypeMicButtonOnKeyboard);
                    SEL setReasonSel = @selector(setReasonType:);
                    if ([cls respondsToSelector:reasonSel] && [shared respondsToSelector:setReasonSel]) {
                        NSInteger reason = ((NSInteger (*)(id, SEL))objc_msgSend)(cls, reasonSel);
                        ((void (*)(id, SEL, NSInteger))objc_msgSend)(shared, setReasonSel, reason);
                    }
                    SEL switchSel = @selector(switchToDictationInputModeWithTouch:);
                    if ([shared respondsToSelector:switchSel]) {
                        ((void (*)(id, SEL, id))objc_msgSend)(shared, switchSel, nil);
                    } else {
                        id controller = inputModeController();
                        SEL sel = @selector(switchToDictationInputMode);
                        if ([controller respondsToSelector:sel]) {
                            ((void (*)(id, SEL))objc_msgSend)(controller, sel);
                        }
                    }
                } else {
                    SEL sel = @selector(stopDictation);
                    if ([shared respondsToSelector:sel]) {
                        ((void (*)(id, SEL))objc_msgSend)(shared, sel);
                    }
                }
            } @catch (NSException *exception) {
                shared = nil;
            }
            return;
        }
        if (action == 6) {
            reportInputModeIndex();
            return;
        }
        if (action == 7) {
            id responder = firstResponder();
            @try {
                if ([responder conformsToProtocol:@protocol(UITextInput)]) {
                    id<UITextInput> input = responder;
                    if (input.markedTextRange && !input.markedTextRange.isEmpty) {
                        [input setMarkedText:@"" selectedRange:NSMakeRange(0, 0)];
                        [input unmarkText];
                    }
                }
            } @catch (NSException *exception) {
            }
            typingActive = NO;
            markedTextActive = NO;
            relayoutAssistant();
            return;
        }
        if (action >= 0x10 && action <= 0x3f) {
            @try {
                NSUInteger index = action - 0x10;
                id controller = inputModeController();
                id keyboards = CFBridgingRelease(CFPreferencesCopyValue(CFSTR("AppleKeyboards"), kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
                if (![keyboards isKindOfClass:[NSArray class]]) {
                    keyboards = nil;
                }
                SEL modeSel = @selector(inputModeWithIdentifier:);
                SEL setSel = @selector(setCurrentInputMode:);
                id mode = nil;
                BOOL ok = NO;
                if (index < [keyboards count] && [controller respondsToSelector:modeSel]) {
                    mode = ((id (*)(id, SEL, id))objc_msgSend)(controller, modeSel, keyboards[index]);
                    if (mode) {
                        if ([controller respondsToSelector:setSel]) {
                            ((void (*)(id, SEL, id))objc_msgSend)(controller, setSel, mode);
                        }
                        ok = YES;
                    }
                }
                SEL preferenceSel = @selector(setCurrentInputModeInPreference:);
                if (ok && [controller respondsToSelector:preferenceSel]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(controller, preferenceSel, mode);
                }
                SEL updateSel = @selector(updateLastUsedInputMode:);
                if (ok && [controller respondsToSelector:updateSel]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(controller, updateSel, mode);
                }
            } @catch (NSException *exception) {
            }
            return;
        }
        if (action == 2) {
            Class cls = objc_getClass("UIInputSwitcherView");
            id switcher = nil;
            if ([cls respondsToSelector:@selector(sharedInstance)]) {
                switcher = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(sharedInstance));
            }
            SEL reloadSel = @selector(reloadInputModes);
            if ([switcher respondsToSelector:reloadSel]) {
                ((void (*)(id, SEL))objc_msgSend)(switcher, reloadSel);
            }
            SEL nextSel = @selector(selectNextInputMode);
            if ([switcher respondsToSelector:nextSel]) {
                ((void (*)(id, SEL))objc_msgSend)(switcher, nextSel);
            }
        }
    } @catch (NSException *exception) {
        debugReport(0x4f00);
    }
}

static BOOL isKeyboardNotificationName(NSString *name) {
    if (![name hasPrefix:@"UIKeyboard"]) {
        return NO;
    }
    if ([name hasSuffix:@"ShowNotification"]) {
        return YES;
    }
    return [name hasSuffix:@"ChangeFrameNotification"];
}

static BOOL isSystemImagePath(const char *path) {
    if (!path) {
        return YES;
    }
    return strstr(path, "/UIKitCore") || strstr(path, "/UIKit.framework") || strstr(path, "/TextInput") ||
           strstr(path, "/KeyboardServices") || strstr(path, "/UIKitServices") || strstr(path, "/BaseBoard") ||
           strstr(path, "/FrontBoardServices") || strstr(path, "gracesplit") || strstr(path, "hxs-split");
}

static void removeObserverProxies(id center, id observer, NSNotificationName name, id object) {
    if (!observer || !observerProxies) {
        return;
    }
    NSArray *proxies = (__bridge NSArray *)NSMapGet(observerProxies, (__bridge void *)observer);
    if (proxies.count && (!name || isKeyboardNotificationName(name))) {
        for (id proxy in [proxies copy]) {
            [center removeObserver:proxy name:name object:object];
        }
        if (!name) {
            NSMapRemove(observerProxies, (__bridge void *)observer);
        }
    }
}

/* 方法编码解析：只为了在挂钩前核对「参数个数 / 对象参数个数」，签名不符就不挂。 */

static const char *gsSkipQualifiers(const char *p) {
    while (*p == 'r' || *p == 'n' || *p == 'N' || *p == 'o' || *p == 'O' ||
           *p == 'R' || *p == 'V' || *p == 'A') {
        p++;
    }
    return p;
}

static const char *gsSkipEncodedType(const char *p) {
    p = gsSkipQualifiers(p);
    switch (*p) {
        case '\0':
            return p;
        case '@':
            p++;
            if (*p == '?') {
                p++;
            } else if (*p == '"') {
                p++;
                while (*p && *p != '"') {
                    p++;
                }
                if (*p) {
                    p++;
                }
            }
            return p;
        case '^':
            return gsSkipEncodedType(p + 1);
        case 'b':
            p++;
            while (*p >= '0' && *p <= '9') {
                p++;
            }
            return p;
        case '[': {
            p++;
            while (*p >= '0' && *p <= '9') {
                p++;
            }
            const char *inner = gsSkipEncodedType(p);
            return *inner == ']' ? inner + 1 : inner;
        }
        case '{':
        case '(': {
            char open = *p;
            char close = open == '{' ? '}' : ')';
            int depth = 0;
            do {
                if (*p == open) {
                    depth++;
                } else if (*p == close) {
                    depth--;
                }
                p++;
            } while (*p && depth > 0);
            return p;
        }
        default:
            return p + 1;
    }
}

static void gsSkipEncodedOffset(const char **pp) {
    const char *p = *pp;
    if (*p == '+' || *p == '-') {
        p++;
    }
    while (*p >= '0' && *p <= '9') {
        p++;
    }
    *pp = p;
}

/* extraArgs: self 和 _cmd 之后的参数个数；objectArgs: 其中 '@' 类型参数的个数 */
static BOOL gsMethodSignature(Method method, int extraArgs, int objectArgs) {
    if (!method) {
        return NO;
    }
    const char *encoding = method_getTypeEncoding(method);
    if (!encoding || !*encoding) {
        return NO;
    }
    const char *p = gsSkipEncodedType(encoding);
    gsSkipEncodedOffset(&p);
    int args = 0;
    int objects = 0;
    while (*p) {
        const char *before = p;
        const char *typeStart = gsSkipQualifiers(before);
        p = gsSkipEncodedType(before);
        gsSkipEncodedOffset(&p);
        args++;
        if (*typeStart == '@') {
            objects++;
        }
        if (p == before) {
            break;
        }
    }
    if (args < 2) {
        return NO;
    }
    args -= 2;
    objects -= 1;
    return args == extraArgs && objects == objectArgs;
}

static IMP gsInstallVerifiedHook(Class cls, SEL selector, BOOL classMethod,
                                 int extraArgs, int objectArgs, IMP replacement, IMP *original) {
    if (!cls || !selector || !replacement) {
        return NULL;
    }
    Class target = classMethod ? object_getClass((id)cls) : cls;
    Method method = class_getInstanceMethod(target, selector);
    if (!gsMethodSignature(method, extraArgs, objectArgs)) {
        return NULL;
    }
    IMP previous = method_setImplementation(method, replacement);
    if (original) {
        *original = previous;
    }
    return previous;
}

/* layoutSubviews 这类可能只是继承来的实现：核对编码后按需 addMethod，原实现记为 super 的 IMP */
static void gsInstallLayoutHook(Class cls, IMP replacement, IMP *original) {
    if (!cls || !replacement) {
        return;
    }
    SEL selector = @selector(layoutSubviews);
    Method own = class_getInstanceMethod(cls, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(cls), selector);
    if (own && own != inherited) {
        if (gsMethodSignature(own, 0, 0)) {
            *original = method_setImplementation(own, replacement);
        }
    } else if (inherited && gsMethodSignature(inherited, 0, 0)) {
        if (class_addMethod(cls, selector, replacement, method_getTypeEncoding(inherited))) {
            *original = method_getImplementation(inherited);
        }
    }
}

static void gsInstallHostTeardownHook(Class cls) {
    if (!cls) {
        return;
    }
    SEL selector = @selector(willMoveToWindow:);
    Method own = class_getInstanceMethod(cls, selector);
    Method inherited = class_getInstanceMethod(class_getSuperclass(cls), selector);
    if (own && own != inherited) {
        if (gsMethodSignature(own, 1, 1)) {
            origHostWillMoveToWindow = (void (*)(id, SEL, id))method_setImplementation(own, (IMP)hostWillMoveToWindowHook);
        }
    } else if (inherited && gsMethodSignature(inherited, 1, 1)) {
        if (class_addMethod(cls, selector, (IMP)hostWillMoveToWindowHook, method_getTypeEncoding(inherited))) {
            origHostWillMoveToWindow = (void (*)(id, SEL, id))method_getImplementation(inherited);
        }
    }
}

static void hostWillMoveToWindowHook(UIView *self, SEL _cmd, UIWindow *window) {
    if (origHostWillMoveToWindow) {
        origHostWillMoveToWindow(self, _cmd, window);
    } else {
        struct objc_super superInfo = {self, class_getSuperclass(objc_getClass("UIInputSetHostView"))};
        ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&superInfo, _cmd, window);
    }
    if (window) {
        return;
    }
    if (hostView == self) {
        hostView = nil;
    }
    /* 只在应用侧装过观察者时才整体回收：键盘宿主进程（InputUI/SpringBoard）里这里不能清 dock 状态与定时器 */
    if (keyboardObserversAllowed) {
        gsRemoveAllNotificationObservers();
    }
}

static void applyInsetsHook(id self, SEL _cmd, CGRect frame, CGFloat duration) {
    SEL sel = @selector(clearInsetsWithDuration:);
    if (noAvoidActive() && [self respondsToSelector:sel]) {
        ((void (*)(id, SEL, CGFloat))objc_msgSend)(self, sel, duration);
    } else {
        origApplyInsets(self, _cmd, frame, duration);
    }
}

static void installResizerHook(void) {
    if (resizerHookInstalled) {
        return;
    }
    Class cls = objc_getClass("ICScrollViewKeyboardResizer");
    if (!cls) {
        return;
    }
    resizerHookInstalled = YES;
    IMP previous = gsInstallVerifiedHook(cls, @selector(applyInsetsFromKeyboardFrame:duration:), NO, 2, 0, (IMP)applyInsetsHook, NULL);
    if (previous) {
        origApplyInsets = (void (*)(id, SEL, CGRect, CGFloat))previous;
    }
}

static void showSwitcherShouldAutoHideHook(id self, SEL _cmd, BOOL arg) {
    if (!featureEnabled() || cornerRadiusValue() <= 0) {
        origShowSwitcherShouldAutoHide(self, _cmd, arg);
        return;
    }
    reportInputModeIndex();
}

static void showAsPopupHook(id self, SEL _cmd, id key, id layout) {
    if (!featureEnabled() || cornerRadiusValue() <= 0) {
        origShowAsPopup(self, _cmd, key, layout);
        return;
    }
    reportInputModeIndex();
}

static void showSwitcherHUDHook(id self, SEL _cmd) {
    if (!featureEnabled() || cornerRadiusValue() <= 0) {
        origShowSwitcherHUD(self, _cmd);
        return;
    }
    reportInputModeIndex();
}

static BOOL shouldBeShownHook(id self, SEL _cmd, id delegate, id inputViews) {
    installAssistantHook();
    BOOL result = origShouldBeShown(self, _cmd, delegate, inputViews);
    shouldShowCount++;
    noAvoidActive();
    cornerRadiusValue();
    featureFlags();
    extensionInputMode();
    if (!result && (delegate || inputViews) &&
        (cornerRadiusValue() > 0 || noAvoidActive()) &&
        !extensionInputMode() && ((featureFlags() >> 1) & 1)) {
        result = YES;
    }
    return result;
}

static void hostLayoutSubviewsHook(UIView *self, SEL _cmd) {
    if (origHostLayoutSubviews) {
        origHostLayoutSubviews(self, _cmd);
    } else {
        struct objc_super superInfo = {self, class_getSuperclass(hostClass)};
        ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&superInfo, _cmd);
    }
    updateHostMask(self);
    gsEnsureKeyboardObservers();
    updateCompactTimer();
}

static NSInteger remapOrientation(NSInteger orientation) {
    BOOL landscape = orientation == 3 || orientation == 4;
    int mode = orientationMode();
    if (mode == 2 && !landscape) {
        return 3;
    }
    if (landscape && mode == 1) {
        return 1;
    }
    return orientation;
}

static id initWithScreenHook(id self, SEL _cmd, id screen, NSInteger orientation, BOOL allowFloating, BOOL ignoreRemoteKeyboard) {
    return origInitWithScreen(self, _cmd, screen, remapOrientation(orientation), allowFloating, ignoreRemoteKeyboard);
}

static BOOL showsGlobeAndDictationHook(id self, SEL _cmd) {
    if (!featureEnabled() || !((featureFlags() >> 4) & 1)) {
        return origShowsGlobeAndDictation(self, _cmd);
    }
    return NO;
}

static void addObserverHook(id self, SEL _cmd, id observer, SEL selector, NSNotificationName name, id object) {
    if (observer && name && isKeyboardNotificationName(name) &&
        self == [NSNotificationCenter defaultCenter] &&
        !isSystemImagePath(class_getImageName(object_getClass(observer)))) {
        _G572efb99 *proxy = [_G572efb99 new];
        proxy.target = observer;
        proxy.sel = selector;
        if (!observerProxies) {
            observerProxies = [[NSMapTable alloc] initWithKeyOptions:NSPointerFunctionsOpaqueMemory | NSPointerFunctionsOpaquePersonality valueOptions:NSPointerFunctionsStrongMemory capacity:16];
        }
        if (observerProxies.count > 63) {
            NSMutableArray *stale = [NSMutableArray array];
            NSMapEnumerator enumerator = NSEnumerateMapTable(observerProxies);
            void *key = NULL;
            void *value = NULL;
            while (NSNextMapEnumeratorPair(&enumerator, &key, &value)) {
                BOOL alive = NO;
                for (_G572efb99 *item in (__bridge NSArray *)value) {
                    if (item.target) {
                        alive = YES;
                        break;
                    }
                }
                if (!alive) {
                    [stale addObject:[NSValue valueWithPointer:key]];
                }
            }
            NSEndMapTableEnumeration(&enumerator);
            for (NSValue *item in stale) {
                NSMapRemove(observerProxies, [item pointerValue]);
            }
        }
        NSMutableArray *proxies = (__bridge NSMutableArray *)NSMapGet(observerProxies, (__bridge void *)observer);
        if (!proxies) {
            proxies = [NSMutableArray array];
            NSMapInsert(observerProxies, (__bridge void *)observer, (__bridge void *)proxies);
        }
        [proxies addObject:proxy];
        origAddObserver(self, _cmd, proxy, @selector(fire:), name, object);
        return;
    }
    origAddObserver(self, _cmd, observer, selector, name, object);
}

static id addObserverForNameHook(id self, SEL _cmd, NSNotificationName name, id object, NSOperationQueue *queue, void (^block)(NSNotification *)) {
    BOOL wrap = name && block && isKeyboardNotificationName(name) && self == [NSNotificationCenter defaultCenter];
    if (wrap) {
        void *invoke = ((void **)(__bridge void *)block)[2];
        Dl_info info;
        if (!invoke || !dladdr(invoke, &info) || isSystemImagePath(info.dli_fname)) {
            wrap = NO;
        }
    }
    if (!wrap) {
        return origAddObserverForName(self, _cmd, name, object, queue, block);
    }
    void (^copied)(NSNotification *) = [block copy];
    return origAddObserverForName(self, _cmd, name, object, queue, ^(NSNotification *notification) {
        if (!noAvoidActive()) {
            copied(notification);
        }
    });
}

static void removeObserverHook(id self, SEL _cmd, id observer) {
    removeObserverProxies(self, observer, nil, nil);
    origRemoveObserver(self, _cmd, observer);
}

static void removeObserverNameObjectHook(id self, SEL _cmd, id observer, NSNotificationName name, id object) {
    removeObserverProxies(self, observer, name, object);
    origRemoveObserverNameObject(self, _cmd, observer, name, object);
}

static CGFloat verticalOverlapSceneHook(id self, SEL _cmd, id view, id info) {
    CGFloat result = origVerticalOverlapScene(self, _cmd, view, info);
    return noAvoidActive() ? 0 : result;
}

static CGFloat verticalOverlapResponderHook(id self, SEL _cmd, id view, id info) {
    CGFloat result = origVerticalOverlapResponder(self, _cmd, view, info);
    return noAvoidActive() ? 0 : result;
}

static void setKeyplaneNameHook(id self, SEL _cmd, NSString *name) {
    origSetKeyplaneName(self, _cmd, name);
    BOOL micRight = featureEnabled() && ((featureFlags() >> 4) & 1);
    NSArray *keys = nil;
    BOOL changed = NO;
    @try {
        keys = [[self valueForKey:@"keyplane"] valueForKey:@"keys"];
        if (![keys isKindOfClass:[NSArray class]]) {
            return;
        }
        @try {
            for (id key in keys) {
                if (![[key valueForKey:@"name"] isEqual:@"Dictation-Key"]) {
                    continue;
                }
                CGRect dictationFrame = [[key valueForKey:@"frame"] CGRectValue];
                for (id other in keys) {
                    if (![[other valueForKey:@"name"] isEqual:@"Space-Key"]) {
                        continue;
                    }
                    CGRect spaceFrame = [[other valueForKey:@"frame"] CGRectValue];
                    if (fabs(CGRectGetMinY(spaceFrame) - CGRectGetMinY(dictationFrame)) > 1) {
                        continue;
                    }
                    if ((CGRectGetMinX(dictationFrame) < CGRectGetMaxX(spaceFrame) - 1) != micRight) {
                        continue;
                    }
                    CGFloat minX = MIN(CGRectGetMinX(dictationFrame), CGRectGetMinX(spaceFrame));
                    CGFloat dictationX = micRight ? minX + spaceFrame.size.width : minX;
                    CGFloat spaceX = micRight ? minX : minX + dictationFrame.size.width;
                    CGRect dictationPadded = [[key valueForKey:@"paddedFrame"] CGRectValue];
                    CGRect spacePadded = [[other valueForKey:@"paddedFrame"] CGRectValue];
                    CGFloat dictationOffset = dictationX - dictationFrame.origin.x;
                    [key setValue:[NSValue valueWithCGRect:CGRectOffset(dictationFrame, dictationOffset, 0)] forKey:@"frame"];
                    [key setValue:[NSValue valueWithCGRect:CGRectOffset(dictationPadded, dictationOffset, 0)] forKey:@"paddedFrame"];
                    CGFloat spaceOffset = spaceX - spaceFrame.origin.x;
                    [other setValue:[NSValue valueWithCGRect:CGRectOffset(spaceFrame, spaceOffset, 0)] forKey:@"frame"];
                    [other setValue:[NSValue valueWithCGRect:CGRectOffset(spacePadded, spaceOffset, 0)] forKey:@"paddedFrame"];
                    changed = YES;
                }
            }
        } @catch (NSException *exception) {
        }
        if (!changed) {
            return;
        }
        UIView *keyplaneView = [self valueForKey:@"currentKeyplaneView"];
        for (NSString *selectorName in @[@"purgeLayerContents"]) {
            SEL sel = NSSelectorFromString(selectorName);
            if ([keyplaneView respondsToSelector:sel]) {
                ((void (*)(id, SEL))objc_msgSend)(keyplaneView, sel);
            }
        }
        SEL updateSel = @selector(updateFrameForKey:);
        for (id key in [[self valueForKey:@"keyplane"] valueForKey:@"keys"]) {
            id keyName = [key valueForKey:@"name"];
            if (([keyName isEqual:@"Space-Key"] || [keyName isEqual:@"Dictation-Key"]) &&
                [keyplaneView respondsToSelector:updateSel]) {
                ((void (*)(id, SEL, id))objc_msgSend)(keyplaneView, updateSel, key);
            }
        }
        [keyplaneView setNeedsDisplay];
        [keyplaneView setNeedsLayout];
        SEL centroidsSel = @selector(updateKeyCentroids);
        if ([self respondsToSelector:centroidsSel]) {
            ((void (*)(id, SEL))objc_msgSend)(self, centroidsSel);
        }
    } @catch (NSException *exception) {
    }
}

static NSString *cacheKeyHook(id self, SEL _cmd) {
    NSString *result = origCacheKey(self, _cmd);
    if ([result isKindOfClass:[NSString class]] && featureEnabled() && ((featureFlags() >> 4) & 1)) {
        return [result stringByAppendingString:@"-hxsMicRight"];
    }
    return result;
}

static BOOL globeKeyDisplaysAsEmojiHook(id self, SEL _cmd) {
    NSString *identifier = nil;
    @try {
        identifier = [[inputModeController() valueForKey:@"currentInputMode"] valueForKey:@"identifier"];
    } @catch (NSException *exception) {
        identifier = nil;
    }
    if (![identifier hasPrefix:@"emoji"] && featureEnabled() &&
        ((featureFlags() >> 4) & 1) && ((featureFlags() >> 1) & 1)) {
        return YES;
    }
    return origGlobeKeyDisplaysAsEmoji(self, _cmd);
}

static UIEdgeInsets deviceSpecificPaddingHook(id self, SEL _cmd, NSInteger orientation, id inputMode) {
    UIEdgeInsets insets = origDeviceSpecificPadding(self, _cmd, remapOrientation(orientation), inputMode);
    if (featureEnabled()) {
        CGFloat percent = MIN((featureFlags() >> 8) & 0xff, 100) / 100.0;
        insets.bottom *= percent;
        insets.left = 0;
        insets.right = 0;
    }
    return insets;
}

static void dockLayoutSubviewsHook(UIView *self, SEL _cmd) {
    origDockLayoutSubviews(self, _cmd);
    if (!dockViews) {
        dockViews = [NSHashTable weakObjectsHashTable];
    }
    [dockViews addObject:self];
    BOOL enabled = featureEnabled();
    updateDockButton(dockButton(self, @"leftDockItem"), @"globe", enabled);
    UIButton *left = dockButton(self, @"leftDockItem");
    if (left) {
        UILongPressGestureRecognizer *hold = objc_getAssociatedObject(left, &holdGestureKey);
        if (!hold && enabled) {
            if (!holdTarget) {
                holdTarget = [_G42208692 new];
            }
            hold = [[UILongPressGestureRecognizer alloc] initWithTarget:holdTarget action:@selector(hold:)];
            hold.minimumPressDuration = 0.35;
            hold.cancelsTouchesInView = YES;
            [left addGestureRecognizer:hold];
            objc_setAssociatedObject(left, &holdGestureKey, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        hold.enabled = enabled;
    }
    updateDockButton(dockButton(self, @"rightDockItem"), @"chevron.down", enabled);
    BOOL hideRight = NO;
    BOOL hideLeft = NO;
    if (enabled) {
        if (compactLayoutActive()) {
            hideRight = YES;
            hideLeft = YES;
        } else if (MIN((featureFlags() >> 8) & 0xff, 100) / 100.0 < 0.4) {
            hideRight = YES;
            hideLeft = YES;
        } else if (cornerRadiusValue() > 0 && extensionInputMode()) {
            hideLeft = (featureFlags() >> 2) & 1;
        }
    }
    dockButton(self, @"leftDockItem").hidden = hideLeft;
    dockButton(self, @"rightDockItem").hidden = hideRight;
    CGRect frame = dockFrame(self);
    if (enabled && frame.size.width < 600) {
        UIButton *leftButton = dockButton(self, @"leftDockItem");
        UIButton *rightButton = dockButton(self, @"rightDockItem");
        if (leftButton) {
            leftButton.center = CGPointMake(round(frame.origin.x + 0.105 * frame.size.width), round(self.bounds.size.height - 22));
        }
        if (rightButton) {
            rightButton.center = CGPointMake(round(frame.origin.x + 0.89 * frame.size.width), round(self.bounds.size.height - 22));
        }
    }
    if (enabled && self.window && self.bounds.size.height > 100) {
        CGRect rect = [self convertRect:self.bounds toView:nil];
        CGFloat height = 0;
        UIView *ancestor = self.superview;
        while (ancestor) {
            if ([NSStringFromClass([ancestor class]) containsString:@"InputSetHostView"]) {
                CGRect hostRect = [ancestor convertRect:ancestor.bounds toView:nil];
                height = MIN(hostRect.size.height, self.window.bounds.size.height - CGRectGetMinY(hostRect)) - accessoryHeight();
                break;
            }
            ancestor = ancestor.superview;
        }
        height = MAX(height, MAX(reportedHeight, visibleFrame(self).size.height));
        reportKeyboardSize(frame.size.width, height, frame.origin.x + CGRectGetMinX(rect));
    }
    [[self viewWithTag:23058] removeFromSuperview];
    UIView *pill = [self viewWithTag:23057];
    if (!enabled) {
        [pill removeFromSuperview];
        return;
    }
    if (!pill) {
        pill = [UIView new];
        pill.tag = 23057;
        pill.backgroundColor = [UIColor colorWithWhite:0 alpha:0.00392156862745098];
        UIView *bar = [UIView new];
        bar.bounds = CGRectMake(0, 0, 40, 5);
        bar.layer.cornerRadius = 2.5;
        bar.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return [UIColor colorWithWhite:traits.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.6 : 0.55 alpha:1];
        }];
        bar.userInteractionEnabled = NO;
        bar.tag = 1;
        [pill addSubview:bar];
        if (!noopTarget) {
            noopTarget = [_Ge92f0d0e new];
        }
        [pill addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:noopTarget action:@selector(noop:)]];
        [self addSubview:pill];
    }
    CGRect visible = visibleFrame(self);
    self.clipsToBounds = NO;
    pill.frame = CGRectMake(self.bounds.size.width * 0.5 - 50, CGRectGetMinY(visible), 100, 16);
    [pill viewWithTag:1].center = CGPointMake(50, 7);
    [pill viewWithTag:1].hidden = YES;
    [self bringSubviewToFront:pill];
}

static void dockItemTappedHook(id self, SEL _cmd, id item, id event) {
    if (item && featureEnabled() && dockButton(self, @"leftDockItem") == item) {
        reportInputModeIndex();
        return;
    }
    if (!item || !featureEnabled() || dockButton(self, @"rightDockItem") != item) {
        origDockItemTapped(self, _cmd, item, event);
        return;
    }
    SEL sel = @selector(didTapDismiss);
    if ([self respondsToSelector:sel]) {
        ((void (*)(id, SEL))objc_msgSend)(self, sel);
    } else {
        [[UIApplication sharedApplication] sendAction:@selector(resignFirstResponder) to:nil from:nil forEvent:nil];
    }
}

static void assistantLayoutSubviewsHook(UIView *self, SEL _cmd) {
    if (origAssistantLayoutSubviews) {
        origAssistantLayoutSubviews(self, _cmd);
    } else {
        struct objc_super superInfo = {self, class_getSuperclass(assistantClass)};
        ((void (*)(struct objc_super *, SEL))objc_msgSendSuper)(&superInfo, _cmd);
    }
    UIView *overlay = [self viewWithTag:23072];
    if (!compactLayoutActive() || self.bounds.size.height <= 20) {
        overlay.hidden = YES;
        if (lastReportedHeight > 0) {
            reportKeyboardSize(reportedWidth, lastReportedHeight, reportedX);
        }
        return;
    }
    if (!overlay) {
        overlay = [UIView new];
        overlay.tag = 23072;
        overlay.userInteractionEnabled = NO;
        UIImageView *globe = symbolImageView(@"globe");
        globe.tag = 1;
        [overlay addSubview:globe];
        UIImageView *mic = symbolImageView(@"mic");
        mic.tag = 2;
        [overlay addSubview:mic];
        UIImageView *chevron = symbolImageView(@"chevron.down");
        chevron.tag = 3;
        [overlay addSubview:chevron];
        UIImageView *close = symbolImageView(@"xmark");
        close.tag = 4;
        [overlay addSubview:close];
        [self addSubview:overlay];
    }
    overlay.hidden = NO;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    overlay.frame = CGRectMake(0, 0, width, height);
    [overlay viewWithTag:1].frame = CGRectMake(0, 0, 44, height);
    [overlay viewWithTag:2].frame = CGRectMake(width - 88, 0, 44, height);
    [overlay viewWithTag:3].frame = CGRectMake(width - 44, 0, 44, height);
    [overlay viewWithTag:4].frame = CGRectMake(width - 44, 0, 44, height);
    for (NSInteger tag = 1; tag < 4; tag++) {
        [overlay viewWithTag:tag].hidden = typingActive;
    }
    if ((featureFlags() >> 4) & 1) {
        [overlay viewWithTag:2].hidden = YES;
    }
    UIImageView *mic = (UIImageView *)[overlay viewWithTag:2];
    mic.image = [UIImage systemImageNamed:dictationRunning ? @"mic.fill" : @"mic" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightRegular]];
    mic.tintColor = dictationRunning ? [UIColor systemBlueColor] : [UIColor labelColor];
    [overlay viewWithTag:4].hidden = !typingActive;
    [self bringSubviewToFront:overlay];
    if (lastReportedHeight > 0) {
        reportKeyboardSize(reportedWidth, lastReportedHeight, reportedX);
    }
    NSMutableArray *stack = [NSMutableArray arrayWithArray:self.subviews];
    for (NSUInteger i = 0; i < stack.count && i < 200; i++) {
        UIView *view = stack[i];
        if (view == overlay) {
            continue;
        }
        if (![NSStringFromClass([view class]) containsString:@"AssistantPageView"]) {
            [stack addObjectsFromArray:view.subviews];
            continue;
        }
        view.hidden = !typingActive;
        CGRect converted = [view.superview convertRect:view.frame toView:self];
        CGRect target = CGRectMake(0, converted.origin.y, width - 44, converted.size.height);
        if (!CGRectEqualToRect(converted, target)) {
            view.frame = [self convertRect:target toView:view.superview];
        }
    }
}

static void installAssistantHook(void) {
    if (assistantHookInstalled) {
        return;
    }
    Class cls = objc_getClass("TUISystemInputAssistantView");
    if (!cls) {
        return;
    }
    assistantClass = cls;
    gsInstallLayoutHook(cls, (IMP)assistantLayoutSubviewsHook, (IMP *)&origAssistantLayoutSubviews);
    assistantHookInstalled = YES;
}

static void webViewResizeHook(id self, SEL _cmd, void (^updates)(void)) {
    if (!updates || !featureEnabled()) {
        origWebViewResize(self, _cmd, updates);
    } else {
        updates();
    }
}

typedef struct {
    char name[16];
} ClassNameBuffer;

static ClassNameBuffer toolbarButtonClassName(void) {
    ClassNameBuffer buffer = {"WBToolBarButton"};
    return buffer;
}

static void externalGlobeTimerFired(void) {
    Class mainClass = objc_getClass("WBMainInputView");
    UIView *mainView = nil;
    if (mainClass) {
        for (UIWindow *window in allWindows()) {
            mainView = findSubview(window, mainClass, 0);
            if (mainView) {
                break;
            }
        }
    }
    UIView *overlay = [mainView viewWithTag:23088];
    BOOL shown = NO;
    if (mainView && cornerRadiusValue() > 0 && ((featureFlags() >> 2) & 1)) {
        UIView *toolbar = nil;
        UIView *button = nil;
        for (UIView *subview in mainView.subviews) {
            if ([subview isKindOfClass:objc_getClass("WBTopBar")]) {
                toolbar = subview;
            } else if ([NSStringFromClass([subview class]) isEqualToString:@"WBButton"] &&
                       subview.frame.origin.x < 40 && subview.frame.origin.y < 40) {
                button = subview;
            }
        }
        if (toolbar) {
            UIView *candidate = findSubview(toolbar, objc_getClass("WBCandidateView"), 0);
            if (viewVisible(button) && !viewVisible(candidate)) {
                CGRect rect = CGRectMake(CGRectGetMaxX(button.frame) + 8, CGRectGetMinY(button.frame), button.frame.size.width, button.frame.size.height);
                NSMutableArray *exclude = [NSMutableArray arrayWithObject:button];
                if (overlay) {
                    [exclude addObject:overlay];
                }
                for (UIView *subview in mainView.subviews) {
                    if ([subview isKindOfClass:objc_getClass("WBKeyboardView")]) {
                        [exclude addObject:subview];
                    }
                }
                shown = !viewObstructed(mainView, mainView, rect, exclude);
                if (shown) {
                    if (!overlay) {
                        UIImage *image = [UIImage systemImageNamed:@"globe" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightLight]];
                        overlay = [[UIImageView alloc] initWithImage:image];
                        overlay.contentMode = UIViewContentModeCenter;
                        overlay.tintColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
                            return [UIColor colorWithWhite:traits.userInterfaceStyle == UIUserInterfaceStyleDark ? 0.72 : 0.47 alpha:1];
                        }];
                        overlay.tag = 23088;
                        overlay.userInteractionEnabled = NO;
                        overlay.layer.cornerRadius = rect.size.height * 0.5;
                        overlay.clipsToBounds = YES;
                        [mainView addSubview:overlay];
                    }
                    ClassNameBuffer name = toolbarButtonClassName();
                    UIView *toolbarButton = findSubview(toolbar, objc_getClass(name.name), 0);
                    overlay.backgroundColor = toolbarButton.backgroundColor;
                    overlay.frame = rect;
                    [mainView bringSubviewToFront:overlay];
                }
            }
        } else {
            viewVisible(button);
        }
    }
    overlay.hidden = !shown;
    if (externalGlobeShown != shown) {
        externalGlobeShown = shown;
        if (externalGlobeToken < 0) {
            notify_register_check("com.zer0.gracesplit.kbextglobe", &externalGlobeToken);
            if (externalGlobeToken < 0) {
                return;
            }
        }
        notify_set_state(externalGlobeToken, shown);
        notify_post("com.zer0.gracesplit.kbextglobe");
    }
}

static void cornersChanged(Class dockClass) {
    for (UIView *dock in [dockViews allObjects]) {
        [dock setNeedsLayout];
        [dock layoutIfNeeded];
    }
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
            while (stack.count) {
                UIView *view = stack.firstObject;
                [stack removeObjectAtIndex:0];
                if ([view isKindOfClass:dockClass]) {
                    [view setNeedsLayout];
                    [view layoutIfNeeded];
                } else {
                    [stack addObjectsFromArray:view.subviews];
                }
            }
        }
    }
}

static void compactChanged(Class dockClass) {
    refreshHostViews();
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            NSMutableArray *stack = [NSMutableArray arrayWithObject:window];
            while (stack.count) {
                UIView *view = stack.firstObject;
                [stack removeObjectAtIndex:0];
                if ([view isKindOfClass:dockClass]) {
                    [view setNeedsLayout];
                } else {
                    [stack addObjectsFromArray:view.subviews];
                }
            }
        }
    }
}

/* 进程门禁与通知观察者（token）管理 */

static BOOL gsIsServiceOrExtensionProcess(void) {
    NSBundle *bundle = [NSBundle mainBundle];
    if (!bundle) {
        return YES;
    }
    NSString *bundleID = bundle.bundleIdentifier;
    NSString *bundlePath = bundle.bundlePath;
    NSString *executableName = bundle.executablePath.lastPathComponent;
    if ([bundleID isKindOfClass:[NSString class]]) {
        if ([bundleID isEqualToString:@"com.apple.SafariViewService"]) {
            return YES;
        }
        if ([bundleID containsString:@"ViewService"]) {
            return YES;
        }
    }
    if ([executableName isKindOfClass:[NSString class]] && [executableName hasSuffix:@"Service"]) {
        return YES;
    }
    if ([bundlePath isKindOfClass:[NSString class]]) {
        if ([bundlePath containsString:@"/Extensions/"]) {
            return YES;
        }
        if ([bundlePath containsString:@"/XPCServices/"]) {
            return YES;
        }
        if ([bundlePath hasSuffix:@".xpc"]) {
            return YES;
        }
    }
    return NO;
}

static void gsAddKeyboardNotificationObserver(NSNotificationName name) {
    if (!name) {
        return;
    }
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    id token = [center addObserverForName:name object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification) {
        gsHandleKeyboardNotification(notification);
    }];
    if (!token) {
        return;
    }
    if (!observerTokens) {
        observerTokens = [NSMutableArray array];
    }
    [observerTokens addObject:token];
}

static void gsAddInputModeNotificationObserver(void) {
    if (inputModeObserverToken) {
        return;
    }
    inputModeObserverToken = [[NSNotificationCenter defaultCenter] addObserverForName:UITextInputCurrentInputModeDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification) {
        typingActive = NO;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 200000000), dispatch_get_main_queue(), ^{
            /* hostView 是 __weak 静态量，延迟执行时宿主视图可能已经销毁 */
            UIView *host = hostView;
            if (!host || !host.window) {
                return;
            }
            relayoutAssistant();
        });
    }];
}

static void gsRemoveAllNotificationObservers(void) {
    keyboardObserversActive = NO;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    if (observerTokens.count) {
        NSArray *tokens = [observerTokens copy];
        [observerTokens removeAllObjects];
        for (id token in tokens) {
            [center removeObserver:token];
        }
    }
    if (inputModeObserverToken) {
        [center removeObserver:inputModeObserverToken];
        inputModeObserverToken = nil;
    }
    if (compactTimer) {
        [compactTimer invalidate];
        compactTimer = nil;
    }
    [dockViews removeAllObjects];
    externalGlobeShown = NO;
}

static void gsEnsureKeyboardObservers(void) {
    if (!keyboardObserversAllowed || keyboardObserversActive) {
        return;
    }
    keyboardObserversActive = YES;
    NSArray *names = @[UIKeyboardWillShowNotification, UIKeyboardDidShowNotification,
                       UIKeyboardDidChangeFrameNotification, UIKeyboardWillHideNotification];
    for (NSNotificationName name in names) {
        gsAddKeyboardNotificationObserver(name);
    }
    gsAddInputModeNotificationObserver();
}

__attribute__((constructor)) static void gracesplitAppInit(void) {
    if (gsIsServiceOrExtensionProcess()) {
        return;
    }
    NSString *processName = [NSProcessInfo processInfo].processName;
    if (![processName isEqualToString:@"InputUI"] && ![processName isEqualToString:@"SpringBoard"]) {
        NSString *bundlePath = [NSBundle mainBundle].bundlePath;
        if (![bundlePath hasSuffix:@".app"]) {
            if (![bundlePath hasSuffix:@".appex"]) {
                return;
            }
            id extension = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSExtension"];
            id identifier = nil;
            if ([extension isKindOfClass:[NSDictionary class]]) {
                identifier = extension[@"NSExtensionPointIdentifier"];
            }
            if (![identifier isKindOfClass:[NSString class]] ||
                ![identifier isEqualToString:@"com.apple.keyboard-service"]) {
                return;
            }
        }
    }
    if (![processName isEqualToString:@"SpringBoard"]) {
        installAssistantHook();
        if (![processName isEqualToString:@"InputUI"]) {
            /* 输入法切换观察者统一由 token 机制安装（见 gsEnsureKeyboardObservers） */
            int token;
            notify_register_dispatch("com.zer0.gracesplit.kbradius", &token, dispatch_get_main_queue(), ^(int value) {
                updateCompactTimer();
            });
            notify_register_dispatch("com.zer0.gracesplit.compactkeyboard", &token, dispatch_get_main_queue(), ^(int value) {
                updateCompactTimer();
            });
            dispatch_async(dispatch_get_main_queue(), ^{
                updateCompactTimer();
            });
        }
        Class cls;
        cls = objc_getClass("UIInputSwitcher");
        gsInstallVerifiedHook(cls, @selector(showSwitcherShouldAutoHide:), NO, 1, 0, (IMP)showSwitcherShouldAutoHideHook, (IMP *)&origShowSwitcherShouldAutoHide);
        cls = objc_getClass("UIInputSwitcherView");
        gsInstallVerifiedHook(cls, @selector(showAsPopupForKey:inLayout:), NO, 2, 2, (IMP)showAsPopupHook, (IMP *)&origShowAsPopup);
        cls = objc_getClass("UIInputSwitcher");
        gsInstallVerifiedHook(cls, @selector(_showSwitcherViewAsHUD), NO, 0, 0, (IMP)showSwitcherHUDHook, (IMP *)&origShowSwitcherHUD);
        cls = objc_getClass("UISystemInputAssistantViewController");
        gsInstallVerifiedHook(cls, @selector(shouldBeShownForInputDelegate:inputViews:), NO, 2, 2, (IMP)shouldBeShownHook, (IMP *)&origShouldBeShown);
        isInputUI = [processName isEqualToString:@"InputUI"];
        hostClass = objc_getClass("UIInputSetHostView");
        if (hostClass) {
            gsInstallLayoutHook(hostClass, (IMP)hostLayoutSubviewsHook, (IMP *)&origHostLayoutSubviews);
            gsInstallHostTeardownHook(hostClass);
        }
        notify_register_dispatch("com.zer0.gracesplit.kbradius", &radiusToken, dispatch_get_main_queue(), ^(int value) {
            refreshHostViews();
            relayoutAssistant();
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500000000), dispatch_get_main_queue(), ^{
            refreshHostViews();
        });
        cls = objc_getClass("UIKBScreenTraits");
        gsInstallVerifiedHook(cls, @selector(initWithScreen:orientation:allowFloating:ignoreRemoteKeyboard:), NO, 4, 1, (IMP)initWithScreenHook, (IMP *)&origInitWithScreen);
        notify_register_dispatch("com.zer0.gracesplit.kborient", &orientToken, dispatch_get_main_queue(), ^(int value) {
            orientationChanged();
        });
        if (!isInputUI) {
            notify_register_dispatch("com.zer0.gracesplit.kbaction", &actionToken, dispatch_get_main_queue(), ^(int value) {
                keyboardAction(value);
            });
        }
        Class keyboardImplClass = objc_getClass("UIKeyboardImpl");
        gsInstallVerifiedHook(keyboardImplClass, @selector(showsGlobeAndDictationKeysExternally), YES, 0, 0, (IMP)showsGlobeAndDictationHook, (IMP *)&origShowsGlobeAndDictation);
        installResizerHook();
        cls = [NSNotificationCenter class];
        gsInstallVerifiedHook(cls, @selector(addObserver:selector:name:object:), NO, 4, 3, (IMP)addObserverHook, (IMP *)&origAddObserver);
        gsInstallVerifiedHook(cls, @selector(addObserverForName:object:queue:usingBlock:), NO, 4, 4, (IMP)addObserverForNameHook, (IMP *)&origAddObserverForName);
        gsInstallVerifiedHook(cls, @selector(removeObserver:), NO, 1, 1, (IMP)removeObserverHook, (IMP *)&origRemoveObserver);
        gsInstallVerifiedHook(cls, @selector(removeObserver:name:object:), NO, 3, 3, (IMP)removeObserverNameObjectHook, (IMP *)&origRemoveObserverNameObject);
        SEL overlapSel = @selector(verticalOverlapForView:usingKeyboardInfo:);
        Method sceneMethod = nil;
        cls = objc_getClass("UIKeyboardSceneDelegate");
        if (cls) {
            sceneMethod = class_getInstanceMethod(cls, overlapSel);
            gsInstallVerifiedHook(cls, overlapSel, NO, 2, 2, (IMP)verticalOverlapSceneHook, (IMP *)&origVerticalOverlapScene);
        }
        cls = objc_getClass("UIInputResponderController");
        if (cls && class_getInstanceMethod(cls, overlapSel) != sceneMethod) {
            gsInstallVerifiedHook(cls, overlapSel, NO, 2, 2, (IMP)verticalOverlapResponderHook, (IMP *)&origVerticalOverlapResponder);
        }
        Class layoutStarClass = objc_getClass("UIKeyboardLayoutStar");
        gsInstallVerifiedHook(layoutStarClass, @selector(setKeyplaneName:), NO, 1, 1, (IMP)setKeyplaneNameHook, (IMP *)&origSetKeyplaneName);
        cls = objc_getClass("UIKBKeyplaneView");
        gsInstallVerifiedHook(cls, @selector(cacheKey), NO, 0, 0, (IMP)cacheKeyHook, (IMP *)&origCacheKey);
        gsInstallVerifiedHook(layoutStarClass, @selector(globeKeyDisplaysAsEmojiKey), NO, 0, 0, (IMP)globeKeyDisplaysAsEmojiHook, (IMP *)&origGlobeKeyDisplaysAsEmoji);
        gsInstallVerifiedHook(keyboardImplClass, @selector(deviceSpecificPaddingForInterfaceOrientation:inputMode:), YES, 2, 1, (IMP)deviceSpecificPaddingHook, (IMP *)&origDeviceSpecificPadding);
        Class dockClass = objc_getClass("UIKeyboardDockView");
        if (dockClass) {
            gsInstallVerifiedHook(dockClass, @selector(layoutSubviews), NO, 0, 0, (IMP)dockLayoutSubviewsHook, (IMP *)&origDockLayoutSubviews);
            gsInstallVerifiedHook(dockClass, @selector(_dockItemButtonWasTapped:withEvent:), NO, 2, 2, (IMP)dockItemTappedHook, (IMP *)&origDockItemTapped);
        }
        notify_register_dispatch("com.zer0.gracesplit.kbcorners", &cornersToken, dispatch_get_main_queue(), ^(int value) {
            cornersChanged(dockClass);
        });
        notify_register_dispatch("com.zer0.gracesplit.compactkeyboard", &compactToken, dispatch_get_main_queue(), ^(int value) {
            compactChanged(dockClass);
        });
    }
    if ([[NSBundle mainBundle].bundlePath hasSuffix:@".appex"] && objc_getClass("WBMainInputView")) {
        externalTimer = [NSTimer timerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
            externalGlobeTimerFired();
        }];
        [[NSRunLoop mainRunLoop] addTimer:externalTimer forMode:NSRunLoopCommonModes];
    }
    if (![processName isEqualToString:@"InputUI"] &&
        ![processName isEqualToString:@"SpringBoard"] &&
        ![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
        Class cls = objc_getClass("WKWebView");
        gsInstallVerifiedHook(cls, @selector(_beginAnimatedResizeWithUpdates:), NO, 1, 1, (IMP)webViewResizeHook, (IMP *)&origWebViewResize);
        /* 键盘通知改用 block token：由 gsRemoveAllNotificationObservers 集中移除，不再依赖 selector 观察者对象 */
        keyboardObserversAllowed = YES;
        gsEnsureKeyboardObservers();
    }
}
