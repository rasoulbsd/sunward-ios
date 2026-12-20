//
//  StreamView.h
//  Moonlight
//
//  Created by Cameron Gutman on 10/19/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "ControllerSupport.h"
#import "OnScreenControls.h"
#import "StreamConfiguration.h"

@protocol UserInteractionDelegate <NSObject>

- (void) userInteractionBegan;
- (void) userInteractionEnded;

@end

#if TARGET_OS_TV
@interface StreamView : UIView <UITextFieldDelegate>
#else
@interface StreamView : UIView <UITextFieldDelegate, UIPointerInteractionDelegate>
#endif

- (void) setupStreamView:(ControllerSupport*)controllerSupport
     interactionDelegate:(id<UserInteractionDelegate>)interactionDelegate
                  config:(StreamConfiguration*)streamConfig;
- (void) showOnScreenControls;
- (OnScreenControlsLevel) getCurrentOscState;
- (CGSize) getVideoAreaSize;
// A point in this view, relative to the video and confined to it
- (CGPoint) adjustCoordinatesForVideoArea:(CGPoint)point;
- (void) toggleKeyboard;
// How the video fits our bounds (VIDEO_SCALING_*). Can change during a stream.
@property (nonatomic) int videoScalingMode;

#if !TARGET_OS_TV
// Trackpad or touchscreen mode, and the on-screen controller (OnScreenControlsLevel).
// Can change during a stream.
- (void) setAbsoluteTouchMode:(BOOL)absoluteTouchMode onscreenControls:(NSInteger)onscreenControls;
#endif

#if !TARGET_OS_TV
- (void) updateCursorLocation:(CGPoint)location isMouse:(BOOL)isMouse;
#endif

@end
