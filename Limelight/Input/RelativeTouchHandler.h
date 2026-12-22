//
//  RelativeTouchHandler.h
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "StreamView.h"

NS_ASSUME_NONNULL_BEGIN

// Actions that a trackpad gesture can trigger. Values are persisted, so only append.
typedef NS_ENUM(NSInteger, MLTrackpadAction) {
    MLTrackpadActionNone = 0,
    MLTrackpadActionLeftClick,
    MLTrackpadActionRightClick,
    MLTrackpadActionMiddleClick,
    MLTrackpadActionToggleKeyboard,
    MLTrackpadActionPreviousDesktop,
    MLTrackpadActionNextDesktop,
    MLTrackpadActionTaskView,
    MLTrackpadActionShowDesktop,
    MLTrackpadActionSwitchApp,
    MLTrackpadActionBack,
    MLTrackpadActionForward,
    MLTrackpadActionStartMenu,
    MLTrackpadActionEscape,
    MLTrackpadActionCopy,
    MLTrackpadActionPaste,
    MLTrackpadActionUndo,
    MLTrackpadActionScreenshot,
    MLTrackpadActionVolumeUp,
    MLTrackpadActionVolumeDown,
    MLTrackpadActionPlayPause,
    MLTrackpadActionResetZoom,
    MLTrackpadActionAppZoomIn,
    MLTrackpadActionAppZoomOut,
    MLTrackpadActionCount
};

// Gesture slots that can be assigned an action. Values are persisted, so only append.
typedef NS_ENUM(NSInteger, MLTrackpadGesture) {
    MLTrackpadGestureTwoFingerTap = 0,
    MLTrackpadGestureThreeFingerTap,
    MLTrackpadGestureFourFingerTap,
    MLTrackpadGestureTwoFingerDoubleTap,
    MLTrackpadGestureThreeFingerSwipeLeft,
    MLTrackpadGestureThreeFingerSwipeRight,
    MLTrackpadGestureThreeFingerSwipeUp,
    MLTrackpadGestureThreeFingerSwipeDown,
    MLTrackpadGestureFourFingerSwipeLeft,
    MLTrackpadGestureFourFingerSwipeRight,
    MLTrackpadGestureFourFingerSwipeUp,
    MLTrackpadGestureFourFingerSwipeDown,
    MLTrackpadGestureCount
};

typedef NS_ENUM(NSInteger, MLTrackpadPinchMode) {
    MLTrackpadPinchZoomStream = 0,  // Zoom the stream locally, like touchscreen mode
    MLTrackpadPinchZoomApp,         // Send Ctrl + scroll so the PC app zooms
    MLTrackpadPinchOff
};

// Trackpad preferences, stored in NSUserDefaults
@interface MLTrackpadSettings : NSObject

+ (MLTrackpadAction)actionForGesture:(MLTrackpadGesture)gesture;
+ (void)setAction:(MLTrackpadAction)action forGesture:(MLTrackpadGesture)gesture;
+ (NSString*)nameForAction:(MLTrackpadAction)action;
+ (NSString*)nameForGesture:(MLTrackpadGesture)gesture;
+ (NSString*)symbolForGesture:(MLTrackpadGesture)gesture;

// Zoom the app on the PC one step (Ctrl+wheel)
+ (void)sendAppZoom:(BOOL)zoomIn;
+ (MLTrackpadPinchMode)pinchMode;
+ (void)setPinchMode:(MLTrackpadPinchMode)mode;
+ (NSString*)nameForPinchMode:(MLTrackpadPinchMode)mode;

@property (class, nonatomic) BOOL naturalScrolling;
@property (class, nonatomic) BOOL inertialScrolling;
@property (class, nonatomic) BOOL horizontalScrolling;
@property (class, nonatomic) BOOL tapToDrag;          // Double-tap and hold to drag
@property (class, nonatomic) BOOL threeFingerDrag;    // Replaces 3-finger swipes
@property (class, nonatomic) BOOL pointerAcceleration;
@property (class, nonatomic) BOOL gestureHaptics;
@property (class, nonatomic) BOOL optionSwipe;        // Option + two fingers on a hardware trackpad
@property (class, nonatomic) float pointerSpeed;      // 0.5 - 3.0
@property (class, nonatomic) float scrollSpeed;       // 0.5 - 3.0

+ (void)resetToDefaults;

@end

@interface RelativeTouchHandler : UIResponder

-(id)initWithView:(StreamView*)view;
// Do what the settings say for a gesture
-(void)performGesture:(MLTrackpadGesture)gesture;
// Zoom the picture itself, and move it while it's zoomed. Returns the part of the
// movement that went past the picture's edge.
-(BOOL)isZoomed;
-(void)zoomBy:(CGFloat)factor;
-(CGPoint)panBy:(CGPoint)delta;
// Two fingers move a zoomed picture before they scroll the host
@property (nonatomic) BOOL pansWhenZoomed;
// For touchscreen mode, which hands over the touches once they're a gesture:
// forget the last gesture, and end its momentum
-(void)beginSequence;
-(void)stopMomentum;

@end

NS_ASSUME_NONNULL_END
