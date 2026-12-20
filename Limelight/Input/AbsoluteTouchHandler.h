//
//  AbsoluteTouchHandler.h
//  Moonlight
//
//  Created by Cameron Gutman on 11/1/20.
//  Copyright © 2020 Moonlight Game Streaming Project. All rights reserved.
//

#import "StreamView.h"

NS_ASSUME_NONNULL_BEGIN

// Touchscreen mode. One and two fingers are real touches on the host, so they tap, scroll
// and zoom there like on a Windows tablet. Three and four do what the settings say.
@interface AbsoluteTouchHandler : UIResponder

// One finger is the left mouse button instead and two fingers scroll, for apps that don't
// know touches. Hosts without touch support always work like this.
@property (class, nonatomic) BOOL actsAsMouse;

-(id)initWithView:(StreamView*)view;

@end

NS_ASSUME_NONNULL_END
