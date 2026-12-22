//
//  AbsoluteTouchHandler.m
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "AbsoluteTouchHandler.h"
#import "RelativeTouchHandler.h"

#include <Limelight.h>

// How long the finger must be stationary to start a right click
#define LONG_PRESS_ACTIVATION_DELAY 0.650f

// How far the finger can move before it cancels a right click
#define LONG_PRESS_ACTIVATION_DELTA 0.01f

// How long the double tap deadzone stays in effect between touch up and touch down
#define DOUBLE_TAP_DEAD_ZONE_DELAY 0.250f

// How far the finger can move before it can override the double tap deadzone
#define DOUBLE_TAP_DEAD_ZONE_DELTA 0.025f

// How long to wait for a second finger before the first one presses the mouse button
#define PRESS_DELAY 0.080f

static NSString* const kOneFingerScrollKey = @"ml.touch.fingerScrolls";

@implementation AbsoluteTouchHandler {
    StreamView* view;
    
    // Recognizes the gestures with several fingers, as in trackpad mode
    RelativeTouchHandler* gestures;
    // The fingers on the screen are a gesture, until all of them are lifted
    BOOL inGesture;
    
    // Real touches: the IDs of the fingers that are down on the host
    BOOL realTouches;
    NSMapTable<UITouch*, NSNumber*>* touchIds;
    uint32_t nextTouchId;
    
    // Mouse: what the only finger is doing
    NSTimer* pressTimer;
    NSTimer* longPressTimer;
    BOOL leftDown, rightDown;
    CGPoint touchDownLocation;
    NSTimeInterval lastTouchUpTime;
    CGPoint lastTouchUpLocation;
}

+ (BOOL)oneFingerScroll {
    NSNumber* value = [[NSUserDefaults standardUserDefaults] objectForKey:kOneFingerScrollKey];
    return value == nil || [value boolValue];
}

+ (void)setOneFingerScroll:(BOOL)oneFingerScroll {
    [[NSUserDefaults standardUserDefaults] setBool:oneFingerScroll forKey:kOneFingerScrollKey];
}

- (id)initWithView:(StreamView*)view {
    self = [self init];
    self->view = view;
    gestures = [[RelativeTouchHandler alloc] initWithView:view];
    touchIds = [NSMapTable strongToStrongObjectsMapTable];
    return self;
}

- (void)dealloc {
    [pressTimer invalidate];
    [longPressTimer invalidate];
    if (touchIds.count > 0) {
        LiSendTouchEvent(LI_TOUCH_EVENT_CANCEL_ALL, 0, 0, 0, 0, 0, 0, LI_ROT_UNKNOWN);
    }
}

// Fingers on the screen, without a pencil or the pointer of a mouse
- (NSUInteger)fingersDown:(UIEvent*)event {
    NSUInteger count = 0;
    for (UITouch* touch in [event allTouches]) {
        if (touch.type == UITouchTypeDirect && touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) {
            count++;
        }
    }
    return count;
}

// How far apart two points are, as a part of the view's size
- (CGFloat)distanceFrom:(CGPoint)a to:(CGPoint)b {
    return hypot((a.x - b.x) / view.bounds.size.width, (a.y - b.y) / view.bounds.size.height);
}

#pragma mark Real touches

- (void)sendTouch:(UITouch*)touch type:(uint8_t)type {
    NSNumber* touchId = [touchIds objectForKey:touch];
    if (touchId == nil) {
        return;
    }
    CGPoint location = [view adjustCoordinatesForVideoArea:[touch locationInView:view]];
    CGSize size = [view getVideoAreaSize];
    LiSendTouchEvent(type, [touchId unsignedIntValue], location.x / size.width, location.y / size.height, 0, 0, 0, LI_ROT_UNKNOWN);
}

- (void)cancelRealTouches {
    for (UITouch* touch in touchIds) {
        [self sendTouch:touch type:LI_TOUCH_EVENT_CANCEL];
    }
    [touchIds removeAllObjects];
}

#pragma mark Mouse

- (void)stopTimers {
    [pressTimer invalidate];
    pressTimer = nil;
    [longPressTimer invalidate];
    longPressTimer = nil;
}

- (void)pressLeft {
    [pressTimer invalidate];
    pressTimer = nil;
    if (!leftDown && !rightDown) {
        leftDown = YES;
        LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_LEFT);
    }
}

- (void)releaseButtons {
    if (leftDown) {
        leftDown = NO;
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    }
    if (rightDown) {
        rightDown = NO;
        LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_RIGHT);
    }
}

- (void)onLongPress {
    // Raise the left click and start a right click
    [self releaseButtons];
    rightDown = YES;
    LiSendMouseButtonEvent(BUTTON_ACTION_PRESS, BUTTON_RIGHT);
}

- (void)mouseDown:(UITouch*)touch {
    CGPoint location = [touch locationInView:view];
    
    // Don't reposition for finger down events within the deadzone. This makes double-clicking easier.
    if (touch.timestamp - lastTouchUpTime > DOUBLE_TAP_DEAD_ZONE_DELAY ||
        [self distanceFrom:location to:lastTouchUpLocation] > DOUBLE_TAP_DEAD_ZONE_DELTA) {
        [view updateCursorLocation:location isMouse:NO];
    }
    touchDownLocation = location;
    
    [self stopTimers];
    __weak typeof(self) weakSelf = self;
    pressTimer = [NSTimer scheduledTimerWithTimeInterval:PRESS_DELAY repeats:NO block:^(NSTimer* timer) {
        [weakSelf pressLeft];
    }];
    longPressTimer = [NSTimer scheduledTimerWithTimeInterval:LONG_PRESS_ACTIVATION_DELAY repeats:NO block:^(NSTimer* timer) {
        [weakSelf onLongPress];
    }];
}

- (void)mouseMoved:(UITouch*)touch {
    CGPoint location = [touch locationInView:view];
    if (pressTimer != nil || longPressTimer.valid) {
        if ([self distanceFrom:location to:touchDownLocation] <= LONG_PRESS_ACTIVATION_DELTA) {
            if (pressTimer != nil) {
                return;
            }
        }
        else {
            // Moved too far since touch down: a drag that starts where the finger went down
            [self pressLeft];
            [self stopTimers];
        }
    }
    [view updateCursorLocation:location isMouse:NO];
}

- (void)mouseUp:(UITouch*)touch cancelled:(BOOL)cancelled {
    if (pressTimer != nil && !cancelled) {
        // A tap that was shorter than the delay
        [self pressLeft];
    }
    [self stopTimers];
    [self releaseButtons];
    
    // Remember this last touch for touch-down deadzoning
    lastTouchUpTime = touch.timestamp;
    lastTouchUpLocation = [touch locationInView:view];
}

#pragma mark Touches

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    NSUInteger count = [self fingersDown:event];
    if (count <= touches.count) {
        // The first fingers: nothing is left from before
        [self cancelRealTouches];
        inGesture = NO;
        [gestures stopMomentum];
        realTouches = [AbsoluteTouchHandler oneFingerScroll] && (LiGetHostFeatureFlags() & LI_FF_PEN_TOUCH_EVENTS) != 0;
    }
    
    // Two real fingers zoom the app on the host. When a pinch is for the picture here
    // instead, they're a gesture like three and four are.
    BOOL twoAreReal = realTouches && MLTrackpadSettings.pinchMode != MLTrackpadPinchZoomStream;
    if (!inGesture && count >= (twoAreReal ? 3 : 2)) {
        inGesture = YES;
        if (realTouches) {
            [self cancelRealTouches];
            // The wheel and clicks go to the pointer, which real touches don't move
            [view updateCursorLocation:[[touches anyObject] locationInView:view] isMouse:NO];
        }
        gestures.pansWhenZoomed = realTouches;
        [self stopTimers];
        [self releaseButtons];
        [gestures beginSequence];
    }
    
    if (inGesture) {
        [gestures touchesBegan:touches withEvent:event];
    }
    else if (realTouches) {
        for (UITouch* touch in touches) {
            if (touch.type == UITouchTypeDirect) {
                [touchIds setObject:@(nextTouchId++) forKey:touch];
                [self sendTouch:touch type:LI_TOUCH_EVENT_DOWN];
            }
        }
    }
    else {
        [self mouseDown:[touches anyObject]];
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    if (inGesture) {
        // The last finger of a gesture doesn't move the pointer
        if ([self fingersDown:event] > 1) {
            [gestures touchesMoved:touches withEvent:event];
        }
    }
    else if (realTouches) {
        for (UITouch* touch in touches) {
            [self sendTouch:touch type:LI_TOUCH_EVENT_MOVE];
        }
    }
    else {
        [self mouseMoved:[touches anyObject]];
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    if (inGesture) {
        [gestures touchesEnded:touches withEvent:event];
    }
    else if (realTouches) {
        for (UITouch* touch in touches) {
            [self sendTouch:touch type:LI_TOUCH_EVENT_UP];
            [touchIds removeObjectForKey:touch];
        }
    }
    else {
        [self mouseUp:[touches anyObject] cancelled:NO];
    }
    
    if ([self fingersDown:event] == 0) {
        inGesture = NO;
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    if (inGesture) {
        [gestures touchesCancelled:touches withEvent:event];
    }
    else if (realTouches) {
        for (UITouch* touch in touches) {
            [self sendTouch:touch type:LI_TOUCH_EVENT_CANCEL];
            [touchIds removeObjectForKey:touch];
        }
    }
    else {
        [self mouseUp:[touches anyObject] cancelled:YES];
    }
    
    if ([self fingersDown:event] == 0) {
        inGesture = NO;
    }
}

@end
