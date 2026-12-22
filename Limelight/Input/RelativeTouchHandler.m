//
//  RelativeTouchHandler.m
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//
//  Trackpad mode: behaves like a laptop trackpad. One finger moves the pointer,
//  taps click, two fingers scroll (with momentum) or pinch to zoom, and
//  three/four-finger taps and swipes run actions chosen in settings.
//

#import "RelativeTouchHandler.h"

#include <Limelight.h>

static const int REFERENCE_WIDTH = 1280;
static const int REFERENCE_HEIGHT = 720;

// Windows virtual key codes
static const short VK_TAB_KEY = 0x09;
static const short VK_ESCAPE_KEY = 0x1B;
static const short VK_LEFT_KEY = 0x25;
static const short VK_RIGHT_KEY = 0x27;
static const short VK_C_KEY = 0x43;
static const short VK_D_KEY = 0x44;
static const short VK_S_KEY = 0x53;
static const short VK_V_KEY = 0x56;
static const short VK_Z_KEY = 0x5A;
static const short VK_LWIN_KEY = 0x5B;
static const short VK_LSHIFT_KEY = 0xA0;
static const short VK_LCONTROL_KEY = 0xA2;
static const short VK_LMENU_KEY = 0xA4;
static const short VK_VOLUME_DOWN_KEY = 0xAE;
static const short VK_VOLUME_UP_KEY = 0xAF;
static const short VK_MEDIA_PLAY_PAUSE_KEY = 0xB3;

static const CGFloat SWIPE_THRESHOLD = 50.0;
static const CGFloat PINCH_THRESHOLD = 24.0;
static const CGFloat SCROLL_THRESHOLD = 8.0;
static const NSTimeInterval TAP_DRAG_WINDOW = 0.22;
static const NSTimeInterval TAP_LIFT_WINDOW = 0.25;
static const NSTimeInterval TWO_FINGER_DOUBLE_TAP_WINDOW = 0.3;
static const CGFloat MAX_ZOOM = 6.0;

typedef NS_ENUM(NSInteger, TouchMode) {
    TouchModeNone = 0,
    TouchModePointer,
    TouchModeTwoFingerUndecided,
    TouchModeScroll,
    TouchModePinch,
    TouchModeMultiFinger,
    TouchModeThreeFingerDrag,
};

#pragma mark - Settings

static NSString* const kGestureKeyPrefix = @"ml.trackpad.gesture.";
static NSString* const kPinchModeKey = @"ml.trackpad.pinchMode";
static NSString* const kNaturalScrollingKey = @"ml.trackpad.naturalScrolling";
static NSString* const kInertialScrollingKey = @"ml.trackpad.inertialScrolling";
static NSString* const kHorizontalScrollingKey = @"ml.trackpad.horizontalScrolling";
static NSString* const kTapToDragKey = @"ml.trackpad.tapToDrag";
static NSString* const kThreeFingerDragKey = @"ml.trackpad.threeFingerDrag";
static NSString* const kPointerAccelerationKey = @"ml.trackpad.pointerAcceleration";
static NSString* const kGestureHapticsKey = @"ml.trackpad.gestureHaptics";
static NSString* const kOptionSwipeKey = @"ml.trackpad.optionSwipe";
static NSString* const kPointerSpeedKey = @"ml.trackpad.pointerSpeed";
static NSString* const kScrollSpeedKey = @"ml.trackpad.scrollSpeed";

@implementation MLTrackpadSettings

+ (MLTrackpadAction)defaultActionForGesture:(MLTrackpadGesture)gesture {
    switch (gesture) {
        case MLTrackpadGestureTwoFingerTap: return MLTrackpadActionRightClick;
        case MLTrackpadGestureThreeFingerTap: return MLTrackpadActionToggleKeyboard;
        case MLTrackpadGestureFourFingerTap: return MLTrackpadActionMiddleClick;
        case MLTrackpadGestureTwoFingerDoubleTap: return MLTrackpadActionResetZoom;
        // Like pages on a Mac: swiping right goes back
        case MLTrackpadGestureThreeFingerSwipeLeft: return MLTrackpadActionForward;
        case MLTrackpadGestureThreeFingerSwipeRight: return MLTrackpadActionBack;
        case MLTrackpadGestureThreeFingerSwipeUp: return MLTrackpadActionTaskView;
        case MLTrackpadGestureThreeFingerSwipeDown: return MLTrackpadActionShowDesktop;
        // Like Spaces on a Mac: swiping left reveals the desktop to the right
        case MLTrackpadGestureFourFingerSwipeLeft: return MLTrackpadActionNextDesktop;
        case MLTrackpadGestureFourFingerSwipeRight: return MLTrackpadActionPreviousDesktop;
        case MLTrackpadGestureFourFingerSwipeUp: return MLTrackpadActionTaskView;
        case MLTrackpadGestureFourFingerSwipeDown: return MLTrackpadActionShowDesktop;
        default: return MLTrackpadActionNone;
    }
}

+ (NSUserDefaults*)defaults {
    return [NSUserDefaults standardUserDefaults];
}

+ (BOOL)boolForKey:(NSString*)key defaultValue:(BOOL)defaultValue {
    id value = [[self defaults] objectForKey:key];
    return value != nil ? [value boolValue] : defaultValue;
}

+ (float)floatForKey:(NSString*)key defaultValue:(float)defaultValue {
    id value = [[self defaults] objectForKey:key];
    return value != nil ? [value floatValue] : defaultValue;
}

+ (MLTrackpadAction)actionForGesture:(MLTrackpadGesture)gesture {
    NSString* key = [kGestureKeyPrefix stringByAppendingFormat:@"%ld", (long)gesture];
    id value = [[self defaults] objectForKey:key];
    if (value == nil) {
        return [self defaultActionForGesture:gesture];
    }
    NSInteger action = [value integerValue];
    if (action < 0 || action >= MLTrackpadActionCount) {
        return MLTrackpadActionNone;
    }
    return (MLTrackpadAction)action;
}

+ (void)setAction:(MLTrackpadAction)action forGesture:(MLTrackpadGesture)gesture {
    NSString* key = [kGestureKeyPrefix stringByAppendingFormat:@"%ld", (long)gesture];
    [[self defaults] setInteger:action forKey:key];
}

+ (NSString*)nameForAction:(MLTrackpadAction)action {
    switch (action) {
        case MLTrackpadActionNone: return @"Nothing";
        case MLTrackpadActionLeftClick: return @"Left click";
        case MLTrackpadActionRightClick: return @"Right click";
        case MLTrackpadActionMiddleClick: return @"Middle click";
        case MLTrackpadActionToggleKeyboard: return @"Show/hide keyboard";
        case MLTrackpadActionPreviousDesktop: return @"Previous desktop";
        case MLTrackpadActionNextDesktop: return @"Next desktop";
        case MLTrackpadActionTaskView: return @"Task View (Mission Control)";
        case MLTrackpadActionShowDesktop: return @"Show desktop";
        case MLTrackpadActionSwitchApp: return @"Switch app (Alt+Tab)";
        case MLTrackpadActionBack: return @"Back";
        case MLTrackpadActionForward: return @"Forward";
        case MLTrackpadActionStartMenu: return @"Start menu";
        case MLTrackpadActionEscape: return @"Escape";
        case MLTrackpadActionCopy: return @"Copy";
        case MLTrackpadActionPaste: return @"Paste";
        case MLTrackpadActionUndo: return @"Undo";
        case MLTrackpadActionScreenshot: return @"Screenshot";
        case MLTrackpadActionVolumeUp: return @"Volume up";
        case MLTrackpadActionVolumeDown: return @"Volume down";
        case MLTrackpadActionPlayPause: return @"Play/pause";
        case MLTrackpadActionResetZoom: return @"Reset zoom";
        case MLTrackpadActionAppZoomIn: return @"Zoom in app (Ctrl+wheel)";
        case MLTrackpadActionAppZoomOut: return @"Zoom out app (Ctrl+wheel)";
        default: return @"Nothing";
    }
}

+ (NSString*)nameForGesture:(MLTrackpadGesture)gesture {
    switch (gesture) {
        case MLTrackpadGestureTwoFingerTap: return @"Tap with two fingers";
        case MLTrackpadGestureThreeFingerTap: return @"Tap with three fingers";
        case MLTrackpadGestureFourFingerTap: return @"Tap with four fingers";
        case MLTrackpadGestureTwoFingerDoubleTap: return @"Double-tap with two fingers";
        case MLTrackpadGestureThreeFingerSwipeLeft: return @"Swipe left";
        case MLTrackpadGestureThreeFingerSwipeRight: return @"Swipe right";
        case MLTrackpadGestureThreeFingerSwipeUp: return @"Swipe up";
        case MLTrackpadGestureThreeFingerSwipeDown: return @"Swipe down";
        case MLTrackpadGestureFourFingerSwipeLeft: return @"Swipe left";
        case MLTrackpadGestureFourFingerSwipeRight: return @"Swipe right";
        case MLTrackpadGestureFourFingerSwipeUp: return @"Swipe up";
        case MLTrackpadGestureFourFingerSwipeDown: return @"Swipe down";
        default: return @"";
    }
}

+ (NSString*)symbolForGesture:(MLTrackpadGesture)gesture {
    switch (gesture) {
        case MLTrackpadGestureTwoFingerTap: return @"hand.tap";
        case MLTrackpadGestureThreeFingerTap: return @"hand.tap.fill";
        case MLTrackpadGestureFourFingerTap: return @"hand.raised.fingers.spread";
        case MLTrackpadGestureTwoFingerDoubleTap: return @"plus.magnifyingglass";
        case MLTrackpadGestureThreeFingerSwipeLeft:
        case MLTrackpadGestureFourFingerSwipeLeft: return @"arrow.left";
        case MLTrackpadGestureThreeFingerSwipeRight:
        case MLTrackpadGestureFourFingerSwipeRight: return @"arrow.right";
        case MLTrackpadGestureThreeFingerSwipeUp:
        case MLTrackpadGestureFourFingerSwipeUp: return @"arrow.up";
        case MLTrackpadGestureThreeFingerSwipeDown:
        case MLTrackpadGestureFourFingerSwipeDown: return @"arrow.down";
        default: return @"hand.point.up";
    }
}

+ (void)sendAppZoom:(BOOL)zoomIn {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        LiSendKeyboardEvent(0x8000 | VK_LCONTROL_KEY, KEY_ACTION_DOWN, MODIFIER_CTRL);
        usleep(10 * 1000);
        LiSendHighResScrollEvent(zoomIn ? 120 : -120);
        usleep(10 * 1000);
        LiSendKeyboardEvent(0x8000 | VK_LCONTROL_KEY, KEY_ACTION_UP, 0);
    });
}

+ (MLTrackpadPinchMode)pinchMode {
    id value = [[self defaults] objectForKey:kPinchModeKey];
    NSInteger mode = value != nil ? [value integerValue] : MLTrackpadPinchZoomStream;
    if (mode < MLTrackpadPinchZoomStream || mode > MLTrackpadPinchOff) {
        mode = MLTrackpadPinchZoomStream;
    }
    return (MLTrackpadPinchMode)mode;
}

+ (void)setPinchMode:(MLTrackpadPinchMode)mode {
    [[self defaults] setInteger:mode forKey:kPinchModeKey];
}

+ (NSString*)nameForPinchMode:(MLTrackpadPinchMode)mode {
    switch (mode) {
        case MLTrackpadPinchZoomStream: return @"Zoom the picture";
        case MLTrackpadPinchZoomApp: return @"Zoom the PC app (Ctrl+wheel)";
        case MLTrackpadPinchOff: return @"Off";
    }
    return @"";
}

+ (BOOL)naturalScrolling { return [self boolForKey:kNaturalScrollingKey defaultValue:YES]; }
+ (void)setNaturalScrolling:(BOOL)value { [[self defaults] setBool:value forKey:kNaturalScrollingKey]; }
+ (BOOL)inertialScrolling { return [self boolForKey:kInertialScrollingKey defaultValue:YES]; }
+ (void)setInertialScrolling:(BOOL)value { [[self defaults] setBool:value forKey:kInertialScrollingKey]; }
+ (BOOL)horizontalScrolling { return [self boolForKey:kHorizontalScrollingKey defaultValue:YES]; }
+ (void)setHorizontalScrolling:(BOOL)value { [[self defaults] setBool:value forKey:kHorizontalScrollingKey]; }
+ (BOOL)tapToDrag { return [self boolForKey:kTapToDragKey defaultValue:NO]; }
+ (void)setTapToDrag:(BOOL)value { [[self defaults] setBool:value forKey:kTapToDragKey]; }
+ (BOOL)threeFingerDrag { return [self boolForKey:kThreeFingerDragKey defaultValue:NO]; }
+ (void)setThreeFingerDrag:(BOOL)value { [[self defaults] setBool:value forKey:kThreeFingerDragKey]; }
+ (BOOL)pointerAcceleration { return [self boolForKey:kPointerAccelerationKey defaultValue:YES]; }
+ (void)setPointerAcceleration:(BOOL)value { [[self defaults] setBool:value forKey:kPointerAccelerationKey]; }
+ (BOOL)gestureHaptics { return [self boolForKey:kGestureHapticsKey defaultValue:YES]; }
+ (void)setGestureHaptics:(BOOL)value { [[self defaults] setBool:value forKey:kGestureHapticsKey]; }
+ (BOOL)optionSwipe { return [self boolForKey:kOptionSwipeKey defaultValue:YES]; }
+ (void)setOptionSwipe:(BOOL)value { [[self defaults] setBool:value forKey:kOptionSwipeKey]; }
+ (float)pointerSpeed { return MAX(0.5f, MIN(3.0f, [self floatForKey:kPointerSpeedKey defaultValue:1.0f])); }
+ (void)setPointerSpeed:(float)value { [[self defaults] setFloat:value forKey:kPointerSpeedKey]; }
+ (float)scrollSpeed { return MAX(0.5f, MIN(3.0f, [self floatForKey:kScrollSpeedKey defaultValue:1.0f])); }
+ (void)setScrollSpeed:(float)value { [[self defaults] setFloat:value forKey:kScrollSpeedKey]; }

+ (void)resetToDefaults {
    NSUserDefaults* defaults = [self defaults];
    for (NSInteger gesture = 0; gesture < MLTrackpadGestureCount; gesture++) {
        [defaults removeObjectForKey:[kGestureKeyPrefix stringByAppendingFormat:@"%ld", (long)gesture]];
    }
    for (NSString* key in @[kPinchModeKey, kNaturalScrollingKey, kInertialScrollingKey, kHorizontalScrollingKey,
                            kTapToDragKey, kThreeFingerDragKey, kPointerAccelerationKey, kGestureHapticsKey, kOptionSwipeKey,
                            kPointerSpeedKey, kScrollSpeedKey, @"ml.keyboard.macShortcuts", @"ml.keyboard.commandControlSwapped",
                            @"ml.stream.menuButton", @"ml.stream.menuEdge", @"ml.stream.menuOffset", @"ml.stream.lockReminder"]) {
        [defaults removeObjectForKey:key];
    }
}

@end

#pragma mark - Handler

@implementation RelativeTouchHandler {
    CGPoint touchLocation, originalLocation;
    BOOL touchMoved;
    BOOL isDragging;
    NSTimer* dragTimer;
    NSUInteger peakTouchCount;
    NSTimeInterval tapLiftTime; // When only one finger of a tap was left, or 0
    TouchMode mode;

    // Pointer
    CGFloat pointerRemainderX, pointerRemainderY;
    NSTimeInterval lastMoveTimestamp;

    // Scrolling
    CGFloat scrollRemainderX, scrollRemainderY;
    CGFloat scrollVelocityX, scrollVelocityY; // high-res scroll units per second
    NSTimeInterval lastScrollTimestamp;
    NSTimer* momentumTimer;

    // Pinch
    CGFloat pinchStartDistance;
    CGFloat pinchStartScale;
    CGPoint pinchStartTranslation;
    CGPoint pinchStartCentroid;
    CGFloat appZoomStepDistance;
    BOOL ctrlHeldForPinch;

    // Multi-finger swipes
    CGPoint swipeStartCentroid;
    NSUInteger swipeTouchCount;
    BOOL swipeFired;

    // Tap to drag and two-finger double tap
    NSUInteger pendingTapGeneration;
    BOOL pendingTapClick;
    NSTimeInterval lastTapEndTime;
    CGPoint lastTapLocation;
    BOOL tapDragActive;
    BOOL pendingTwoFingerTap;
    NSTimeInterval lastTwoFingerTapTime;

#if TARGET_OS_TV
    UIGestureRecognizer* remotePressRecognizer;
    UIGestureRecognizer* remoteLongPressRecognizer;
#endif

    StreamView* view;
}

- (id)initWithView:(StreamView*)view {
    self = [self init];
    self->view = view;

#if TARGET_OS_TV
    remotePressRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(remoteButtonPressed:)];
    remotePressRecognizer.allowedPressTypes = @[@(UIPressTypeSelect)];

    remoteLongPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(remoteButtonLongPressed:)];
    remoteLongPressRecognizer.allowedPressTypes = @[@(UIPressTypeSelect)];

    [self->view addGestureRecognizer:remotePressRecognizer];
    [self->view addGestureRecognizer:remoteLongPressRecognizer];
#endif

    return self;
}

- (void)dealloc {
    [momentumTimer invalidate];
    [dragTimer invalidate];
}

#pragma mark Helpers

- (BOOL)isConfirmedMove:(CGPoint)currentPoint from:(CGPoint)originalPoint {
    // Movements of greater than 5 pixels are considered confirmed
    return hypotf(originalPoint.x - currentPoint.x, originalPoint.y - currentPoint.y) >= 5;
}

- (NSArray<UITouch*>*)activeTouches:(UIEvent*)event {
    NSMutableArray<UITouch*>* active = [NSMutableArray array];
    for (UITouch* touch in [event allTouches]) {
        if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) {
            [active addObject:touch];
        }
    }
    return active;
}

- (CGPoint)centroidOf:(NSArray<UITouch*>*)touches inView:(UIView*)target {
    CGFloat x = 0, y = 0;
    for (UITouch* touch in touches) {
        CGPoint p = [touch locationInView:target];
        x += p.x;
        y += p.y;
    }
    NSUInteger count = MAX(1, touches.count);
    return CGPointMake(x / count, y / count);
}

- (CGFloat)distanceBetween:(NSArray<UITouch*>*)touches inView:(UIView*)target {
    if (touches.count < 2) {
        return 0;
    }
    CGPoint a = [touches[0] locationInView:target];
    CGPoint b = [touches[1] locationInView:target];
    return hypot(a.x - b.x, a.y - b.y);
}

- (UIView*)zoomReferenceView {
    return view.superview ?: view;
}

- (BOOL)isZoomed {
    return view.transform.a > 1.01;
}

static short clampShort(CGFloat value) {
    return (short)MAX(-32767, MIN(32767, value));
}

- (void)haptic:(BOOL)strong {
#if !TARGET_OS_TV
    if (!MLTrackpadSettings.gestureHaptics) {
        return;
    }
    UIImpactFeedbackGenerator* generator = [[UIImpactFeedbackGenerator alloc] initWithStyle:strong ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight];
    [generator impactOccurred];
#endif
}

- (void)clickButton:(int)button count:(int)count {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        for (int i = 0; i < count; i++) {
            LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, button);
            // Wait 100 ms (50 ms for multi-clicks) to simulate a real button press
            usleep((count > 1 ? 50 : 100) * 1000);
            LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, button);
            if (i + 1 < count) {
                usleep(50 * 1000);
            }
        }
    });
}

// Presses the modifiers in order, taps the key, then releases in reverse
- (void)sendKey:(short)key withModifiers:(NSArray<NSNumber*>*)modifiers {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        char flags = 0;
        for (NSNumber* modifier in modifiers) {
            short vk = [modifier shortValue];
            flags |= [RelativeTouchHandler modifierFlagForKey:vk];
            LiSendKeyboardEvent(0x8000 | vk, KEY_ACTION_DOWN, flags);
            usleep(10 * 1000);
        }
        LiSendKeyboardEvent(0x8000 | key, KEY_ACTION_DOWN, flags);
        usleep(50 * 1000);
        LiSendKeyboardEvent(0x8000 | key, KEY_ACTION_UP, flags);
        for (NSNumber* modifier in [modifiers reverseObjectEnumerator]) {
            short vk = [modifier shortValue];
            usleep(10 * 1000);
            flags &= ~[RelativeTouchHandler modifierFlagForKey:vk];
            LiSendKeyboardEvent(0x8000 | vk, KEY_ACTION_UP, flags);
        }
    });
}

+ (char)modifierFlagForKey:(short)vk {
    switch (vk) {
        case VK_LSHIFT_KEY: return MODIFIER_SHIFT;
        case VK_LCONTROL_KEY: return MODIFIER_CTRL;
        case VK_LMENU_KEY: return MODIFIER_ALT;
        case VK_LWIN_KEY: return MODIFIER_META;
        default: return 0;
    }
}

- (void)sendAppZoom:(BOOL)zoomIn {
    [MLTrackpadSettings sendAppZoom:zoomIn];
}

- (void)setZoomScale:(CGFloat)scale translation:(CGPoint)translation animated:(BOOL)animated {
    CGSize size = view.bounds.size;
    scale = MAX(1.0, MIN(MAX_ZOOM, scale));
    CGFloat maxX = (scale - 1.0) * size.width / 2.0;
    CGFloat maxY = (scale - 1.0) * size.height / 2.0;
    translation.x = MAX(-maxX, MIN(maxX, translation.x));
    translation.y = MAX(-maxY, MIN(maxY, translation.y));
    CGAffineTransform transform = scale <= 1.0 ? CGAffineTransformIdentity : CGAffineTransformMake(scale, 0, 0, scale, translation.x, translation.y);
    if (animated) {
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self->view.transform = transform;
        } completion:nil];
    }
    else {
        view.transform = transform;
    }
}

- (void)zoomBy:(CGFloat)factor {
    CGAffineTransform transform = view.transform;
    CGFloat scale = MAX(1.0, MIN(MAX_ZOOM, transform.a * factor));
    // Keep what's in the middle of the screen there
    CGFloat change = scale / transform.a;
    [self setZoomScale:scale translation:CGPointMake(transform.tx * change, transform.ty * change) animated:NO];
}

- (CGPoint)panBy:(CGPoint)delta {
    CGAffineTransform before = view.transform;
    [self setZoomScale:before.a translation:CGPointMake(before.tx + delta.x, before.ty + delta.y) animated:NO];
    CGAffineTransform after = view.transform;
    return CGPointMake(delta.x - (after.tx - before.tx), delta.y - (after.ty - before.ty));
}

- (void)performAction:(MLTrackpadAction)action {
    if (action == MLTrackpadActionNone) {
        return;
    }
    Log(LOG_D, @"Trackpad action: %@", [MLTrackpadSettings nameForAction:action]);
    [self haptic:NO];

    switch (action) {
        case MLTrackpadActionNone:
        case MLTrackpadActionCount:
            break;
        case MLTrackpadActionLeftClick:
            [self clickButton:BUTTON_LEFT count:1];
            break;
        case MLTrackpadActionRightClick:
            [self clickButton:BUTTON_RIGHT count:1];
            break;
        case MLTrackpadActionMiddleClick:
            [self clickButton:BUTTON_MIDDLE count:1];
            break;
        case MLTrackpadActionToggleKeyboard: {
            StreamView* streamView = view;
            dispatch_async(dispatch_get_main_queue(), ^{
                [streamView toggleKeyboard];
            });
            break;
        }
        case MLTrackpadActionPreviousDesktop:
            [self sendKey:VK_LEFT_KEY withModifiers:@[@(VK_LCONTROL_KEY), @(VK_LWIN_KEY)]];
            break;
        case MLTrackpadActionNextDesktop:
            [self sendKey:VK_RIGHT_KEY withModifiers:@[@(VK_LCONTROL_KEY), @(VK_LWIN_KEY)]];
            break;
        case MLTrackpadActionTaskView:
            [self sendKey:VK_TAB_KEY withModifiers:@[@(VK_LWIN_KEY)]];
            break;
        case MLTrackpadActionShowDesktop:
            [self sendKey:VK_D_KEY withModifiers:@[@(VK_LWIN_KEY)]];
            break;
        case MLTrackpadActionSwitchApp:
            [self sendKey:VK_TAB_KEY withModifiers:@[@(VK_LMENU_KEY)]];
            break;
        case MLTrackpadActionBack:
            [self sendKey:VK_LEFT_KEY withModifiers:@[@(VK_LMENU_KEY)]];
            break;
        case MLTrackpadActionForward:
            [self sendKey:VK_RIGHT_KEY withModifiers:@[@(VK_LMENU_KEY)]];
            break;
        case MLTrackpadActionStartMenu:
            [self sendKey:VK_LWIN_KEY withModifiers:@[]];
            break;
        case MLTrackpadActionEscape:
            [self sendKey:VK_ESCAPE_KEY withModifiers:@[]];
            break;
        case MLTrackpadActionCopy:
            [self sendKey:VK_C_KEY withModifiers:@[@(VK_LCONTROL_KEY)]];
            break;
        case MLTrackpadActionPaste:
            [self sendKey:VK_V_KEY withModifiers:@[@(VK_LCONTROL_KEY)]];
            break;
        case MLTrackpadActionUndo:
            [self sendKey:VK_Z_KEY withModifiers:@[@(VK_LCONTROL_KEY)]];
            break;
        case MLTrackpadActionScreenshot:
            [self sendKey:VK_S_KEY withModifiers:@[@(VK_LWIN_KEY), @(VK_LSHIFT_KEY)]];
            break;
        case MLTrackpadActionVolumeUp:
            [self sendKey:VK_VOLUME_UP_KEY withModifiers:@[]];
            break;
        case MLTrackpadActionVolumeDown:
            [self sendKey:VK_VOLUME_DOWN_KEY withModifiers:@[]];
            break;
        case MLTrackpadActionPlayPause:
            [self sendKey:VK_MEDIA_PLAY_PAUSE_KEY withModifiers:@[]];
            break;
        case MLTrackpadActionResetZoom:
            [self setZoomScale:1.0 translation:CGPointZero animated:YES];
            break;
        case MLTrackpadActionAppZoomIn:
            [self sendAppZoom:YES];
            break;
        case MLTrackpadActionAppZoomOut:
            [self sendAppZoom:NO];
            break;
    }
}

- (void)performGesture:(MLTrackpadGesture)gesture {
    [self performAction:[MLTrackpadSettings actionForGesture:gesture]];
}

#pragma mark Momentum scrolling

- (void)stopMomentum {
    [momentumTimer invalidate];
    momentumTimer = nil;
}

- (void)startMomentum {
    [self stopMomentum];
    if (hypot(scrollVelocityX, scrollVelocityY) < 400) {
        return;
    }
    momentumTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 60.0
                                                     target:self
                                                   selector:@selector(momentumTick:)
                                                   userInfo:nil
                                                    repeats:YES];
}

- (void)momentumTick:(NSTimer*)timer {
    scrollVelocityX *= 0.94;
    scrollVelocityY *= 0.94;
    if (hypot(scrollVelocityX, scrollVelocityY) < 60) {
        [self stopMomentum];
        return;
    }
    [self sendScrollX:scrollVelocityX / 60.0 y:scrollVelocityY / 60.0];
}

// Amounts are in high-res scroll units, already oriented for the host
- (void)sendScrollX:(CGFloat)x y:(CGFloat)y {
    scrollRemainderX += x;
    scrollRemainderY += y;
    short amountY = clampShort(scrollRemainderY);
    short amountX = clampShort(scrollRemainderX);
    if (amountY != 0) {
        LiSendHighResScrollEvent(amountY);
        scrollRemainderY -= amountY;
    }
    if (amountX != 0 && MLTrackpadSettings.horizontalScrolling) {
        LiSendHighResHScrollEvent(amountX);
        scrollRemainderX -= amountX;
    }
    else if (!MLTrackpadSettings.horizontalScrolling) {
        scrollRemainderX = 0;
    }
}

#pragma mark Drag

- (void)onDragStart:(NSTimer*)timer {
    if (!touchMoved && !isDragging){
        isDragging = true;
        [self haptic:YES];
        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
    }
}

#pragma mark Touches

- (void)beginSequence {
    touchMoved = false;
    peakTouchCount = 0;
    mode = TouchModeNone;
    swipeFired = NO;
    pointerRemainderX = pointerRemainderY = 0;
    scrollRemainderX = scrollRemainderY = 0;
    scrollVelocityX = scrollVelocityY = 0;
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    [self stopMomentum];
    tapLiftTime = 0;

    NSArray<UITouch*>* active = [self activeTouches:event];
    NSUInteger count = active.count;
    BOOL newSequence = (count == [touches count]);

    if (newSequence) {
        [self beginSequence];
        peakTouchCount = count;
    }
    else {
        // An extra finger means this isn't a 1-finger tap or move anymore
        touchMoved = false;
        peakTouchCount = MAX(peakTouchCount, count);
    }

    if (count == 1) {
        UITouch *touch = active.firstObject;
        originalLocation = touchLocation = [touch locationInView:view];
        lastMoveTimestamp = touch.timestamp;
        mode = TouchModePointer;

        // Tap-and-a-half: a touch right after a tap holds the button down for a drag
        NSTimeInterval now = CACurrentMediaTime();
        if (MLTrackpadSettings.tapToDrag && pendingTapClick && now - lastTapEndTime < TAP_DRAG_WINDOW &&
            hypot(touchLocation.x - lastTapLocation.x, touchLocation.y - lastTapLocation.y) < 60) {
            pendingTapGeneration++;
            pendingTapClick = NO;
            tapDragActive = YES;
            isDragging = YES;
            LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
        }
        else if (!isDragging) {
            [dragTimer invalidate];
            dragTimer = [NSTimer scheduledTimerWithTimeInterval:0.650
                                                     target:self
                                                   selector:@selector(onDragStart:)
                                                   userInfo:nil
                                                    repeats:NO];
        }
    }
    else if (count == 2) {
        [dragTimer invalidate];
        dragTimer = nil;

        originalLocation = touchLocation = [self centroidOf:active inView:view];
        if (!isDragging) {
            mode = TouchModeTwoFingerUndecided;
        }
        UIView* reference = [self zoomReferenceView];
        pinchStartDistance = [self distanceBetween:active inView:reference];
        pinchStartCentroid = [self centroidOf:active inView:reference];
        pinchStartScale = view.transform.a;
        pinchStartTranslation = CGPointMake(view.transform.tx, view.transform.ty);
        appZoomStepDistance = pinchStartDistance;
    }
    else if (count >= 3) {
        [dragTimer invalidate];
        dragTimer = nil;

        CGPoint centroid = [self centroidOf:active inView:view];
        if (count == 3 && MLTrackpadSettings.threeFingerDrag && !isDragging) {
            mode = TouchModeThreeFingerDrag;
            originalLocation = touchLocation = centroid;
        }
        else if (mode != TouchModeThreeFingerDrag) {
            mode = TouchModeMultiFinger;
            originalLocation = centroid;
        }
        swipeStartCentroid = centroid;
        swipeTouchCount = count;
        touchLocation = centroid;
    }
}

- (void)movePointerTo:(CGPoint)currentLocation timestamp:(NSTimeInterval)timestamp {
    CGFloat dx = currentLocation.x - touchLocation.x;
    CGFloat dy = currentLocation.y - touchLocation.y;
    if (dx == 0 && dy == 0) {
        return;
    }

    CGFloat factor = MLTrackpadSettings.pointerSpeed;
    if (MLTrackpadSettings.pointerAcceleration) {
        NSTimeInterval dt = MAX(timestamp - lastMoveTimestamp, 1.0 / 240.0);
        CGFloat speed = hypot(dx, dy) / dt; // points per second
        factor *= MAX(0.6, MIN(2.6, 0.6 + speed / 700.0));
    }
    lastMoveTimestamp = timestamp;

    // The view's bounds don't change with zoom, so this already gives finer control when zoomed
    pointerRemainderX += dx * (REFERENCE_WIDTH / view.bounds.size.width) * factor;
    pointerRemainderY += dy * (REFERENCE_HEIGHT / view.bounds.size.height) * factor;
    short deltaX = clampShort(pointerRemainderX);
    short deltaY = clampShort(pointerRemainderY);
    if (deltaX != 0 || deltaY != 0) {
        LiSendMouseMoveEvent(deltaX, deltaY);
        pointerRemainderX -= deltaX;
        pointerRemainderY -= deltaY;
    }
    touchLocation = currentLocation;
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    NSArray<UITouch*>* active = [self activeTouches:event];
    NSUInteger count = active.count;

    if (count == 1 && (mode == TouchModePointer || mode == TouchModeNone || isDragging)) {
        UITouch *touch = active.firstObject;
        CGPoint currentLocation = [touch locationInView:view];
        [self movePointerTo:currentLocation timestamp:touch.timestamp];

        // If we've moved far enough to confirm this wasn't just human/machine error,
        // mark it as such.
        if ([self isConfirmedMove:touchLocation from:originalLocation]) {
            touchMoved = true;
        }
        // The finger left over from scrolling now moves the pointer
        if (momentumTimer != nil && hypot(touchLocation.x - originalLocation.x, touchLocation.y - originalLocation.y) > 20) {
            [self stopMomentum];
        }
    }
    else if (count == 2 && mode != TouchModeMultiFinger && mode != TouchModeThreeFingerDrag) {
        CGPoint centroid = [self centroidOf:active inView:view];
        UIView* reference = [self zoomReferenceView];
        CGFloat distance = [self distanceBetween:active inView:reference];

        if (isDragging) {
            // A second finger while dragging (like on a trackpad) keeps moving the pointer
            [self movePointerTo:centroid timestamp:active.firstObject.timestamp];
            return;
        }

        if (mode == TouchModeTwoFingerUndecided) {
            CGFloat pinchDelta = fabs(distance - pinchStartDistance);
            CGFloat moveDelta = hypot(centroid.x - originalLocation.x, centroid.y - originalLocation.y);
            MLTrackpadPinchMode pinchMode = MLTrackpadSettings.pinchMode;

            if (pinchMode != MLTrackpadPinchOff && pinchDelta > PINCH_THRESHOLD && pinchDelta > moveDelta * 1.2) {
                mode = TouchModePinch;
                touchMoved = true;
                // Restart from here so the zoom doesn't jump by the threshold
                pinchStartDistance = distance;
                pinchStartCentroid = [self centroidOf:active inView:reference];
                pinchStartScale = view.transform.a;
                pinchStartTranslation = CGPointMake(view.transform.tx, view.transform.ty);
                appZoomStepDistance = distance;
            }
            else if (moveDelta > SCROLL_THRESHOLD) {
                mode = TouchModeScroll;
                touchMoved = true;
                touchLocation = centroid;
                lastScrollTimestamp = active.firstObject.timestamp;
            }
            return;
        }

        if (mode == TouchModeScroll) {
            CGFloat dx = centroid.x - touchLocation.x;
            CGFloat dy = centroid.y - touchLocation.y;
            if (_pansWhenZoomed && [self isZoomed]) {
                CGFloat scale = view.transform.a;
                CGPoint rest = [self panBy:CGPointMake(dx * scale, dy * scale)];
                dx = rest.x / scale;
                dy = rest.y / scale;
                // The picture moved under the fingers
                centroid = [self centroidOf:active inView:view];
            }
            CGFloat speed = MLTrackpadSettings.scrollSpeed * 10.0;
            CGFloat direction = MLTrackpadSettings.naturalScrolling ? 1.0 : -1.0;
            // Natural: content follows the fingers. Wheel up is positive, wheel right is positive.
            CGFloat amountY = dy * speed * direction;
            CGFloat amountX = -dx * speed * direction;
            [self sendScrollX:amountX y:amountY];

            NSTimeInterval timestamp = active.firstObject.timestamp;
            NSTimeInterval dt = MAX(timestamp - lastScrollTimestamp, 1.0 / 240.0);
            scrollVelocityX = scrollVelocityX * 0.6 + (amountX / dt) * 0.4;
            scrollVelocityY = scrollVelocityY * 0.6 + (amountY / dt) * 0.4;
            lastScrollTimestamp = timestamp;
            touchLocation = centroid;
        }
        else if (mode == TouchModePinch && pinchStartDistance > 0) {
            if (MLTrackpadSettings.pinchMode == MLTrackpadPinchZoomApp) {
                CGFloat ratio = distance / MAX(1.0, appZoomStepDistance);
                if (ratio > 1.15 || ratio < 1.0 / 1.15) {
                    [self sendAppZoom:ratio > 1.0];
                    appZoomStepDistance = distance;
                }
            }
            else {
                // Keep the content under the starting centroid under the fingers
                CGPoint centroidRef = [self centroidOf:active inView:reference];
                CGPoint center = view.center;
                CGFloat scale = MAX(1.0, MIN(MAX_ZOOM, pinchStartScale * distance / pinchStartDistance));
                CGFloat qx = (pinchStartCentroid.x - center.x - pinchStartTranslation.x) / pinchStartScale;
                CGFloat qy = (pinchStartCentroid.y - center.y - pinchStartTranslation.y) / pinchStartScale;
                CGPoint translation = CGPointMake(centroidRef.x - center.x - scale * qx,
                                                  centroidRef.y - center.y - scale * qy);
                [self setZoomScale:scale translation:translation animated:NO];
            }
        }
    }
    else if (count >= 3) {
        CGPoint centroid = [self centroidOf:active inView:view];

        // Fingers joining or leaving move the centroid, so restart from here
        if (count != swipeTouchCount) {
            swipeTouchCount = count;
            swipeStartCentroid = centroid;
            touchLocation = centroid;
            return;
        }

        if (mode == TouchModeThreeFingerDrag) {
            if (!isDragging && [self isConfirmedMove:centroid from:originalLocation]) {
                isDragging = YES;
                touchMoved = true;
                LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
            }
            if (isDragging) {
                [self movePointerTo:centroid timestamp:active.firstObject.timestamp];
            }
            return;
        }

        CGFloat dx = centroid.x - swipeStartCentroid.x;
        CGFloat dy = centroid.y - swipeStartCentroid.y;
        if (hypot(dx, dy) > 10) {
            touchMoved = true;
        }
        if (!swipeFired && MAX(fabs(dx), fabs(dy)) > SWIPE_THRESHOLD) {
            swipeFired = YES;
            BOOL four = peakTouchCount >= 4;
            MLTrackpadGesture gesture;
            if (fabs(dx) > fabs(dy)) {
                if (dx < 0) {
                    gesture = four ? MLTrackpadGestureFourFingerSwipeLeft : MLTrackpadGestureThreeFingerSwipeLeft;
                }
                else {
                    gesture = four ? MLTrackpadGestureFourFingerSwipeRight : MLTrackpadGestureThreeFingerSwipeRight;
                }
            }
            else {
                if (dy < 0) {
                    gesture = four ? MLTrackpadGestureFourFingerSwipeUp : MLTrackpadGestureThreeFingerSwipeUp;
                }
                else {
                    gesture = four ? MLTrackpadGestureFourFingerSwipeDown : MLTrackpadGestureThreeFingerSwipeDown;
                }
            }
            [self performGesture:gesture];
        }
    }
}

- (void)releaseAppZoomModifier {
    if (ctrlHeldForPinch) {
        ctrlHeldForPinch = NO;
        LiSendKeyboardEvent(0x8000 | VK_LCONTROL_KEY, KEY_ACTION_UP, 0);
    }
}

- (void)handleTapWithCount:(NSUInteger)count {
    NSTimeInterval now = CACurrentMediaTime();
    if (count == 1) {
        if (MLTrackpadSettings.tapToDrag) {
            // Hold the click briefly so a following touch can turn it into a drag
            NSUInteger generation = ++pendingTapGeneration;
            pendingTapClick = YES;
            lastTapEndTime = now;
            lastTapLocation = touchLocation;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TAP_DRAG_WINDOW * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (self->pendingTapClick && self->pendingTapGeneration == generation) {
                    self->pendingTapClick = NO;
                    [self clickButton:BUTTON_LEFT count:1];
                }
            });
        }
        else {
            [self clickButton:BUTTON_LEFT count:1];
        }
    }
    else if (count == 2) {
        MLTrackpadAction doubleTapAction = [MLTrackpadSettings actionForGesture:MLTrackpadGestureTwoFingerDoubleTap];
        BOOL doubleTapMatters = doubleTapAction != MLTrackpadActionNone &&
            !(doubleTapAction == MLTrackpadActionResetZoom && ![self isZoomed]);

        if (pendingTwoFingerTap && now - lastTwoFingerTapTime < TWO_FINGER_DOUBLE_TAP_WINDOW) {
            pendingTwoFingerTap = NO;
            pendingTapGeneration++;
            [self performAction:doubleTapAction];
        }
        else if (doubleTapMatters) {
            // Wait to see if this becomes a double tap
            NSUInteger generation = ++pendingTapGeneration;
            pendingTwoFingerTap = YES;
            lastTwoFingerTapTime = now;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TWO_FINGER_DOUBLE_TAP_WINDOW * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (self->pendingTwoFingerTap && self->pendingTapGeneration == generation) {
                    self->pendingTwoFingerTap = NO;
                    [self performGesture:MLTrackpadGestureTwoFingerTap];
                }
            });
        }
        else {
            [self performGesture:MLTrackpadGestureTwoFingerTap];
        }
    }
    else if (count == 3) {
        [self performGesture:MLTrackpadGestureThreeFingerTap];
    }
    else if (count >= 4) {
        [self performGesture:MLTrackpadGestureFourFingerTap];
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [dragTimer invalidate];
    dragTimer = nil;

    NSUInteger remaining = [self activeTouches:event].count;
    // UIKit reports the ending touches as ended already; be defensive anyway
    for (UITouch* touch in touches) {
        if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled && remaining > 0) {
            remaining--;
        }
    }

    if (remaining == 0) {
        if (isDragging) {
            isDragging = false;
            LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
            if (tapDragActive && !touchMoved) {
                // Tap, tap without moving: that's a double click
                [self clickButton:BUTTON_LEFT count:1];
            }
        }
        else if (!touchMoved && mode != TouchModePinch &&
                 (tapLiftTime == 0 || CACurrentMediaTime() - tapLiftTime < TAP_LIFT_WINDOW)) {
            [self handleTapWithCount:peakTouchCount];
        }
        tapDragActive = NO;

        if (mode == TouchModeScroll && MLTrackpadSettings.inertialScrolling &&
            CACurrentMediaTime() - lastScrollTimestamp < 0.08) {
            [self startMomentum];
        }
        if (mode == TouchModePinch) {
            [self releaseAppZoomModifier];
        }
        mode = TouchModeNone;
    }
    else if (remaining == 1 && mode != TouchModeThreeFingerDrag) {
        // We're moving from 2+ touches to 1. Synchronize the current position
        // of the active finger so we don't jump unexpectedly on the next touchesMoved
        // callback when finger 1 switches on us.
        UITouch* remainingTouch = [self activeTouches:event].firstObject;
        if (remainingTouch != nil) {
            originalLocation = touchLocation = [remainingTouch locationInView:view];
            lastMoveTimestamp = remainingTouch.timestamp;
        }
        // Fingers rarely leave the screen at the very same moment
        if (mode == TouchModeScroll && MLTrackpadSettings.inertialScrolling &&
            CACurrentMediaTime() - lastScrollTimestamp < 0.08) {
            [self startMomentum];
        }
        if (mode == TouchModePinch) {
            [self releaseAppZoomModifier];
        }
        if (mode != TouchModeMultiFinger) {
            mode = TouchModePointer;
        }

        // It's still a tap if the last finger follows right away
        if (!touchMoved) {
            tapLiftTime = CACurrentMediaTime();
        }
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [dragTimer invalidate];
    dragTimer = nil;
    if (isDragging) {
        isDragging = false;
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    }
    [self releaseAppZoomModifier];
    tapDragActive = NO;
    mode = TouchModeNone;
    peakTouchCount = 0;
}

#if TARGET_OS_TV
- (void)remoteButtonPressed:(id)sender {
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        Log(LOG_D, @"Sending left mouse button press");

        // Mark this as touchMoved to avoid a duplicate press on touch up
        self->touchMoved = true;

        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);

        // Wait 100 ms to simulate a real button press
        usleep(100 * 1000);

        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    });
}
- (void)remoteButtonLongPressed:(id)sender {
    Log(LOG_D, @"Holding left mouse button");

    isDragging = true;
    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
}
#endif

@end
