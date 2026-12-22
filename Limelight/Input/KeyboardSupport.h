//
//  KeyboardSupport.h
//  Moonlight
//
//  Created by Diego Waxemberg on 8/25/18.
//  Copyright © 2018 Moonlight Game Streaming Project. All rights reserved.
//

#import <Foundation/Foundation.h>
#import "Shortcuts.h"

@interface KeyboardSupport : NSObject

struct KeyEvent {
    u_short keycode;
    u_short modifierKeycode;
    u_char modifier;
};

+ (BOOL)sendKeyEventForPress:(UIPress*)press down:(BOOL)down;
+ (BOOL)sendKeyEvent:(UIKey*)key down:(BOOL)down;
+ (struct KeyEvent) translateKeyEvent:(unichar) inputChar withModifierFlags:(UIKeyModifierFlags)modifierFlags;

// Input capture: while captured (the default during a stream), the keyboard and
// mouse go to the host.
+ (BOOL)inputCaptured;
+ (void)setInputCaptured:(BOOL)captured;
// Fresh state for a new stream: captured, nothing held
+ (void)resetForNewStream;
+ (void)streamEnded;
// Whether a stream is running and has the keyboard
+ (BOOL)streamOwnsKeyboard;
+ (BOOL)streamRunning;
// Tap a key (Win32 VK code) with modifiers on the host
+ (void)tapKey:(short)vk ctrl:(BOOL)ctrl alt:(BOOL)alt shift:(BOOL)shift win:(BOOL)win;
// Release every key and mouse button this app holds down on the host
+ (void)releaseAllKeys;
// A click or scroll while Cmd is held: letting go of Cmd no longer opens the Start menu
+ (void)noteOtherInput;
// Let go of the held modifiers, so they don't mix with a shortcut sent by a gesture
+ (void)releaseModifiers;

// Mac shortcuts as Windows shortcuts (Cmd works as Ctrl, Cmd+Tab is Alt+Tab, ...)
@property (class, nonatomic) BOOL macShortcuts;

// iPadOS keeps Cmd+Tab and Cmd+Space to itself, but not Ctrl+Tab. If the user has
// swapped the two keys in the iPad's settings, this swaps them back for the host.
@property (class, nonatomic) BOOL commandControlSwapped;

#if !TARGET_OS_TV
// Key commands that claim system shortcuts (Cmd+Space, Cmd+Tab, ...) while captured
+ (NSArray<UIKeyCommand*>*)priorityKeyCommandsWithAction:(SEL)action;
+ (void)handleKeyCommand:(UIKeyCommand*)command;
// The key and modifiers as they're labeled, or nil for a modifier on its own
+ (MLKeys*)keysForKey:(UIKey*)key;
// Whether iPadOS or iOS acts on these keys itself, unless the device is locked to the app
+ (BOOL)deviceKeepsKeys:(MLKeys*)keys;
// Whether this is the Command or Control key, and which of the two iPadOS takes it for
+ (BOOL)isCommandOrControl:(UIKey*)key control:(BOOL*)control;
// Follow the keyboard connected now (again after another one connects)
+ (void)watchKeyboard;
#endif

@end

extern NSString* const MLInputCaptureChangedNotification;
extern NSString* const MLInputQuitRequestedNotification;
// The object is an NSNumber with an MLInputAction
extern NSString* const MLInputActionNotification;

typedef NS_ENUM(NSInteger, MLInputAction) {
    // What keyboard shortcuts do in the app (see Shortcuts)
    MLInputActionStatistics,
    MLInputActionTypeClipboard,
    MLInputActionTouchMode,
    MLInputActionLeave,
    MLInputActionPictureFit,
    MLInputActionResetZoom,
    MLInputActionSmallWindow,
    MLInputActionSettings,
    // These two have their own notifications
    MLInputActionCapture,
    MLInputActionQuit,
};
