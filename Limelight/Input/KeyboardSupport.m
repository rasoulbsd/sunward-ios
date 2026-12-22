//
//  KeyboardSupport.m
//  Moonlight
//
//  Created by Diego Waxemberg on 8/25/18.
//  Copyright © 2018 Moonlight Game Streaming Project. All rights reserved.
//

#import "KeyboardSupport.h"
#include <Limelight.h>
#import <GameController/GameController.h>

NSString* const MLInputCaptureChangedNotification = @"MLInputCaptureChangedNotification";
NSString* const MLInputQuitRequestedNotification = @"MLInputQuitRequestedNotification";
NSString* const MLInputActionNotification = @"MLInputActionNotification";

static NSString* const kMacShortcutsKey = @"ml.keyboard.macShortcuts";
static NSString* const kSwappedKey = @"ml.keyboard.commandControlSwapped";

// Win32 virtual key codes used here. Shortcuts has those of the shortcuts.
enum {
    VK_ML_TAB = 0x09, VK_ML_SPACE = 0x20, VK_ML_S = 0x53, VK_ML_LWIN = 0x5B,
    VK_ML_LSHIFT = 0xA0, VK_ML_LCONTROL = 0xA2, VK_ML_LMENU = 0xA4,
    VK_ML_UNASSIGNED = 0xE8, // Does nothing in Windows
};

// A key tapped with modifiers on the host
typedef struct {
    short key;
    BOOL ctrl, alt, shift, win;
} MLCombo;

static BOOL sCaptured = YES;
static BOOL sStreaming = NO;

// What the held Cmd key is on the host: 0, Ctrl, or Alt while the Cmd+Tab switcher is open
static short sCmdHostKey = 0;
// Physical Shift/Alt/Ctrl keys forwarded to the host (their VK code, 0 when up)
static short sShiftVK = 0, sAltVK = 0, sCtrlVK = 0;
// VK codes this app holds down on the host
static NSMutableSet<NSNumber*>* sHostDown;
// Keys already sent as a complete tap, whose key-up must be swallowed
static NSMutableSet<NSNumber*>* sConsumed;
// Keys whose press arrived through pressesBegan (UIKeyboardHIDUsage)
static NSMutableSet<NSNumber*>* sPressDown;
// Keys whose press arrived through a key command first, and when
static NSMutableDictionary<NSNumber*, NSDate*>* sPulsed;
static NSMutableSet<NSNumber*>* sSwallowUp;
// When Cmd went down, until anything else is pressed with it
static NSDate* sCmdAloneSince;
// The same for Cmd and Shift together
static NSDate* sCmdShiftSince;
// The same for Globe, which is Escape on its own
static NSDate* sGlobeAloneSince;
// When each key last went down, by its UIKeyboardHIDUsage
static NSMutableDictionary<NSNumber*, NSDate*>* sDownAt;
// The key each held Command or Control key was taken for
static NSMutableDictionary<NSNumber*, NSNumber*>* sModifierAs;

static void MLEnsureState(void) {
    if (sHostDown == nil) {
        sHostDown = [NSMutableSet set];
        sConsumed = [NSMutableSet set];
        sPressDown = [NSMutableSet set];
        sPulsed = [NSMutableDictionary dictionary];
        sSwallowUp = [NSMutableSet set];
        sDownAt = [NSMutableDictionary dictionary];
        sModifierAs = [NSMutableDictionary dictionary];
    }
}

static void MLSendKey(BOOL down, short vk, char modifiers) {
    if (down) {
        [sHostDown addObject:@(vk)];
    }
    else {
        [sHostDown removeObject:@(vk)];
    }
    LiSendKeyboardEvent(0x8000 | vk, down ? KEY_ACTION_DOWN : KEY_ACTION_UP, modifiers);
}

static char MLModifiers(BOOL ctrl, BOOL alt, BOOL shift, BOOL win) {
    char modifiers = 0;
    if (ctrl) modifiers |= MODIFIER_CTRL;
    if (alt) modifiers |= MODIFIER_ALT;
    if (shift) modifiers |= MODIFIER_SHIFT;
    if (win) modifiers |= MODIFIER_META;
    return modifiers;
}

// The modifiers the host has pressed right now (-1 keeps the current value)
static char MLHostModifiers(int ctrl, int alt, int shift) {
    BOOL c = ctrl >= 0 ? ctrl : (sCtrlVK != 0 || sCmdHostKey == VK_ML_LCONTROL);
    BOOL a = alt >= 0 ? alt : (sAltVK != 0 || sCmdHostKey == VK_ML_LMENU);
    BOOL s = shift >= 0 ? shift : (sShiftVK != 0);
    return MLModifiers(c, a, s, NO);
}

static void MLTapKey(short vk, char modifiers) {
    MLSendKey(YES, vk, modifiers);
    MLSendKey(NO, vk, modifiers);
}

// Windows acts on modifiers that are pressed and let go without another key: Alt opens the
// app's menu, and Ctrl+Shift changes the keyboard layout. Tap a key before letting go of
// them, when their own key went to something else.
static void MLMaskHeld(void) {
    BOOL ctrl = [sHostDown containsObject:@(VK_ML_LCONTROL)] || [sHostDown containsObject:@(VK_ML_LCONTROL + 1)];
    BOOL alt = [sHostDown containsObject:@(VK_ML_LMENU)] || [sHostDown containsObject:@(VK_ML_LMENU + 1)];
    BOOL shift = [sHostDown containsObject:@(VK_ML_LSHIFT)] || [sHostDown containsObject:@(VK_ML_LSHIFT + 1)];
    if (ctrl && (alt || shift)) {
        MLTapKey(VK_ML_UNASSIGNED, MLModifiers(ctrl, alt, shift, NO));
    }
    else if (alt) {
        MLTapKey(VK_ML_LCONTROL, MLModifiers(YES, alt, shift, NO));
    }
}

// Press the combo's modifiers that aren't already down, tap the key, release them again
static void MLTapCombo(MLCombo combo) {
    short pressed[4];
    int count = 0;
    BOOL ctrl = NO, alt = NO, shift = NO, win = NO;
    if (combo.win) {
        win = YES;
        MLSendKey(YES, VK_ML_LWIN, MLModifiers(ctrl, alt, shift, win));
        pressed[count++] = VK_ML_LWIN;
    }
    if (combo.ctrl) {
        ctrl = YES;
        MLSendKey(YES, VK_ML_LCONTROL, MLModifiers(ctrl, alt, shift, win));
        pressed[count++] = VK_ML_LCONTROL;
    }
    if (combo.alt) {
        alt = YES;
        if (sAltVK == 0) {
            MLSendKey(YES, VK_ML_LMENU, MLModifiers(ctrl, alt, shift, win));
            pressed[count++] = VK_ML_LMENU;
        }
    }
    if (combo.shift) {
        shift = YES;
        if (sShiftVK == 0) {
            MLSendKey(YES, VK_ML_LSHIFT, MLModifiers(ctrl, alt, shift, win));
            pressed[count++] = VK_ML_LSHIFT;
        }
    }
    MLTapKey(combo.key, MLModifiers(ctrl, alt, shift, win));
    while (count > 0) {
        short vk = pressed[--count];
        if (vk == VK_ML_LWIN) win = NO;
        if (vk == VK_ML_LCONTROL) ctrl = NO;
        if (vk == VK_ML_LMENU) alt = NO;
        if (vk == VK_ML_LSHIFT) shift = NO;
        MLSendKey(NO, vk, MLModifiers(ctrl, alt, shift, win));
    }
}

// Tap the combo in place of the keys that are held: release what's down of them on the host,
// and press them again afterwards
static void MLTapInstead(MLCombo combo) {
    const short cmd = sCmdHostKey, ctrl = sCtrlVK, alt = sAltVK, shift = sShiftVK;
    // Modifiers the combo has too can stay down
    BOOL releaseAlt = alt != 0 && !combo.alt, releaseShift = shift != 0 && !combo.shift;
    MLMaskHeld();
    sCmdHostKey = 0;
    sCtrlVK = 0;
    if (releaseAlt) sAltVK = 0;
    if (releaseShift) sShiftVK = 0;
    const short held[] = { cmd, ctrl, releaseShift ? shift : 0, releaseAlt ? alt : 0 };
    for (int i = 0; i < 4; i++) {
        if (held[i] != 0 && [sHostDown containsObject:@(held[i])]) {
            MLSendKey(NO, held[i], MLHostModifiers(-1, -1, -1));
        }
    }

    MLTapCombo(combo);

    if (releaseAlt) {
        sAltVK = alt;
        MLSendKey(YES, alt, MLHostModifiers(-1, -1, -1));
    }
    if (releaseShift) {
        sShiftVK = shift;
        MLSendKey(YES, shift, MLHostModifiers(-1, -1, -1));
    }
    if (ctrl != 0) {
        sCtrlVK = ctrl;
        MLSendKey(YES, ctrl, MLHostModifiers(-1, -1, -1));
    }
    if (cmd != 0) {
        sCmdHostKey = cmd;
        if (cmd != ctrl) MLSendKey(YES, cmd, MLHostModifiers(-1, -1, -1));
    }
    // The user may let go of them now
    MLMaskHeld();
}

static void MLNoteCmdShift(void) {
    if (sCmdHostKey == VK_ML_LCONTROL && sShiftVK != 0 && sAltVK == 0 && sCtrlVK == 0) {
        sCmdShiftSince = [NSDate date];
    }
}

// Cmd and Shift were pressed without another key, and one of them is let go: the next
// typing language (Win+Space). The other one stays held, to go on to the next language.
static BOOL MLTapLanguage(BOOL shiftReleased) {
    BOOL tapped = sCmdShiftSince != nil && -[sCmdShiftSince timeIntervalSinceNow] < 0.6;
    sCmdShiftSince = nil;
    if (!tapped || ![MLShortcuts isOn:@"language"]) {
        return NO;
    }
    const short cmd = sCmdHostKey, shift = sShiftVK;
    // Win goes down first: Windows would take Ctrl+Shift on their own for a keyboard layout
    MLSendKey(YES, VK_ML_LWIN, MODIFIER_META | MODIFIER_CTRL | MODIFIER_SHIFT);
    sCmdHostKey = sShiftVK = 0;
    MLSendKey(NO, shift, MODIFIER_META | MODIFIER_CTRL);
    MLSendKey(NO, cmd, MODIFIER_META);
    MLTapKey(VK_ML_SPACE, MODIFIER_META);
    MLSendKey(NO, VK_ML_LWIN, 0);
    if (shiftReleased) {
        sCmdHostKey = cmd;
        MLSendKey(YES, cmd, MLHostModifiers(-1, -1, -1));
    }
    else {
        sShiftVK = shift;
        MLSendKey(YES, shift, MLHostModifiers(-1, -1, -1));
    }
    return YES;
}

static void MLReleaseCmd(void) {
    if (sCmdHostKey != 0) {
        short vk = sCmdHostKey;
        sCmdHostKey = 0;
        MLSendKey(NO, vk, MLHostModifiers(-1, -1, -1));
    }
}

@implementation KeyboardSupport

+ (BOOL)inputCaptured {
    return sCaptured;
}

+ (void)setInputCaptured:(BOOL)captured {
    if (captured == sCaptured) {
        return;
    }
    [self releaseAllKeys];
    sCaptured = captured;
    [self updateMenus];
    [[NSNotificationCenter defaultCenter] postNotificationName:MLInputCaptureChangedNotification object:nil];
}

+ (void)updateMenus {
#if !TARGET_OS_TV
    // The app's menus hold shortcuts like Cmd+W that must reach the host instead
    [[UIMenuSystem mainSystem] setNeedsRebuild];
#endif
}

+ (BOOL)streamRunning {
    return sStreaming;
}

+ (BOOL)commandControlSwapped {
    return [[NSUserDefaults standardUserDefaults] boolForKey:kSwappedKey];
}

+ (void)setCommandControlSwapped:(BOOL)swapped {
    [[NSUserDefaults standardUserDefaults] setBool:swapped forKey:kSwappedKey];
}

+ (BOOL)streamOwnsKeyboard {
    return sStreaming && sCaptured;
}

+ (void)streamEnded {
    sStreaming = NO;
#if !TARGET_OS_TV
    [self watchKeyboard];
#endif
    [self updateMenus];
}

+ (void)tapKey:(short)vk ctrl:(BOOL)ctrl alt:(BOOL)alt shift:(BOOL)shift win:(BOOL)win {
    MLEnsureState();
    MLTapCombo((MLCombo){ vk, .ctrl = ctrl, .alt = alt, .shift = shift, .win = win });
}

+ (void)resetForNewStream {
    MLEnsureState();
    sCaptured = YES;
    sStreaming = YES;
    [self updateMenus];
    sCmdHostKey = 0;
    sShiftVK = sAltVK = sCtrlVK = 0;
    [sHostDown removeAllObjects];
    [sConsumed removeAllObjects];
    [sPressDown removeAllObjects];
    [sPulsed removeAllObjects];
    [sSwallowUp removeAllObjects];
    [sDownAt removeAllObjects];
    [sModifierAs removeAllObjects];
    sCmdAloneSince = nil;
#if !TARGET_OS_TV
    [self watchKeyboard];
#endif
}

+ (void)noteOtherInput {
    sCmdAloneSince = nil;
    sCmdShiftSince = nil;
    sGlobeAloneSince = nil;
}

+ (void)releaseModifiers {
    MLEnsureState();
    NSMutableArray<NSNumber*>* held = [NSMutableArray array];
    for (NSNumber* vk in sHostDown) {
        short key = [vk shortValue];
        if ((key >= VK_ML_LSHIFT && key <= VK_ML_LMENU + 1) || key == VK_ML_LWIN || key == VK_ML_LWIN + 1) {
            [held addObject:vk];
        }
    }
    MLMaskHeld();
    for (NSNumber* vk in held) {
        MLSendKey(NO, [vk shortValue], 0);
    }
    sCmdHostKey = 0;
    sShiftVK = sAltVK = sCtrlVK = 0;
    sCmdAloneSince = nil;
}

+ (void)releaseAllKeys {
    MLEnsureState();
    [self noteOtherInput];
    MLMaskHeld();
    for (NSNumber* vk in [sHostDown allObjects]) {
        LiSendKeyboardEvent(0x8000 | [vk shortValue], KEY_ACTION_UP, 0);
    }
    [sHostDown removeAllObjects];
    sCmdHostKey = 0;
    sShiftVK = sAltVK = sCtrlVK = 0;
    // Keys still held now are released later: don't let their key-up reach the host
    [sSwallowUp unionSet:sPressDown];
    [sPressDown removeAllObjects];
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_LEFT);
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_RIGHT);
    LiSendMouseButtonEvent(BUTTON_ACTION_RELEASE, BUTTON_MIDDLE);
}

+ (BOOL)macShortcuts {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    return [defaults objectForKey:kMacShortcutsKey] == nil ? YES : [defaults boolForKey:kMacShortcutsKey];
}

+ (void)setMacShortcuts:(BOOL)macShortcuts {
    [[NSUserDefaults standardUserDefaults] setBool:macShortcuts forKey:kMacShortcutsKey];
}

+ (BOOL)sendKeyEventForPress:(UIPress*)press down:(BOOL)down {
    MLEnsureState();
    if (press.key != nil) {
        NSNumber* usage = @(press.key.keyCode);
        if (down) {
            // The key-up this was waiting for went to iPadOS: don't swallow the next one
            [sSwallowUp removeObject:usage];
            NSDate* pulsed = sPulsed[usage];
            if (pulsed != nil) {
                [sPulsed removeObjectForKey:usage];
                if (-[pulsed timeIntervalSinceNow] < 0.5) {
                    // A priority key command already sent this key
                    [sSwallowUp addObject:usage];
                    return YES;
                }
            }
            BOOL handled = [self handleUsage:press.key.keyCode down:YES flags:press.key.modifierFlags];
            if (handled) {
                [sPressDown addObject:usage];
            }
            return handled;
        }
        else {
            if ([sSwallowUp containsObject:usage]) {
                [sSwallowUp removeObject:usage];
                return YES;
            }
            [sPressDown removeObject:usage];
            return [self handleUsage:press.key.keyCode down:NO flags:press.key.modifierFlags];
        }
    }
    else {
        short keyCode;

        if (!sCaptured) {
            return NO;
        }

        switch (press.type) {
            case UIPressTypeUpArrow:
                keyCode = 0x26;
                break;
            case UIPressTypeDownArrow:
                keyCode = 0x28;
                break;
            case UIPressTypeLeftArrow:
                keyCode = 0x25;
                break;
            case UIPressTypeRightArrow:
                keyCode = 0x27;
                break;
            default:
                // Unhandled press type
                return NO;
        }
        
        LiSendKeyboardEvent(0x8000 | keyCode,
                            down ? KEY_ACTION_DOWN : KEY_ACTION_UP,
                            0);
        
        return YES;
    }
}

+ (BOOL)sendKeyEvent:(UIKey*)key down:(BOOL)down {
    MLEnsureState();
    return [self handleUsage:key.keyCode down:down flags:key.modifierFlags];
}

// Undoes the swap in the iPad's settings, so the rest deals with the keys as labeled
static void MLUnswapCommandControl(UIKeyboardHIDUsage* usage, UIKeyModifierFlags* flags) {
    switch (*usage) {
        case UIKeyboardHIDUsageKeyboardLeftControl: *usage = UIKeyboardHIDUsageKeyboardLeftGUI; break;
        case UIKeyboardHIDUsageKeyboardLeftGUI: *usage = UIKeyboardHIDUsageKeyboardLeftControl; break;
        case UIKeyboardHIDUsageKeyboardRightControl: *usage = UIKeyboardHIDUsageKeyboardRightGUI; break;
        case UIKeyboardHIDUsageKeyboardRightGUI: *usage = UIKeyboardHIDUsageKeyboardRightControl; break;
        default: break;
    }
    UIKeyModifierFlags both = UIKeyModifierControl | UIKeyModifierCommand;
    UIKeyModifierFlags held = *flags & both;
    if (held == UIKeyModifierControl || held == UIKeyModifierCommand) {
        *flags ^= both;
    }
}

static BOOL MLIsCommandOrControl(UIKeyboardHIDUsage usage) {
    return usage == UIKeyboardHIDUsageKeyboardLeftGUI || usage == UIKeyboardHIDUsageKeyboardRightGUI ||
        usage == UIKeyboardHIDUsageKeyboardLeftControl || usage == UIKeyboardHIDUsageKeyboardRightControl;
}

// The key code can still name the key as it was before the swap in the iPad's settings.
// The modifier flags tell what iPadOS takes the key for.
static UIKeyboardHIDUsage MLModifierTakenFor(UIKeyboardHIDUsage usage, UIKeyModifierFlags flags) {
    UIKeyModifierFlags held = flags & (UIKeyModifierControl | UIKeyModifierCommand);
    BOOL right = usage == UIKeyboardHIDUsageKeyboardRightGUI || usage == UIKeyboardHIDUsageKeyboardRightControl;
    if (held == UIKeyModifierControl) {
        return right ? UIKeyboardHIDUsageKeyboardRightControl : UIKeyboardHIDUsageKeyboardLeftControl;
    }
    if (held == UIKeyModifierCommand) {
        return right ? UIKeyboardHIDUsageKeyboardRightGUI : UIKeyboardHIDUsageKeyboardLeftGUI;
    }
    return usage;
}

+ (BOOL)handleUsage:(UIKeyboardHIDUsage)usage down:(BOOL)down flags:(UIKeyModifierFlags)flags {
    if (MLIsCommandOrControl(usage)) {
        NSNumber* raw = @(usage);
        if (down) {
            // With the other one held too, the flags don't say which is which
            if (sCmdHostKey == 0 && sCtrlVK == 0) {
                usage = MLModifierTakenFor(usage, flags);
            }
            sModifierAs[raw] = @(usage);
        }
        else if (sModifierAs[raw] != nil) {
            usage = (UIKeyboardHIDUsage)[sModifierAs[raw] integerValue];
            [sModifierAs removeObjectForKey:raw];
        }
    }
    if (self.commandControlSwapped) {
        MLUnswapCommandControl(&usage, &flags);
    }
    NSNumber* usageKey = @(usage);
    const UIKeyboardHIDUsage globe = (UIKeyboardHIDUsage)669;
    if (down && usage != globe) {
        sGlobeAloneSince = nil;
    }
    if (down) {
        sDownAt[usageKey] = [NSDate date];
        if (usage != UIKeyboardHIDUsageKeyboardLeftGUI && usage != UIKeyboardHIDUsageKeyboardRightGUI) {
            sCmdAloneSince = nil;
            if (usage != UIKeyboardHIDUsageKeyboardLeftShift && usage != UIKeyboardHIDUsageKeyboardRightShift) {
                sCmdShiftSince = nil;
            }
        }
    }
    UIKeyModifierFlags held = flags & (UIKeyModifierControl | UIKeyModifierAlternate | UIKeyModifierShift | UIKeyModifierCommand);

    // Shortcuts for the app work whether the keyboard is captured or not
    MLShortcut* shortcut = down ? [MLShortcuts shortcutForUsage:usage modifiers:held extraShift:NULL] : nil;
    if (shortcut != nil && shortcut.action >= 0) {
        [sConsumed addObject:usageKey];
        if (shortcut.action == MLInputActionCapture) {
            [self setInputCaptured:!sCaptured];
            return YES;
        }
        // The keys of the combination must not mix with what the action does
        [self releaseAllKeys];
        if (shortcut.action == MLInputActionQuit) {
            [[NSNotificationCenter defaultCenter] postNotificationName:MLInputQuitRequestedNotification object:nil];
        }
        else if (sStreaming) {
            [[NSNotificationCenter defaultCenter] postNotificationName:MLInputActionNotification object:@(shortcut.action)];
        }
        return YES;
    }
    if (!down && [sConsumed containsObject:usageKey]) {
        [sConsumed removeObject:usageKey];
        return YES;
    }

    if (!sCaptured) {
        // Released: the keys belong to iPadOS
        return NO;
    }

    BOOL extended = NO;
    short vk = [self vkForUsage:usage extended:&extended];
    if (vk == 0) {
        return NO;
    }
    
    // Globe is Escape for keyboards without one, but Globe+H and the like are iPadOS's:
    // only send it once it's let go with nothing else pressed
    if (usage == globe && held == 0) {
        if (![MLShortcuts isOn:@"globeEscape"]) {
            return NO;
        }
        if (down) {
            sGlobeAloneSince = [NSDate date];
        }
        else {
            if (sGlobeAloneSince != nil && -[sGlobeAloneSince timeIntervalSinceNow] < 0.5) {
                MLTapKey(vk, 0);
            }
            sGlobeAloneSince = nil;
        }
        return YES;
    }

    if (![self macShortcuts]) {
        char modifierFlags = 0;
        if (flags & UIKeyModifierShift) {
            modifierFlags |= MODIFIER_SHIFT;
        }
        if (flags & UIKeyModifierAlternate) {
            modifierFlags |= MODIFIER_ALT;
        }
        if (flags & UIKeyModifierControl) {
            modifierFlags |= MODIFIER_CTRL;
        }
        if (flags & UIKeyModifierCommand) {
            modifierFlags |= MODIFIER_META;
        }
        if (extended) {
            modifierFlags |= MODIFIER_EXTENDED;
        }
        if (down || [sHostDown containsObject:@(vk)]) {
            MLSendKey(down, vk, modifierFlags);
        }
        return YES;
    }

    return [self handleMacUsage:usage vk:vk extended:extended down:down flags:flags];
}

// Mac shortcuts as Windows shortcuts. Cmd is held on the host as Ctrl (so Cmd+click is
// Ctrl+click). Shortcuts that differ between the systems are sent as a complete tap with
// the right modifiers, with the held Ctrl released around it.
+ (BOOL)handleMacUsage:(UIKeyboardHIDUsage)usage vk:(short)vk extended:(BOOL)extended down:(BOOL)down flags:(UIKeyModifierFlags)flags {
    NSNumber* usageKey = @(usage);
    char extendedFlag = extended ? MODIFIER_EXTENDED : 0;

    // Plain modifiers go through as themselves
    switch (usage) {
        case UIKeyboardHIDUsageKeyboardLeftShift:
        case UIKeyboardHIDUsageKeyboardRightShift:
            if (!down && MLTapLanguage(YES)) {
                return YES;
            }
            sShiftVK = down ? vk : 0;
            if (down || [sHostDown containsObject:@(vk)]) MLSendKey(down, vk, MLHostModifiers(-1, -1, -1));
            if (down) MLNoteCmdShift();
            return YES;
        case UIKeyboardHIDUsageKeyboardLeftAlt:
        case UIKeyboardHIDUsageKeyboardRightAlt:
            sAltVK = down ? vk : 0;
            if (down || [sHostDown containsObject:@(vk)]) MLSendKey(down, vk, MLHostModifiers(-1, -1, -1));
            return YES;
        case UIKeyboardHIDUsageKeyboardLeftControl:
        case UIKeyboardHIDUsageKeyboardRightControl:
            sCtrlVK = down ? vk : 0;
            if (down || [sHostDown containsObject:@(vk)]) MLSendKey(down, vk, MLHostModifiers(-1, -1, -1));
            return YES;
        case UIKeyboardHIDUsageKeyboardLeftGUI:
        case UIKeyboardHIDUsageKeyboardRightGUI:
            if (down) {
                if (sCmdHostKey == 0) {
                    BOOL alone = sShiftVK == 0 && sAltVK == 0 && sCtrlVK == 0;
                    sCmdAloneSince = alone ? [NSDate date] : nil;
                    sCmdHostKey = VK_ML_LCONTROL;
                    MLSendKey(YES, VK_ML_LCONTROL, MLHostModifiers(-1, -1, -1));
                    MLNoteCmdShift();
                }
            }
            else if (MLTapLanguage(NO)) {
                sCmdAloneSince = nil;
            }
            else {
                // Pressed and released on its own: the Windows key
                BOOL tapped = sCmdAloneSince != nil && -[sCmdAloneSince timeIntervalSinceNow] < 0.5;
                sCmdAloneSince = nil;
                MLReleaseCmd();
                if (tapped && [MLShortcuts isOn:@"startMenu"]) {
                    MLSendKey(YES, VK_ML_LWIN, MODIFIER_META);
                    MLSendKey(NO, VK_ML_LWIN, 0);
                }
            }
            return YES;
        default:
            break;
    }

    if (!down) {
        if ([sConsumed containsObject:usageKey]) {
            [sConsumed removeObject:usageKey];
        }
        else if ([sHostDown containsObject:@(vk)]) {
            MLSendKey(NO, vk, MLHostModifiers(-1, -1, -1) | extendedFlag);
        }
        return YES;
    }

    BOOL cmd = (flags & UIKeyModifierCommand) != 0;

    // -- Cmd shortcuts. Keys pressed with Cmd are always tapped, so none can get stuck down.
    if (cmd && sCmdHostKey != 0) {
        [sConsumed addObject:usageKey];

        // Cmd+Tab: Windows app switcher (Alt stays held until Cmd is released)
        if (usage == UIKeyboardHIDUsageKeyboardTab && [MLShortcuts isOn:@"switchApps"]) {
            if (sCmdHostKey != VK_ML_LMENU) {
                MLMaskHeld();
                MLSendKey(NO, VK_ML_LCONTROL, MLHostModifiers(0, -1, -1));
                sCmdHostKey = VK_ML_LMENU;
                MLSendKey(YES, VK_ML_LMENU, MLHostModifiers(-1, 1, -1));
            }
            MLTapKey(VK_ML_TAB, MLHostModifiers(-1, 1, -1));
            return YES;
        }
        if (sCmdHostKey == VK_ML_LMENU) {
            // Arrows/Escape while the switcher is open
            MLTapKey(vk, MLHostModifiers(-1, 1, -1) | extendedFlag);
            return YES;
        }

        if ([self tapShortcutForUsage:usage flags:flags]) {
            return YES;
        }

        // Everything else: the same key with Ctrl (Cmd+C, Cmd+S, Cmd+F, ...)
        MLTapKey(vk, MLHostModifiers(1, -1, -1) | extendedFlag);
        return YES;
    }

    if ([self tapShortcutForUsage:usage flags:flags]) {
        [sConsumed addObject:usageKey];
        return YES;
    }

    MLSendKey(YES, vk, MLHostModifiers(-1, -1, -1) | extendedFlag);
    return YES;
}

+ (BOOL)tapShortcutForUsage:(UIKeyboardHIDUsage)usage flags:(UIKeyModifierFlags)flags {
    if (usage == (UIKeyboardHIDUsage)669) {
        usage = UIKeyboardHIDUsageKeyboardEscape; // Globe, sent as Escape
    }
    BOOL extraShift = NO;
    MLShortcut* shortcut = [MLShortcuts shortcutForUsage:usage modifiers:flags extraShift:&extraShift];
    if (shortcut == nil || shortcut.action >= 0) {
        return NO;
    }
    MLTapInstead((MLCombo){ shortcut.key, .ctrl = shortcut.ctrl, .alt = shortcut.alt, .shift = shortcut.shift || extraShift, .win = shortcut.win });
    return YES;
}

#if !TARGET_OS_TV
// The modifiers iOS reports for these labels, when its settings swap Command and Control
static UIKeyModifierFlags MLDeviceModifiers(UIKeyModifierFlags modifiers) {
    UIKeyboardHIDUsage none = (UIKeyboardHIDUsage)0;
    if (KeyboardSupport.commandControlSwapped) {
        MLUnswapCommandControl(&none, &modifiers);
    }
    return modifiers;
}

+ (MLKeys*)keysForKey:(UIKey*)key {
    UIKeyboardHIDUsage usage = key.keyCode;
    if (usage >= UIKeyboardHIDUsageKeyboardLeftControl && usage <= UIKeyboardHIDUsageKeyboardRightGUI) {
        return nil;
    }
    return [MLKeys keysWithUsage:usage modifiers:MLDeviceModifiers(key.modifierFlags)];
}

+ (BOOL)deviceKeepsKeys:(MLKeys*)keys {
    UIKeyModifierFlags modifiers = MLDeviceModifiers(keys.modifiers);
    if (modifiers == UIKeyModifierCommand) {
        return keys.usage == UIKeyboardHIDUsageKeyboardSpacebar || keys.usage == UIKeyboardHIDUsageKeyboardTab || keys.usage == UIKeyboardHIDUsageKeyboardH;
    }
    // Screenshots
    return modifiers == (UIKeyModifierCommand | UIKeyModifierShift) &&
        (keys.usage == UIKeyboardHIDUsageKeyboard3 || keys.usage == UIKeyboardHIDUsageKeyboard4);
}

+ (NSArray<UIKeyCommand*>*)priorityKeyCommandsWithAction:(SEL)action {
    // Shortcuts iPadOS would otherwise act on itself. Apple still keeps some of
    // them (like the app switcher) from every app.
    const UIKeyModifierFlags cmd = UIKeyModifierCommand;
    NSMutableOrderedSet<NSArray*>* specs = [NSMutableOrderedSet orderedSetWithArray:@[
        @[@" ", @(cmd)], @[@" ", @(cmd | UIKeyModifierShift)], @[@" ", @(cmd | UIKeyModifierAlternate)],
        @[@"\t", @(cmd)], @[@"\t", @(cmd | UIKeyModifierShift)],
        @[@"\t", @(UIKeyModifierControl)], @[@"\t", @(UIKeyModifierControl | UIKeyModifierShift)], @[@" ", @(UIKeyModifierControl)],
        @[@"h", @(cmd)], @[@"m", @(cmd)], @[@"q", @(cmd)], @[@"d", @(cmd | UIKeyModifierAlternate)],
        @[@".", @(cmd)], @[@"/", @(cmd)], @[@"q", @(UIKeyModifierControl | UIKeyModifierAlternate)],
    ]];
    for (NSString* group in [MLShortcuts groups]) {
        for (MLShortcut* shortcut in [MLShortcuts shortcutsInGroup:group]) {
            for (MLKeys* keys in shortcut.on ? shortcut.keys : @[]) {
                NSString* input = [MLShortcuts inputForUsage:keys.usage];
                if (input != nil) {
                    [specs addObject:@[input, @(MLDeviceModifiers(keys.modifiers))]];
                }
            }
        }
    }
    NSMutableArray<UIKeyCommand*>* commands = [NSMutableArray arrayWithCapacity:specs.count];
    for (NSArray* spec in specs) {
        UIKeyCommand* command = [UIKeyCommand keyCommandWithInput:spec[0]
                                                    modifierFlags:[spec[1] integerValue]
                                                           action:action];
        command.wantsPriorityOverSystemBehavior = YES;
        [commands addObject:command];
    }
    return commands;
}

+ (void)handleKeyCommand:(UIKeyCommand*)command {
    MLEnsureState();
    UIKeyboardHIDUsage usage = [MLShortcuts usageForInput:command.input];
    if (usage == 0) {
        return;
    }

    NSNumber* usageKey = @(usage);
    if ([sPressDown containsObject:usageKey]) {
        // pressesBegan already delivered this key
        return;
    }

    // Key commands only report the press: send the whole key
    [self handleUsage:usage down:YES flags:command.modifierFlags];
    [self handleUsage:usage down:NO flags:command.modifierFlags];
    sPulsed[usageKey] = [NSDate date];
}

+ (BOOL)isCommandOrControl:(UIKey*)key control:(BOOL*)control {
    if (!MLIsCommandOrControl(key.keyCode)) {
        return NO;
    }
    UIKeyboardHIDUsage usage = MLModifierTakenFor(key.keyCode, key.modifierFlags);
    *control = usage == UIKeyboardHIDUsageKeyboardLeftControl || usage == UIKeyboardHIDUsageKeyboardRightControl;
    return YES;
}

+ (void)watchKeyboard {
    GCKeyboardInput* input = GCKeyboard.coalescedKeyboard.keyboardInput;
    if (!sStreaming) {
        input.keyChangedHandler = nil;
        return;
    }
    input.keyChangedHandler = ^(GCKeyboardInput* keyboard, GCControllerButtonInput* key, GCKeyCode keyCode, BOOL pressed) {
        // With the iPad locked to the app, Cmd+Tab and Cmd+Space do nothing on the iPad,
        // and UIKit may not report them either
        if (UIAccessibilityIsGuidedAccessEnabled() && [KeyboardSupport streamOwnsKeyboard] && [KeyboardSupport macShortcuts]) {
            [KeyboardSupport lockedKeyboard:keyboard changed:keyCode pressed:pressed];
        }
    };
}

+ (void)lockedKeyboard:(GCKeyboardInput*)keyboard changed:(GCKeyCode)keyCode pressed:(BOOL)pressed {
    MLEnsureState();
    // Give UIKit the time to report the key itself
    const int64_t wait = 60 * NSEC_PER_MSEC;
    
    if (pressed && sCmdHostKey != 0 && (keyCode == GCKeyCodeTab || keyCode == GCKeyCodeSpacebar)) {
        [self noteOtherInput];
        UIKeyboardHIDUsage usage = keyCode == GCKeyCodeTab ? UIKeyboardHIDUsageKeyboardTab : UIKeyboardHIDUsageKeyboardSpacebar;
        NSDate* earliest = [NSDate dateWithTimeIntervalSinceNow:-0.1];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, wait), dispatch_get_main_queue(), ^{
            NSDate* reported = sDownAt[@(usage)];
            if (![self streamOwnsKeyboard] || (reported != nil && [reported compare:earliest] == NSOrderedDescending)) {
                return;
            }
            if (sCmdHostKey != 0) {
                UIKeyModifierFlags command = self.commandControlSwapped ? UIKeyModifierControl : UIKeyModifierCommand;
                [self handleUsage:usage down:YES flags:command];
                [self handleUsage:usage down:NO flags:command];
            }
            else if (usage == UIKeyboardHIDUsageKeyboardTab && [MLShortcuts isOn:@"switchApps"]) {
                // Cmd is already up again
                MLTapCombo((MLCombo){ VK_ML_TAB, .alt = YES });
            }
            else if (usage == UIKeyboardHIDUsageKeyboardSpacebar && [MLShortcuts isOn:@"search"]) {
                MLTapCombo((MLCombo){ VK_ML_S, .win = YES });
            }
            sPulsed[@(usage)] = [NSDate date];
        });
    }
    else if (!pressed && (keyCode == GCKeyCodeLeftGUI || keyCode == GCKeyCodeRightGUI)) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, wait), dispatch_get_main_queue(), ^{
            for (NSNumber* held in @[@(GCKeyCodeLeftGUI), @(GCKeyCodeRightGUI), @(GCKeyCodeLeftControl), @(GCKeyCodeRightControl)]) {
                if ([keyboard buttonForKeyCode:[held integerValue]].pressed) {
                    return;
                }
            }
            MLReleaseCmd();
        });
    }
}
#endif

// Converts a UIKeyboardHIDUsage value to a Win32 VK_* value (0 if there's none)
+ (short)vkForUsage:(UIKeyboardHIDUsage)usage extended:(BOOL*)extended {
    short keyCode = 0;
    *extended = NO;

    // This converts UIKeyboardHIDUsage values to Win32 VK_* values
    // https://docs.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes
    if (usage >= UIKeyboardHIDUsageKeyboardA &&
        usage <= UIKeyboardHIDUsageKeyboardZ) {
        keyCode = (usage - UIKeyboardHIDUsageKeyboardA) + 0x41;
    }
    else if (usage == UIKeyboardHIDUsageKeyboard0) {
        // This key is at the beginning of the VK_ range but the end
        // of the UIKeyboardHIDUsageKeyboard range.
        keyCode = 0x30;
    }
    else if (usage >= UIKeyboardHIDUsageKeyboard1 &&
             usage <= UIKeyboardHIDUsageKeyboard9) {
        keyCode = (usage - UIKeyboardHIDUsageKeyboard1) + 0x31;
    }
    else if (usage == UIKeyboardHIDUsageKeypad0) {
        // This key is at the beginning of the VK_ range but the end
        // of the UIKeyboardHIDUsageKeypad range.
        keyCode = 0x60;
    }
    else if (usage >= UIKeyboardHIDUsageKeypad1 &&
             usage <= UIKeyboardHIDUsageKeypad9) {
        keyCode = (usage - UIKeyboardHIDUsageKeypad1) + 0x61;
    }
    else if (usage >= UIKeyboardHIDUsageKeyboardF1 &&
             usage <= UIKeyboardHIDUsageKeyboardF12) {
        keyCode = (usage - UIKeyboardHIDUsageKeyboardF1) + 0x70;
    }
    else if (usage >= UIKeyboardHIDUsageKeyboardF13 &&
             usage <= UIKeyboardHIDUsageKeyboardF24) {
        keyCode = (usage - UIKeyboardHIDUsageKeyboardF13) + 0x7C;
    }
    else {
        switch (usage) {
            case UIKeyboardHIDUsageKeyboardReturnOrEnter:
                keyCode = 0x0D;
                break;
            case UIKeyboardHIDUsageKeyboardEscape:
                keyCode = 0x1B;
                break;
            case UIKeyboardHIDUsageKeyboardDeleteOrBackspace:
                keyCode = 0x08;
                break;
            case UIKeyboardHIDUsageKeyboardTab:
                keyCode = 0x09;
                break;
            case UIKeyboardHIDUsageKeyboardSpacebar:
                keyCode = 0x20;
                break;
            case UIKeyboardHIDUsageKeyboardHyphen:
                keyCode = 0xBD;
                break;
            case UIKeyboardHIDUsageKeyboardEqualSign:
                keyCode = 0xBB;
                break;
            case UIKeyboardHIDUsageKeyboardOpenBracket:
                keyCode = 0xDB;
                break;
            case UIKeyboardHIDUsageKeyboardCloseBracket:
                keyCode = 0xDD;
                break;
            case UIKeyboardHIDUsageKeyboardBackslash:
                keyCode = 0xDC;
                break;
            case UIKeyboardHIDUsageKeyboardSemicolon:
                keyCode = 0xBA;
                break;
            case UIKeyboardHIDUsageKeyboardQuote:
                keyCode = 0xDE;
                break;
            case UIKeyboardHIDUsageKeyboardGraveAccentAndTilde:
                keyCode = 0xC0;
                break;
            case UIKeyboardHIDUsageKeyboardComma:
                keyCode = 0xBC;
                break;
            case UIKeyboardHIDUsageKeyboardPeriod:
                keyCode = 0xBE;
                break;
            case UIKeyboardHIDUsageKeyboardSlash:
                keyCode = 0xBF;
                break;
            case UIKeyboardHIDUsageKeyboardCapsLock:
                keyCode = 0x14;
                break;
            case UIKeyboardHIDUsageKeyboardPrintScreen:
                keyCode = 0x2A;
                break;
            case UIKeyboardHIDUsageKeyboardScrollLock:
                keyCode = 0x91;
                break;
            case UIKeyboardHIDUsageKeyboardPause:
                keyCode = 0x13;
                break;
            case UIKeyboardHIDUsageKeyboardInsert:
                keyCode = 0x2D;
                break;
            case UIKeyboardHIDUsageKeyboardHome:
                keyCode = 0x24;
                break;
            case UIKeyboardHIDUsageKeyboardPageUp:
                keyCode = 0x21;
                break;
            case UIKeyboardHIDUsageKeyboardDeleteForward:
                keyCode = 0x2E;
                break;
            case UIKeyboardHIDUsageKeyboardEnd:
                keyCode = 0x23;
                break;
            case UIKeyboardHIDUsageKeyboardPageDown:
                keyCode = 0x22;
                break;
            case UIKeyboardHIDUsageKeyboardRightArrow:
                keyCode = 0x27;
                break;
            case UIKeyboardHIDUsageKeyboardLeftArrow:
                keyCode = 0x25;
                break;
            case UIKeyboardHIDUsageKeyboardDownArrow:
                keyCode = 0x28;
                break;
            case UIKeyboardHIDUsageKeyboardUpArrow:
                keyCode = 0x26;
                break;
            case UIKeyboardHIDUsageKeypadNumLock:
                keyCode = 0x90;
                break;
            case UIKeyboardHIDUsageKeypadSlash:
                keyCode = 0x6F;
                break;
            case UIKeyboardHIDUsageKeypadAsterisk:
                keyCode = 0x6A;
                break;
            case UIKeyboardHIDUsageKeypadHyphen:
                keyCode = 0x6D;
                break;
            case UIKeyboardHIDUsageKeypadPlus:
                keyCode = 0x6B;
                break;
            case UIKeyboardHIDUsageKeypadEnter:
                keyCode = 0x0D;
                *extended = YES;
                break;
            case UIKeyboardHIDUsageKeypadPeriod:
                keyCode = 0x6E;
                break;
            case UIKeyboardHIDUsageKeyboardNonUSBackslash:
                keyCode = 0xE2;
                break;
            case UIKeyboardHIDUsageKeypadComma:
                keyCode = 0x6C;
                break;
            case UIKeyboardHIDUsageKeyboardCancel:
                keyCode = 0x03;
                break;
            case UIKeyboardHIDUsageKeyboardClear:
                keyCode = 0x0C;
                break;
            case UIKeyboardHIDUsageKeyboardCrSelOrProps:
                keyCode = 0xF7;
                break;
            case UIKeyboardHIDUsageKeyboardExSel:
                keyCode = 0xF8;
                break;
            case UIKeyboardHIDUsageKeyboardLeftGUI:
                keyCode = 0x5B;
                break;
            case UIKeyboardHIDUsageKeyboardLeftControl:
                keyCode = 0xA2;
                break;
            case UIKeyboardHIDUsageKeyboardLeftShift:
                keyCode = 0xA0;
                break;
            case UIKeyboardHIDUsageKeyboardLeftAlt:
                keyCode = 0xA4;
                break;
            case UIKeyboardHIDUsageKeyboardRightGUI:
                keyCode = 0x5C;
                break;
            case UIKeyboardHIDUsageKeyboardRightControl:
                keyCode = 0xA3;
                break;
            case UIKeyboardHIDUsageKeyboardRightShift:
                keyCode = 0xA1;
                break;
            case UIKeyboardHIDUsageKeyboardRightAlt:
                keyCode = 0xA5;
                break;
            case 669: // This value corresponds to the "Globe" or "Language" key on most Apple branded iPad keyboards.
                keyCode = 0x1B; // This value corresponds to "Escape", which is missing from most Apple branded iPad keyboards.
                break;
            default:
                NSLog(@"Unhandled HID usage: %lu", (unsigned long)usage);
                return 0;
        }
    }
    
    
    return keyCode;
}

+ (struct KeyEvent)translateKeyEvent:(unichar)inputChar withModifierFlags:(UIKeyModifierFlags)modifierFlags {
    struct KeyEvent event;
    event.keycode = 0;
    event.modifier = 0;
    event.modifierKeycode = 0;
    
    switch (modifierFlags) {
        case UIKeyModifierAlphaShift:
        case UIKeyModifierShift:
            [KeyboardSupport addShiftModifier:&event];
            break;
        case UIKeyModifierControl:
            [KeyboardSupport addControlModifier:&event];
            break;
        case UIKeyModifierCommand:
            [KeyboardSupport addMetaModifier:&event];
            break;
        case UIKeyModifierAlternate:
            [KeyboardSupport addAltModifier:&event];
            break;
        case UIKeyModifierNumericPad:
            break;
    }
    if (inputChar >= 0x30 && inputChar <= 0x39) {
        // Numbers 0-9
        event.keycode = inputChar;
    } else if (inputChar >= 0x41 && inputChar <= 0x5A) {
        // Capital letters
        event.keycode = inputChar;
        [KeyboardSupport addShiftModifier:&event];
    } else if (inputChar >= 0x61 && inputChar <= 0x7A) {
        // Lower case letters
        event.keycode = inputChar - (0x61 - 0x41);
    } switch (inputChar) {
        case ' ': // Spacebar
            event.keycode = 0x20;
            break;
        case '-': // Hyphen '-'
            event.keycode = 0xBD;
            break;
        case '/': // Forward slash '/'
            event.keycode = 0xBF;
            break;
        case ':': // Colon ':'
            event.keycode = 0xBA;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case ';': // Semi-colon ';'
            event.keycode = 0xBA;
            break;
        case '(': // Open parenthesis '('
            event.keycode = 0x39; // '9'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case ')': // Close parenthesis ')'
            event.keycode = 0x30; // '0'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '$': // Dollar sign '$'
            event.keycode = 0x34; // '4'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '&': // Ampresand '&'
            event.keycode = 0x37; // '7'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '@': // At-sign '@'
            event.keycode = 0x32; // '2'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '"':
            event.keycode = 0xDE;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '\'':
            event.keycode = 0xDE;
            break;
        case '!':
            event.keycode = 0x31; // '1'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '?':
            event.keycode = 0xBF; // '/'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case ',':
            event.keycode = 0xBC;
            break;
        case '<':
            event.keycode = 0xBC;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '.':
            event.keycode = 0xBE;
            break;
        case '>':
            event.keycode = 0xBE;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '[':
            event.keycode = 0xDB;
            break;
        case ']':
            event.keycode = 0xDD;
            break;
        case '{':
            event.keycode = 0xDB;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '}':
            event.keycode = 0xDD;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '#':
            event.keycode = 0x33; // '3'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '%':
            event.keycode = 0x35; // '5'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '^':
            event.keycode = 0x36; // '6'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '*':
            event.keycode = 0x38; // '8'
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '+':
            event.keycode = 0xBB;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '=':
            event.keycode = 0xBB;
            break;
        case '_':
            event.keycode = 0xBD;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '\\':
            event.keycode = 0xDC;
            break;
        case '|':
            event.keycode = 0xDC;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '~':
            event.keycode = 0xC0;
            [KeyboardSupport addShiftModifier:&event];
            break;
        case '`':
            event.keycode = 0xC0;
            break;
        case '\t':
            event.keycode = 0x09;
            break;
        default:
            break;
    }
 
    return event;
}

+ (void) addShiftModifier:(struct KeyEvent*)event {
    event->modifier = MODIFIER_SHIFT;
    event->modifierKeycode = 0x10;
}

+ (void) addControlModifier:(struct KeyEvent*)event {
    event->modifier = MODIFIER_CTRL;
    event->modifierKeycode = 0x11;
}

+ (void) addMetaModifier:(struct KeyEvent*)event {
    event->modifier = MODIFIER_META;
    event->modifierKeycode = 0x5B;
}

+ (void) addAltModifier:(struct KeyEvent*)event {
    event->modifier = MODIFIER_ALT;
    event->modifierKeycode = 0x12;
}

@end
