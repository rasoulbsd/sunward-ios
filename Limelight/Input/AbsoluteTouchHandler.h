//
//  AbsoluteTouchHandler.h
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "StreamView.h"

NS_ASSUME_NONNULL_BEGIN

// Touchscreen mode. Tap to click, scroll with one finger, zoom with two. Three and four
// do what the settings say.
@interface AbsoluteTouchHandler : UIResponder

// On: a finger is a real touch on the host, so it scrolls there like on a tablet.
// Off, or when the host has no touch support: it's the mouse with its left button down,
// and two fingers scroll.
@property (class, nonatomic) BOOL oneFingerScroll;

-(id)initWithView:(StreamView*)view;

@end

NS_ASSUME_NONNULL_END
