// Presses keys at the app's own keyboard code and checks what the PC would get.
// Built for Mac Catalyst, so it runs on the build machine without a simulator.
#import <UIKit/UIKit.h>
#import "KeyboardSupport.h"
#include <Limelight.h>

@interface KeyboardSupport (Test)
+ (BOOL)handleUsage:(UIKeyboardHIDUsage)usage down:(BOOL)down flags:(UIKeyModifierFlags)flags;
@end

static NSMutableOrderedSet<NSNumber*>* held;   // Down on the PC
static NSMutableArray<NSString*>* got;         // What the PC did
static BOOL altAlone, winAlone, ctrlShiftAlone;
static int failures = 0;

static NSString* name(short vk) {
    NSDictionary* names = @{ @0x08: @"Back", @0x09: @"Tab", @0x1B: @"Esc", @0x20: @"Space", @0x23: @"End", @0x24: @"Home", @0x25: @"Left", @0x26: @"Up",
        @0x27: @"Right", @0x28: @"Down", @0x2E: @"Del", @0x73: @"F4", @0x7A: @"F11", @0x74: @"F5", @0xC0: @"Grave" };
    return names[@(vk)] ?: [NSString stringWithFormat:@"%c", (char)vk];
}

int LiSendMouseButtonEvent(char action, int button) { return 0; }

int LiSendKeyboardEvent(short code, char action, char modifiers) {
    short vk = code & 0xFF;
    BOOL ctrl = vk == 0xA2 || vk == 0xA3, alt = vk == 0xA4 || vk == 0xA5, shift = vk == 0xA0 || vk == 0xA1, win = vk == 0x5B;
    BOOL isCtrl = [held containsObject:@0xA2] || [held containsObject:@0xA3], isShift = [held containsObject:@0xA0] || [held containsObject:@0xA1];
    BOOL isAlt = [held containsObject:@0xA4] || [held containsObject:@0xA5], isWin = [held containsObject:@0x5B];
    if (action == KEY_ACTION_DOWN) {
        if (!alt) altAlone = NO; else if (!isAlt) altAlone = YES;
        if (!win) winAlone = NO; else if (!isWin) winAlone = YES;
        ctrlShiftAlone = (ctrl && isShift && !isAlt && !isWin) || (shift && isCtrl && !isAlt && !isWin);
        [held addObject:@(vk)];
        // The key that does nothing, tapped so that Windows ignores the held modifiers
        if (!(ctrl || alt || shift || win) && vk != 0xE8) {
            char expected = (isCtrl ? MODIFIER_CTRL : 0) | (isAlt ? MODIFIER_ALT : 0) | (isShift ? MODIFIER_SHIFT : 0) | (isWin ? MODIFIER_META : 0);
            if ((modifiers & 0x0F) != expected) [got addObject:@"(flags differ from the held keys)"];
            [got addObject:[NSString stringWithFormat:@"%@%@%@%@%@", isCtrl ? @"Ctrl+" : @"", isAlt ? @"Alt+" : @"", isShift ? @"Shift+" : @"", isWin ? @"Win+" : @"", name(vk)]];
        }
    }
    else {
        if (![held containsObject:@(vk)]) [got addObject:[NSString stringWithFormat:@"(up without down %@)", name(vk)]];
        if (alt && altAlone) [got addObject:@"Alt alone"];
        if (win && winAlone) [got addObject:@"Win alone"];
        if ((ctrl || shift) && ctrlShiftAlone) { [got addObject:@"Ctrl+Shift alone"]; ctrlShiftAlone = NO; }
        [held removeObject:@(vk)];
    }
    return 0;
}

static UIKeyModifierFlags flags;
static UIKeyModifierFlags flagFor(NSInteger u) {
    return u == UIKeyboardHIDUsageKeyboardLeftGUI ? UIKeyModifierCommand : u == UIKeyboardHIDUsageKeyboardLeftControl ? UIKeyModifierControl :
        u == UIKeyboardHIDUsageKeyboardLeftAlt ? UIKeyModifierAlternate : u == UIKeyboardHIDUsageKeyboardLeftShift ? UIKeyModifierShift : 0;
}
static void key(NSInteger u, BOOL down) {
    UIKeyModifierFlags f = flagFor(u);
    if (down) flags |= f; else flags &= ~f;
    [KeyboardSupport handleUsage:(UIKeyboardHIDUsage)u down:down flags:flags];
}

// "cmd opt right": presses them in order and lets go in reverse. "-x" lets go of x early,
// "cmd shift -shift shift" keeps Cmd down. "wait" is longer than a tap.
static NSInteger usage(NSString* n) {
    NSDictionary* names = @{ @"cmd": @(UIKeyboardHIDUsageKeyboardLeftGUI), @"ctrl": @(UIKeyboardHIDUsageKeyboardLeftControl), @"opt": @(UIKeyboardHIDUsageKeyboardLeftAlt),
        @"shift": @(UIKeyboardHIDUsageKeyboardLeftShift), @"left": @(UIKeyboardHIDUsageKeyboardLeftArrow), @"right": @(UIKeyboardHIDUsageKeyboardRightArrow),
        @"up": @(UIKeyboardHIDUsageKeyboardUpArrow), @"down": @(UIKeyboardHIDUsageKeyboardDownArrow), @"tab": @(UIKeyboardHIDUsageKeyboardTab),
        @"space": @(UIKeyboardHIDUsageKeyboardSpacebar), @"back": @(UIKeyboardHIDUsageKeyboardDeleteOrBackspace), @"esc": @(UIKeyboardHIDUsageKeyboardEscape),
        @"[": @(UIKeyboardHIDUsageKeyboardOpenBracket), @"]": @(UIKeyboardHIDUsageKeyboardCloseBracket), @"`": @(UIKeyboardHIDUsageKeyboardGraveAccentAndTilde),
        @"globe": @669, @"f5": @(UIKeyboardHIDUsageKeyboardF5) };
    if (names[n]) return [names[n] integerValue];
    unichar c = [n characterAtIndex:0];
    return c >= 'a' && c <= 'z' ? UIKeyboardHIDUsageKeyboardA + (c - 'a') : c == '0' ? UIKeyboardHIDUsageKeyboard0 : UIKeyboardHIDUsageKeyboard1 + (c - '1');
}

static void check(NSString* keys, NSString* expected) {
    [got removeAllObjects];
    NSMutableArray<NSNumber*>* down = [NSMutableArray array];
    for (NSString* word in [keys componentsSeparatedByString:@" "]) {
        if ([word isEqualToString:@"wait"]) { [NSThread sleepForTimeInterval:0.7]; continue; }
        if (word.length > 1 && [word hasPrefix:@"-"]) { NSInteger u = usage([word substringFromIndex:1]); key(u, NO); [down removeObject:@(u)]; continue; }
        NSInteger u = usage(word); key(u, YES);
        if (flagFor(u)) [down addObject:@(u)]; else key(u, NO);
    }
    for (NSNumber* u in down.reverseObjectEnumerator) key(u.integerValue, NO);
    if (held.count) { [got addObject:[NSString stringWithFormat:@"(stuck: %@)", [held.array componentsJoinedByString:@","]]]; [held removeAllObjects]; }
    NSString* result = [got componentsJoinedByString:@", "];
    BOOL ok = [result isEqualToString:expected];
    if (!ok) failures++;
    printf("%s  %-28s %s%s\n", ok ? "ok  " : "FAIL", keys.UTF8String, result.UTF8String, ok ? "" : [@"   expected " stringByAppendingString:expected].UTF8String);
}

int main(void) {
    @autoreleasepool {
        held = [NSMutableOrderedSet orderedSet]; got = [NSMutableArray array];
        [MLShortcuts resetAll];
        KeyboardSupport.macShortcuts = YES; KeyboardSupport.commandControlSwapped = NO;
        [[NSNotificationCenter defaultCenter] addObserverForName:MLInputQuitRequestedNotification object:nil queue:nil usingBlock:^(NSNotification* n) { [got addObject:@"QUIT"]; }];
        [[NSNotificationCenter defaultCenter] addObserverForName:MLInputActionNotification object:nil queue:nil usingBlock:^(NSNotification* n) { [got addObject:[NSString stringWithFormat:@"ACTION %@", n.object]]; }];
        [KeyboardSupport resetForNewStream];

        check(@"a", @"A"); check(@"shift a", @"Shift+A"); check(@"cmd c", @"Ctrl+C"); check(@"cmd c v", @"Ctrl+C, Ctrl+V"); check(@"ctrl c", @"Ctrl+C");
        check(@"cmd 1", @"Ctrl+1"); check(@"cmd shift t", @"Ctrl+Shift+T"); check(@"opt f", @"Alt+F"); check(@"opt", @"Alt alone");
        check(@"cmd", @"Win alone"); check(@"cmd wait", @""); check(@"cmd c -cmd cmd", @"Ctrl+C, Win alone"); check(@"globe", @"Esc");
        check(@"cmd tab", @"Alt+Tab"); check(@"cmd tab tab", @"Alt+Tab, Alt+Tab"); check(@"cmd shift tab", @"Alt+Shift+Tab"); check(@"opt tab", @"Alt+Tab"); check(@"ctrl tab", @"Ctrl+Tab");
        check(@"cmd space", @"Win+S"); check(@"cmd q", @"Alt+F4"); check(@"cmd m", @"Win+Down"); check(@"cmd h", @"Win+Down"); check(@"ctrl cmd f", @"F11"); check(@"ctrl cmd q", @"Win+L");
        check(@"cmd shift z", @"Ctrl+Y"); check(@"cmd z", @"Ctrl+Z"); check(@"cmd shift 4", @"Shift+Win+S"); check(@"cmd opt esc", @"Ctrl+Shift+Esc"); check(@"cmd opt globe", @"Ctrl+Shift+Esc");
        check(@"cmd left", @"Home"); check(@"cmd shift right", @"Shift+End"); check(@"cmd up", @"Ctrl+Home"); check(@"cmd shift down", @"Ctrl+Shift+End"); check(@"cmd back", @"Ctrl+Back");
        check(@"opt left", @"Ctrl+Left"); check(@"opt shift right", @"Ctrl+Shift+Right"); check(@"opt right right", @"Ctrl+Right, Ctrl+Right"); check(@"opt back", @"Ctrl+Back");
        check(@"ctrl left", @"Ctrl+Win+Left"); check(@"ctrl up", @"Win+Tab"); check(@"ctrl down", @"Win+D");
        check(@"cmd opt right", @"Ctrl+Tab"); check(@"cmd opt left left", @"Ctrl+Shift+Tab, Ctrl+Shift+Tab"); check(@"opt cmd right", @"Ctrl+Tab");
        check(@"cmd shift ]", @"Ctrl+Tab"); check(@"cmd shift [", @"Ctrl+Shift+Tab"); check(@"cmd `", @"Ctrl+Tab"); check(@"cmd shift `", @"Ctrl+Shift+Tab");
        // Typing language
        check(@"cmd shift", @"Win+Space"); check(@"shift cmd", @"Win+Space"); check(@"cmd shift -cmd", @"Win+Space"); check(@"cmd shift -shift shift", @"Win+Space, Win+Space");
        check(@"cmd shift wait", @"Ctrl+Shift alone"); check(@"cmd shift -shift c", @"Win+Space, Ctrl+C"); check(@"cmd shift s", @"Ctrl+Shift+S");
        // Sunward's own
        check(@"ctrl opt shift s", [NSString stringWithFormat:@"ACTION %d", (int)MLInputActionStatistics]); check(@"ctrl opt shift h", [NSString stringWithFormat:@"ACTION %d", (int)MLInputActionLeave]);
        check(@"cmd opt q", @"QUIT"); check(@"ctrl opt shift q", @"QUIT");
        check(@"ctrl opt shift z", @""); if ([KeyboardSupport inputCaptured]) { failures++; puts("FAIL  not freed"); } check(@"a", @""); check(@"ctrl opt shift z", @"");
        if (![KeyboardSupport inputCaptured]) { failures++; puts("FAIL  not captured again"); }

        puts("-- changed by the user");
        MLShortcut* next = [MLShortcuts shortcutWithIdentifier:@"nextTab"];
        next.keys = @[[MLKeys keysWithUsage:UIKeyboardHIDUsageKeyboardF5 modifiers:0], [MLKeys keysWithUsage:UIKeyboardHIDUsageKeyboardRightArrow modifiers:UIKeyModifierAlternate | UIKeyModifierControl]];
        check(@"f5", @"Ctrl+Tab"); check(@"ctrl opt right", @"Ctrl+Tab"); check(@"cmd `", @"Ctrl+Grave");
        [MLShortcuts shortcutWithIdentifier:@"close"].on = NO; check(@"cmd q", @"Ctrl+Q");
        [MLShortcuts shortcutWithIdentifier:@"startMenu"].on = NO; check(@"cmd", @"");
        [MLShortcuts shortcutWithIdentifier:@"language"].on = NO; check(@"cmd shift", @"Ctrl+Shift alone");
        [MLShortcuts shortcutWithIdentifier:@"switchApps"].on = NO; check(@"cmd tab", @"Ctrl+Tab");
        [MLShortcuts shortcutWithIdentifier:@"globeEscape"].on = NO; check(@"globe", @"");
        NSDictionary* saved = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"ml.shortcuts"];
        if (saved.count != 6 || ![NSPropertyListSerialization propertyList:saved isValidForFormat:NSPropertyListBinaryFormat_v1_0]) { failures++; printf("FAIL  saved %s\n", saved.description.UTF8String); }
        [MLShortcuts resetAll];
        check(@"cmd q", @"Alt+F4"); check(@"cmd `", @"Ctrl+Tab"); check(@"cmd shift", @"Win+Space");
        if ([MLShortcuts changed]) { failures++; puts("FAIL  still changed"); }

        puts("-- without Mac shortcuts");
        KeyboardSupport.macShortcuts = NO;
        check(@"cmd", @"Win alone"); check(@"cmd e", @"Win+E"); check(@"cmd opt q", @"QUIT"); check(@"ctrl c", @"Ctrl+C");
        KeyboardSupport.macShortcuts = YES;

        // No keys twice, and labels for all
        NSMutableSet* seen = [NSMutableSet set];
        for (NSString* group in [MLShortcuts groups]) for (MLShortcut* s in [MLShortcuts shortcutsInGroup:group]) for (MLKeys* k in s.keys) {
            if ([seen containsObject:k] || !k.usable || [k.label containsString:@"?"]) { failures++; printf("FAIL  keys of %s\n", s.identifier.UTF8String); }
            [seen addObject:k];
        }
        for (UIKeyCommand* c in [KeyboardSupport priorityKeyCommandsWithAction:@selector(description)]) if ([MLShortcuts usageForInput:c.input] == 0) { failures++; puts("FAIL  key command without a key"); }
        printf("%d failed\n", failures);
    }
    return failures ? 1 : 0;
}
