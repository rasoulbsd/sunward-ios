//
//  Shortcuts.m
//  Moonlight
//

#import "Shortcuts.h"
#import "KeyboardSupport.h"

static NSString* const kShortcutsKey = @"ml.shortcuts";

static const UIKeyModifierFlags kModifiers = UIKeyModifierCommand | UIKeyModifierControl | UIKeyModifierAlternate | UIKeyModifierShift;

#pragma mark - Keys

@implementation MLKeys

+ (instancetype)keysWithUsage:(UIKeyboardHIDUsage)usage modifiers:(UIKeyModifierFlags)modifiers {
    MLKeys* keys = [[self alloc] init];
    keys->_usage = usage;
    keys->_modifiers = modifiers & kModifiers;
    return keys;
}

- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[MLKeys class]] && ((MLKeys*)other)->_usage == _usage && ((MLKeys*)other)->_modifiers == _modifiers;
}

- (id)copyWithZone:(NSZone*)zone {
    // It never changes
    return self;
}

- (NSUInteger)hash {
    return (NSUInteger)_usage ^ (NSUInteger)_modifiers;
}

- (NSString*)keyName:(BOOL)spoken {
    if (_usage >= UIKeyboardHIDUsageKeyboardA && _usage <= UIKeyboardHIDUsageKeyboardZ) {
        return [NSString stringWithFormat:@"%c", (char)('A' + (_usage - UIKeyboardHIDUsageKeyboardA))];
    }
    if (_usage >= UIKeyboardHIDUsageKeyboard1 && _usage <= UIKeyboardHIDUsageKeyboard0) {
        return [NSString stringWithFormat:@"%ld", (long)(_usage - UIKeyboardHIDUsageKeyboard1 + 1) % 10];
    }
    if (_usage >= UIKeyboardHIDUsageKeyboardF1 && _usage <= UIKeyboardHIDUsageKeyboardF12) {
        return [NSString stringWithFormat:@"F%ld", (long)(_usage - UIKeyboardHIDUsageKeyboardF1 + 1)];
    }
    if (_usage >= UIKeyboardHIDUsageKeyboardF13 && _usage <= UIKeyboardHIDUsageKeyboardF24) {
        return [NSString stringWithFormat:@"F%ld", (long)(_usage - UIKeyboardHIDUsageKeyboardF13 + 13)];
    }
    switch (_usage) {
        case UIKeyboardHIDUsageKeyboardLeftArrow: return spoken ? @"Left Arrow" : @"←";
        case UIKeyboardHIDUsageKeyboardRightArrow: return spoken ? @"Right Arrow" : @"→";
        case UIKeyboardHIDUsageKeyboardUpArrow: return spoken ? @"Up Arrow" : @"↑";
        case UIKeyboardHIDUsageKeyboardDownArrow: return spoken ? @"Down Arrow" : @"↓";
        case UIKeyboardHIDUsageKeyboardSpacebar: return @"Space";
        case UIKeyboardHIDUsageKeyboardTab: return @"Tab";
        case UIKeyboardHIDUsageKeyboardEscape: return @"Esc";
        case UIKeyboardHIDUsageKeyboardReturnOrEnter: return @"Return";
        case UIKeyboardHIDUsageKeyboardDeleteOrBackspace: return @"Delete";
        case UIKeyboardHIDUsageKeyboardDeleteForward: return @"Forward Delete";
        case UIKeyboardHIDUsageKeyboardHome: return @"Home";
        case UIKeyboardHIDUsageKeyboardEnd: return @"End";
        case UIKeyboardHIDUsageKeyboardPageUp: return @"Page Up";
        case UIKeyboardHIDUsageKeyboardPageDown: return @"Page Down";
        case UIKeyboardHIDUsageKeyboardOpenBracket: return @"[";
        case UIKeyboardHIDUsageKeyboardCloseBracket: return @"]";
        case UIKeyboardHIDUsageKeyboardGraveAccentAndTilde: return @"`";
        case UIKeyboardHIDUsageKeyboardHyphen: return @"-";
        case UIKeyboardHIDUsageKeyboardEqualSign: return @"=";
        case UIKeyboardHIDUsageKeyboardComma: return @",";
        case UIKeyboardHIDUsageKeyboardPeriod: return @".";
        case UIKeyboardHIDUsageKeyboardSlash: return @"/";
        case UIKeyboardHIDUsageKeyboardBackslash: return @"\\";
        case UIKeyboardHIDUsageKeyboardSemicolon: return @";";
        case UIKeyboardHIDUsageKeyboardQuote: return @"'";
        default: return nil;
    }
}

- (NSString*)label {
    NSMutableString* label = [NSMutableString string];
    if (_modifiers & UIKeyModifierControl) [label appendString:@"⌃"];
    if (_modifiers & UIKeyModifierAlternate) [label appendString:@"⌥"];
    if (_modifiers & UIKeyModifierShift) [label appendString:@"⇧"];
    if (_modifiers & UIKeyModifierCommand) [label appendString:@"⌘"];
    [label appendString:[self keyName:NO] ?: @"?"];
    return label;
}

- (NSString*)spokenLabel {
    NSMutableArray* parts = [NSMutableArray array];
    if (_modifiers & UIKeyModifierControl) [parts addObject:@"Control"];
    if (_modifiers & UIKeyModifierAlternate) [parts addObject:@"Option"];
    if (_modifiers & UIKeyModifierShift) [parts addObject:@"Shift"];
    if (_modifiers & UIKeyModifierCommand) [parts addObject:@"Command"];
    [parts addObject:[self keyName:YES] ?: @"key"];
    return [parts componentsJoinedByString:@" "];
}

- (BOOL)usable {
    if ([self keyName:NO] == nil) {
        return NO;
    }
    BOOL functionKey = (_usage >= UIKeyboardHIDUsageKeyboardF1 && _usage <= UIKeyboardHIDUsageKeyboardF12) ||
        (_usage >= UIKeyboardHIDUsageKeyboardF13 && _usage <= UIKeyboardHIDUsageKeyboardF24);
    // Cmd+Tab is the app switcher, which works in its own way
    BOOL switcher = _usage == UIKeyboardHIDUsageKeyboardTab && (_modifiers & UIKeyModifierCommand) != 0;
    return !switcher && (functionKey || (_modifiers & (UIKeyModifierCommand | UIKeyModifierControl | UIKeyModifierAlternate)) != 0);
}

@end

#pragma mark - Shortcuts

@interface MLShortcuts ()
+ (NSMutableDictionary*)saved;
+ (void)save:(nullable NSDictionary*)value for:(NSString*)identifier;
@end

@implementation MLShortcut {
@public
    NSArray<MLKeys*>* _defaultKeys;
    NSArray<MLKeys*>* _currentKeys;
    NSString* _fixedLabel;
    BOOL _currentOn;
    // Shift may be held too, and is then sent along
    BOOL _keepsShift;
}

- (void)load {
    NSDictionary* saved = [MLShortcuts saved][_identifier];
    _currentOn = saved[@"on"] == nil || [saved[@"on"] boolValue];
    _currentKeys = _defaultKeys;
    if (!_fixed && [saved[@"keys"] isKindOfClass:[NSArray class]]) {
        NSMutableArray* keys = [NSMutableArray array];
        for (NSArray<NSNumber*>* pair in saved[@"keys"]) {
            [keys addObject:[MLKeys keysWithUsage:(UIKeyboardHIDUsage)[pair[0] integerValue] modifiers:(UIKeyModifierFlags)[pair[1] integerValue]]];
        }
        _currentKeys = keys;
    }
}

- (BOOL)changed {
    return !_currentOn || ![_currentKeys isEqualToArray:_defaultKeys];
}

- (void)saveCurrent {
    if (!self.changed) {
        [MLShortcuts save:nil for:_identifier];
        return;
    }
    NSMutableDictionary* value = [NSMutableDictionary dictionaryWithObject:@(_currentOn) forKey:@"on"];
    if (![_currentKeys isEqualToArray:_defaultKeys]) {
        NSMutableArray* pairs = [NSMutableArray array];
        for (MLKeys* keys in _currentKeys) {
            [pairs addObject:@[@(keys.usage), @(keys.modifiers)]];
        }
        value[@"keys"] = pairs;
    }
    [MLShortcuts save:value for:_identifier];
}

- (BOOL)on {
    return _currentOn;
}

- (void)setOn:(BOOL)on {
    _currentOn = on;
    [self saveCurrent];
}

- (NSArray<MLKeys*>*)keys {
    return _currentKeys;
}

- (void)setKeys:(NSArray<MLKeys*>*)keys {
    if (_fixed) {
        return;
    }
    _currentKeys = [keys copy];
    [self saveCurrent];
}

- (void)reset {
    // Its own keys may be in use by another shortcut now
    for (MLKeys* keys in _defaultKeys) {
        MLShortcut* owner = [MLShortcuts ownerOfKeys:keys];
        if (owner != nil && owner != self) {
            NSMutableArray* others = [owner.keys mutableCopy];
            [others removeObject:keys];
            owner.keys = others;
        }
    }
    _currentOn = YES;
    _currentKeys = _defaultKeys;
    [self saveCurrent];
}

- (NSString*)keysLabel {
    if (_fixedLabel != nil) {
        return _fixedLabel;
    }
    return _currentKeys.count == 0 ? @"No keys" : [[_currentKeys valueForKey:@"label"] componentsJoinedByString:@"  or  "];
}

@end

@implementation MLShortcuts

static NSArray<NSString*>* sGroups;
static NSDictionary<NSString*, NSArray<MLShortcut*>*>* sByGroup;
static NSDictionary<MLKeys*, MLShortcut*>* sByKeys;

static MLKeys* K(UIKeyboardHIDUsage usage, UIKeyModifierFlags modifiers) {
    return [MLKeys keysWithUsage:usage modifiers:modifiers];
}

static MLShortcut* MLMake(NSString* identifier, NSString* title, NSString* detail, NSArray<MLKeys*>* keys) {
    MLShortcut* shortcut = [[MLShortcut alloc] init];
    [shortcut setValue:identifier forKey:@"identifier"];
    [shortcut setValue:title forKey:@"title"];
    [shortcut setValue:detail forKey:@"detail"];
    [shortcut setValue:@(-1) forKey:@"action"];
    shortcut->_defaultKeys = keys;
    return shortcut;
}

// Something Sunward does itself
static MLShortcut* MLApp(MLInputAction action, NSString* identifier, NSString* title, NSArray<MLKeys*>* keys) {
    MLShortcut* shortcut = MLMake(identifier, title, nil, keys);
    [shortcut setValue:@(action) forKey:@"action"];
    return shortcut;
}

// Keys for the PC. The modifiers are given as a string: c(trl), a(lt), s(hift), w(in), and
// + when Shift may be held in addition.
static MLShortcut* MLPC(short key, NSString* modifiers, NSString* identifier, NSString* title, NSArray<MLKeys*>* keys) {
    MLShortcut* shortcut = MLMake(identifier, title, nil, keys);
    [shortcut setValue:@(key) forKey:@"key"];
    [shortcut setValue:@([modifiers containsString:@"c"]) forKey:@"ctrl"];
    [shortcut setValue:@([modifiers containsString:@"a"]) forKey:@"alt"];
    [shortcut setValue:@([modifiers containsString:@"s"]) forKey:@"shift"];
    [shortcut setValue:@([modifiers containsString:@"w"]) forKey:@"win"];
    shortcut->_keepsShift = [modifiers containsString:@"+"];
    return shortcut;
}

static MLShortcut* MLFixed(NSString* identifier, NSString* title, NSString* detail, NSString* label) {
    MLShortcut* shortcut = MLMake(identifier, title, detail, @[]);
    [shortcut setValue:@YES forKey:@"fixed"];
    shortcut->_fixedLabel = label;
    return shortcut;
}

+ (void)build {
    if (sByGroup != nil) {
        return;
    }
    const UIKeyModifierFlags cmd = UIKeyModifierCommand, ctrl = UIKeyModifierControl, option = UIKeyModifierAlternate, shift = UIKeyModifierShift;
    const UIKeyModifierFlags hyper = ctrl | option | shift;
    const UIKeyboardHIDUsage left = UIKeyboardHIDUsageKeyboardLeftArrow, right = UIKeyboardHIDUsageKeyboardRightArrow;
    const UIKeyboardHIDUsage up = UIKeyboardHIDUsageKeyboardUpArrow, down = UIKeyboardHIDUsageKeyboardDownArrow;
    const UIKeyboardHIDUsage backspace = UIKeyboardHIDUsageKeyboardDeleteOrBackspace;
    const UIKeyboardHIDUsage grave = UIKeyboardHIDUsageKeyboardGraveAccentAndTilde;

    NSArray* sunward = @[
        MLApp(MLInputActionQuit, @"quit", @"End the stream", @[K(UIKeyboardHIDUsageKeyboardQ, cmd | option), K(UIKeyboardHIDUsageKeyboardQ, hyper)]),
        MLApp(MLInputActionLeave, @"leave", @"Go to this device", @[K(UIKeyboardHIDUsageKeyboardH, hyper)]),
        MLApp(MLInputActionCapture, @"capture", @"Free or capture the mouse and keyboard", @[K(UIKeyboardHIDUsageKeyboardZ, hyper)]),
        MLApp(MLInputActionTouchMode, @"touchMode", @"Switch between trackpad and touch", @[K(UIKeyboardHIDUsageKeyboardM, hyper)]),
        MLApp(MLInputActionTypeClipboard, @"clipboard", @"Type this device's clipboard on the PC", @[K(UIKeyboardHIDUsageKeyboardV, hyper)]),
        MLApp(MLInputActionStatistics, @"statistics", @"Show statistics", @[K(UIKeyboardHIDUsageKeyboardS, hyper)]),
        MLApp(MLInputActionPictureFit, @"pictureFit", @"Change how the picture fits", @[]),
        MLApp(MLInputActionResetZoom, @"resetZoom", @"Reset the picture's zoom", @[]),
        MLApp(MLInputActionSmallWindow, @"smallWindow", @"Open the small window", @[]),
        MLApp(MLInputActionSettings, @"settings", @"Open the stream settings", @[]),
    ];
    NSArray* windows = @[
        MLFixed(@"startMenu", @"Start menu", @"Press Command and let go without another key", @"⌘ alone"),
        MLFixed(@"switchApps", @"Switch windows", @"Keep Command down and press Tab again for the next window", @"⌘Tab"),
        MLPC(0x53, @"w", @"search", @"Windows search", @[K(UIKeyboardHIDUsageKeyboardSpacebar, cmd)]),
        MLPC(0x73, @"a", @"close", @"Close the window", @[K(UIKeyboardHIDUsageKeyboardQ, cmd)]),
        MLPC(0x28, @"w", @"minimize", @"Minimize the window", @[K(UIKeyboardHIDUsageKeyboardM, cmd), K(UIKeyboardHIDUsageKeyboardH, cmd)]),
        MLPC(0x7A, @"", @"fullScreen", @"Full screen", @[K(UIKeyboardHIDUsageKeyboardF, cmd | ctrl)]),
        MLPC(0x27, @"sw", @"bringWindow", @"Move the window to the next screen", @[]),
        MLPC(0x25, @"cw", @"previousDesktop", @"Previous desktop", @[K(left, ctrl)]),
        MLPC(0x27, @"cw", @"nextDesktop", @"Next desktop", @[K(right, ctrl)]),
        MLPC(0x09, @"w", @"taskView", @"Task View", @[K(up, ctrl)]),
        MLPC(0x44, @"w", @"showDesktop", @"Show the desktop", @[K(down, ctrl)]),
        MLPC(0x53, @"sw", @"screenshot", @"Screenshot", @[K(UIKeyboardHIDUsageKeyboard4, cmd | shift), K(UIKeyboardHIDUsageKeyboard3, cmd | shift), K(UIKeyboardHIDUsageKeyboard5, cmd | shift)]),
        MLPC(0x56, @"w", @"clipboardHistory", @"Clipboard history", @[]),
        MLPC(0x1B, @"cs", @"taskManager", @"Task Manager", @[K(UIKeyboardHIDUsageKeyboardEscape, cmd | option)]),
        MLPC(0x4C, @"w", @"lock", @"Lock the PC", @[K(UIKeyboardHIDUsageKeyboardQ, cmd | ctrl)]),
    ];
    NSArray* tabs = @[
        MLPC(0x09, @"c", @"nextTab", @"Next tab", @[K(right, cmd | option), K(UIKeyboardHIDUsageKeyboardCloseBracket, cmd | shift), K(grave, cmd)]),
        MLPC(0x09, @"cs", @"previousTab", @"Previous tab", @[K(left, cmd | option), K(UIKeyboardHIDUsageKeyboardOpenBracket, cmd | shift), K(grave, cmd | shift)]),
    ];
    NSArray* text = @[
        MLPC(0x24, @"+", @"lineStart", @"Start of the line", @[K(left, cmd)]),
        MLPC(0x23, @"+", @"lineEnd", @"End of the line", @[K(right, cmd)]),
        MLPC(0x24, @"c+", @"documentStart", @"Start of the document", @[K(up, cmd)]),
        MLPC(0x23, @"c+", @"documentEnd", @"End of the document", @[K(down, cmd)]),
        MLPC(0x25, @"c+", @"wordLeft", @"One word left", @[K(left, option)]),
        MLPC(0x27, @"c+", @"wordRight", @"One word right", @[K(right, option)]),
        MLPC(0x26, @"c+", @"paragraphUp", @"One paragraph up", @[K(up, option)]),
        MLPC(0x28, @"c+", @"paragraphDown", @"One paragraph down", @[K(down, option)]),
        MLPC(0x08, @"c", @"deleteWord", @"Delete the word before", @[K(backspace, option), K(backspace, cmd)]),
        MLPC(0x2E, @"c", @"deleteNextWord", @"Delete the word after", @[K(UIKeyboardHIDUsageKeyboardDeleteForward, option)]),
        MLPC(0x59, @"c", @"redo", @"Redo", @[K(UIKeyboardHIDUsageKeyboardZ, cmd | shift)]),
        MLFixed(@"language", @"Change the typing language", @"Press both and let go without another key. Keep Command down and press Shift again for the next language.", @"⌘⇧ alone"),
        MLFixed(@"globeEscape", @"Escape", @"For keyboards without an Esc key", @"Globe alone"),
    ];
    sGroups = @[@"In Sunward", @"Windows", @"Tabs", @"Text"];
    sByGroup = @{ sGroups[0]: sunward, sGroups[1]: windows, sGroups[2]: tabs, sGroups[3]: text };
    for (NSArray<MLShortcut*>* shortcuts in sByGroup.allValues) {
        for (MLShortcut* shortcut in shortcuts) {
            [shortcut load];
        }
    }
}

+ (NSMutableDictionary*)saved {
    return [[[NSUserDefaults standardUserDefaults] dictionaryForKey:kShortcutsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
}

+ (void)save:(NSDictionary*)value for:(NSString*)identifier {
    NSMutableDictionary* saved = [self saved];
    saved[identifier] = value;
    [[NSUserDefaults standardUserDefaults] setObject:saved forKey:kShortcutsKey];
    sByKeys = nil;
}

+ (NSArray<NSString*>*)groups {
    [self build];
    return sGroups;
}

+ (NSArray<MLShortcut*>*)shortcutsInGroup:(NSString*)group {
    [self build];
    return sByGroup[group];
}

+ (MLShortcut*)shortcutWithIdentifier:(NSString*)identifier {
    for (NSString* group in [self groups]) {
        for (MLShortcut* shortcut in sByGroup[group]) {
            if ([shortcut.identifier isEqualToString:identifier]) {
                return shortcut;
            }
        }
    }
    return nil;
}

+ (BOOL)isOn:(NSString*)identifier {
    return [self shortcutWithIdentifier:identifier].on;
}

+ (NSString*)labelFor:(NSString*)identifier {
    MLShortcut* shortcut = [self shortcutWithIdentifier:identifier];
    return shortcut.on ? shortcut.keys.firstObject.label : nil;
}

+ (MLShortcut*)shortcutForUsage:(UIKeyboardHIDUsage)usage modifiers:(UIKeyModifierFlags)modifiers extraShift:(BOOL*)extraShift {
    if (sByKeys == nil) {
        NSMutableDictionary* byKeys = [NSMutableDictionary dictionary];
        for (NSString* group in [self groups]) {
            for (MLShortcut* shortcut in sByGroup[group]) {
                for (MLKeys* keys in shortcut.on ? shortcut.keys : @[]) {
                    byKeys[(id)keys] = shortcut;
                }
            }
        }
        sByKeys = byKeys;
    }
    if (extraShift != NULL) {
        *extraShift = NO;
    }
    MLShortcut* exact = sByKeys[[MLKeys keysWithUsage:usage modifiers:modifiers]];
    if (exact != nil || !(modifiers & UIKeyModifierShift)) {
        return exact;
    }
    MLShortcut* without = sByKeys[[MLKeys keysWithUsage:usage modifiers:modifiers & ~UIKeyModifierShift]];
    if (without == nil || !without->_keepsShift) {
        return nil;
    }
    if (extraShift != NULL) {
        *extraShift = YES;
    }
    return without;
}

+ (MLShortcut*)ownerOfKeys:(MLKeys*)keys {
    for (NSString* group in [self groups]) {
        for (MLShortcut* shortcut in sByGroup[group]) {
            if ([shortcut.keys containsObject:keys]) {
                return shortcut;
            }
        }
    }
    return nil;
}

+ (BOOL)changed {
    return [self saved].count > 0;
}

+ (void)resetAll {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kShortcutsKey];
    sByKeys = nil;
    for (NSString* group in [self groups]) {
        for (MLShortcut* shortcut in sByGroup[group]) {
            [shortcut load];
        }
    }
}

#if !TARGET_OS_TV
+ (NSString*)inputForUsage:(UIKeyboardHIDUsage)usage {
    if (usage >= UIKeyboardHIDUsageKeyboardA && usage <= UIKeyboardHIDUsageKeyboardZ) {
        return [NSString stringWithFormat:@"%c", (char)('a' + (usage - UIKeyboardHIDUsageKeyboardA))];
    }
    if (usage >= UIKeyboardHIDUsageKeyboard1 && usage <= UIKeyboardHIDUsageKeyboard0) {
        return [NSString stringWithFormat:@"%ld", (long)(usage - UIKeyboardHIDUsageKeyboard1 + 1) % 10];
    }
    switch (usage) {
        case UIKeyboardHIDUsageKeyboardSpacebar: return @" ";
        case UIKeyboardHIDUsageKeyboardTab: return @"\t";
        case UIKeyboardHIDUsageKeyboardEscape: return UIKeyInputEscape;
        case UIKeyboardHIDUsageKeyboardPeriod: return @".";
        case UIKeyboardHIDUsageKeyboardSlash: return @"/";
        case UIKeyboardHIDUsageKeyboardComma: return @",";
        case UIKeyboardHIDUsageKeyboardOpenBracket: return @"[";
        case UIKeyboardHIDUsageKeyboardCloseBracket: return @"]";
        case UIKeyboardHIDUsageKeyboardGraveAccentAndTilde: return @"`";
        default: return nil;
    }
}

+ (UIKeyboardHIDUsage)usageForInput:(NSString*)input {
    if ([input isEqualToString:UIKeyInputLeftArrow]) return UIKeyboardHIDUsageKeyboardLeftArrow;
    if ([input isEqualToString:UIKeyInputRightArrow]) return UIKeyboardHIDUsageKeyboardRightArrow;
    if ([input isEqualToString:UIKeyInputUpArrow]) return UIKeyboardHIDUsageKeyboardUpArrow;
    if ([input isEqualToString:UIKeyInputDownArrow]) return UIKeyboardHIDUsageKeyboardDownArrow;
    for (NSInteger usage = UIKeyboardHIDUsageKeyboardA; usage <= UIKeyboardHIDUsageKeyboardSlash; usage++) {
        if ([[self inputForUsage:(UIKeyboardHIDUsage)usage] isEqualToString:input]) {
            return (UIKeyboardHIDUsage)usage;
        }
    }
    return (UIKeyboardHIDUsage)0;
}
#endif

@end
