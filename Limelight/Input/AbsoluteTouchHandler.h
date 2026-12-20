//
//  AbsoluteTouchHandler.h
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "StreamView.h"

NS_ASSUME_NONNULL_BEGIN

// Touchscreen mode. One finger clicks and drags, two scroll and zoom, and three and four
// do what the settings say.
@interface AbsoluteTouchHandler : UIResponder

// Like a Windows tablet instead: one and two fingers are real touches on the host, so one
// finger scrolls there. Needs a host with touch support.
@property (class, nonatomic) BOOL oneFingerScroll;

-(id)initWithView:(StreamView*)view;

@end

NS_ASSUME_NONNULL_END
