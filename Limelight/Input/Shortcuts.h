//
//  Shortcuts.h
//  Moonlight
//
//  Every keyboard shortcut of a stream, and the keys the user gave them. They're saved on
//  this device only.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A key with the modifiers held, as they're labeled on the keyboard
@interface MLKeys : NSObject <NSCopying>
@property (nonatomic, readonly) UIKeyboardHIDUsage usage;
@property (nonatomic, readonly) UIKeyModifierFlags modifiers;
+ (instancetype)keysWithUsage:(UIKeyboardHIDUsage)usage modifiers:(UIKeyModifierFlags)modifiers;
// "⌃⌥⇧Z"
@property (nonatomic, readonly) NSString* label;
// "Control Option Shift Z", for VoiceOver
@property (nonatomic, readonly) NSString* spokenLabel;
// Whether they can be a shortcut: a key on its own has to stay usable for typing
@property (nonatomic, readonly) BOOL usable;
@end

@interface MLShortcut : NSObject
@property (nonatomic, readonly) NSString* identifier;
@property (nonatomic, readonly) NSString* title;
// More about it, or nil
@property (nonatomic, readonly, nullable) NSString* detail;
// Something Sunward does (an MLInputAction), or -1 when it's sent to the PC
@property (nonatomic, readonly) NSInteger action;
// What's sent to the PC: a Win32 key code with modifiers
@property (nonatomic, readonly) short key;
@property (nonatomic, readonly) BOOL ctrl, alt, shift, win;
// Can be turned off, but its keys can't change (like pressing Cmd on its own)
@property (nonatomic, readonly) BOOL fixed;

@property (nonatomic) BOOL on;
@property (nonatomic, copy) NSArray<MLKeys*>* keys;
@property (nonatomic, readonly) BOOL changed;
- (void)reset;
// All of its keys: "⌘⌥→  or  ⌘`"
@property (nonatomic, readonly) NSString* keysLabel;
@end

@interface MLShortcuts : NSObject

+ (NSArray<NSString*>*)groups;
+ (NSArray<MLShortcut*>*)shortcutsInGroup:(NSString*)group;
+ (nullable MLShortcut*)shortcutWithIdentifier:(NSString*)identifier;
+ (BOOL)isOn:(NSString*)identifier;
// The first keys of a shortcut that's on, or nil
+ (nullable NSString*)labelFor:(NSString*)identifier;

// The shortcut that's on for these keys. extraShift is set when Shift is held in addition
// to them, to select text while moving.
+ (nullable MLShortcut*)shortcutForUsage:(UIKeyboardHIDUsage)usage modifiers:(UIKeyModifierFlags)modifiers extraShift:(nullable BOOL*)extraShift;
// The shortcut that has exactly these keys, also when it's off
+ (nullable MLShortcut*)ownerOfKeys:(MLKeys*)keys;

+ (BOOL)changed;
+ (void)resetAll;

#if !TARGET_OS_TV
// What a key command for this key has as its input, or nil if there's no use for one
+ (nullable NSString*)inputForUsage:(UIKeyboardHIDUsage)usage;
+ (UIKeyboardHIDUsage)usageForInput:(NSString*)input;
#endif

@end

NS_ASSUME_NONNULL_END
