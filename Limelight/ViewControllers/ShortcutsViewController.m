//
//  ShortcutsViewController.m
//  Moonlight
//

#import "ShortcutsViewController.h"
#import "KeyboardSupport.h"
#import "Shortcuts.h"
#import "../Utility/MLTheme.h"
#import <GameController/GameController.h>

static NSString* MLDeviceName(void) {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"iPad" : @"iPhone";
}

static UISwitch* MLMakeSwitch(BOOL on, NSString* label, void (^changed)(BOOL on)) {
    UISwitch* toggle = [[UISwitch alloc] init];
    toggle.on = on;
    toggle.onTintColor = MLAccentColor();
    toggle.accessibilityLabel = label;
    [toggle addAction:[UIAction actionWithHandler:^(UIAction* action) {
        MLHapticSelection();
        changed(((UISwitch*)action.sender).on);
    }] forControlEvents:UIControlEventValueChanged];
    return toggle;
}

#pragma mark - One shortcut

@interface MLShortcutViewController : UITableViewController
- (instancetype)initWithShortcut:(MLShortcut*)shortcut;
@end

typedef NS_ENUM(NSInteger, MLShortcutSection) {
    MLShortcutSectionOn = 0,
    MLShortcutSectionKeys,
    MLShortcutSectionReset,
    MLShortcutSectionCount
};

@implementation MLShortcutViewController {
    MLShortcut* _shortcut;
    BOOL _recording;
    // Why the last keys weren't taken
    NSString* _problem;
}

- (instancetype)initWithShortcut:(MLShortcut*)shortcut {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    _shortcut = shortcut;
    self.title = shortcut.title;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self becomeFirstResponder];
}

- (BOOL)canBecomeFirstResponder {
    return YES;
}

#pragma mark Recording

- (void)setRecording:(BOOL)recording {
    _recording = recording;
    if (recording) {
        _problem = nil;
        [self becomeFirstResponder];
    }
    [self.tableView reloadData];
}

- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    if (!_recording) {
        [super pressesBegan:presses withEvent:event];
        return;
    }
    for (UIPress* press in presses) {
        MLKeys* keys = press.key != nil ? [KeyboardSupport keysForKey:press.key] : nil;
        if (keys != nil) {
            [self record:keys];
            return;
        }
    }
}

- (void)record:(MLKeys*)keys {
    if (!keys.usable) {
        _problem = @"Hold Command, Control or Option with a key, or press an F key. Command+Tab always switches windows.";
        [self.tableView reloadData];
        return;
    }
    MLShortcut* owner = [MLShortcuts ownerOfKeys:keys];
    if (owner == nil || owner == _shortcut) {
        if (owner == nil) {
            _shortcut.keys = [_shortcut.keys arrayByAddingObject:keys];
        }
        MLHapticSelection();
        [self setRecording:NO];
        return;
    }
    
    [self setRecording:NO];
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%@ is already used", keys.label]
                                                                   message:[NSString stringWithFormat:@"It's for \"%@\". Use it for \"%@\" instead?", owner.title, _shortcut.title]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction* action) {
        [self becomeFirstResponder];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Use here" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        NSMutableArray* others = [owner.keys mutableCopy];
        [others removeObject:keys];
        owner.keys = others;
        self->_shortcut.keys = [self->_shortcut.keys arrayByAddingObject:keys];
        [self.tableView reloadData];
        [self becomeFirstResponder];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _shortcut.changed ? MLShortcutSectionCount : MLShortcutSectionReset;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section != MLShortcutSectionKeys) {
        return 1;
    }
    return _shortcut.fixed ? 1 : _shortcut.keys.count + 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == MLShortcutSectionKeys ? @"Keys" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == MLShortcutSectionOn) {
        return _shortcut.action >= 0 ? nil : @"When it's off, the PC gets the keys as they are, with Command as Ctrl.";
    }
    if (section != MLShortcutSectionKeys) {
        return nil;
    }
    if (_shortcut.fixed) {
        return @"These keys can't be changed.";
    }
    if (_problem != nil) {
        return _problem;
    }
    for (MLKeys* keys in _shortcut.keys) {
        if ([KeyboardSupport deviceKeepsKeys:keys]) {
            return [NSString stringWithFormat:@"This %@ keeps %@ for itself, unless it's locked to Sunward. Add other keys, or see \"Cmd+Tab on the PC\" in the settings.", MLDeviceName(), keys.label];
        }
    }
    return _shortcut.keys.count > 0 ? @"Swipe left on keys to remove them." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = MLCardColor();
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.textProperties.color = MLTextColor();
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.imageProperties.tintColor = MLSecondaryTextColor();
    
    if (indexPath.section == MLShortcutSectionOn) {
        content.text = @"Use this shortcut";
        content.secondaryText = _shortcut.detail;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        __weak typeof(self) weakSelf = self;
        MLShortcut* shortcut = _shortcut;
        cell.accessoryView = MLMakeSwitch(_shortcut.on, _shortcut.title, ^(BOOL on) {
            shortcut.on = on;
            // After the switch has moved
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf.tableView reloadData];
            });
        });
    }
    else if (indexPath.section == MLShortcutSectionReset) {
        content.text = @"Reset to the original";
        content.textProperties.color = MLErrorColor();
        content.textProperties.alignment = UIListContentTextAlignmentCenter;
    }
    else if (_shortcut.fixed) {
        content.text = _shortcut.keysLabel;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    else if (indexPath.row < _shortcut.keys.count) {
        MLKeys* keys = _shortcut.keys[indexPath.row];
        content.text = keys.label;
        cell.accessibilityLabel = keys.spokenLabel;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    else {
        content.text = _recording ? @"Press the new keys…" : @"Add keys";
        content.secondaryText = _recording ? @"Tap here to cancel" : nil;
        content.textProperties.color = MLAccentColor();
        content.image = [UIImage systemImageNamed:_recording ? @"keyboard" : @"plus.circle"];
        content.imageProperties.tintColor = MLAccentColor();
    }
    cell.contentConfiguration = content;
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == MLShortcutSectionKeys && !_shortcut.fixed && indexPath.row < _shortcut.keys.count;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    NSMutableArray* keys = [_shortcut.keys mutableCopy];
    [keys removeObjectAtIndex:indexPath.row];
    _shortcut.keys = keys;
    [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == MLShortcutSectionReset) {
        MLHapticSelection();
        [_shortcut reset];
        [self setRecording:NO];
    }
    else if (indexPath.section == MLShortcutSectionKeys && !_shortcut.fixed && indexPath.row == _shortcut.keys.count) {
        MLHapticTap();
        [self setRecording:!_recording];
    }
}

@end

#pragma mark - All shortcuts

@implementation ShortcutsViewController {
    NSArray<NSString*>* _groups;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Keyboard shortcuts";
    _groups = [MLShortcuts groups];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

// What iOS does with the keyboard itself, the way this device is set up
- (NSArray<NSArray<NSString*>*>*)deviceKeys {
    NSString* command = KeyboardSupport.commandControlSwapped ? @"⌃" : @"⌘";
    NSMutableArray* rows = [NSMutableArray array];
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        [rows addObject:@[@"Home Screen", @"Globe+H"]];
    }
    else {
        [rows addObject:@[@"Home Screen", [command stringByAppendingString:@"H"]]];
    }
    [rows addObject:@[[@"Switch apps on this " stringByAppendingString:MLDeviceName()], [command stringByAppendingString:@"Tab"]]];
    [rows addObject:@[[@"Search this " stringByAppendingString:MLDeviceName()], [command stringByAppendingString:@"Space"]]];
    return rows;
}

// Sections: Mac shortcuts on or off, the groups, the device's own, reset
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _groups.count + 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0 || section == _groups.count + 2) {
        return 1;
    }
    return section <= _groups.count ? [MLShortcuts shortcutsInGroup:_groups[section - 1]].count : [self deviceKeys].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0 || section == _groups.count + 2) {
        return nil;
    }
    return section <= _groups.count ? _groups[section - 1] : [@"Kept by this " stringByAppendingString:MLDeviceName()];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) {
        NSString* saved = [NSString stringWithFormat:@"Tap a shortcut to change its keys or turn it off. Changes are saved on this %@ only. Your other devices keep their own.", MLDeviceName()];
        return GCKeyboard.coalescedKeyboard != nil ? saved : [saved stringByAppendingFormat:@" Connect a keyboard to this %@ to use them.", MLDeviceName()];
    }
    if (section == _groups.count + 1) {
        return @"Sunward can't change these.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = MLCardColor();
    NSInteger section = indexPath.section;
    
    if (section == 0) {
        UIListContentConfiguration* content = [cell defaultContentConfiguration];
        content.text = @"Mac shortcuts on the PC";
        content.secondaryText = @"Command works as Ctrl. When off, Command is the Windows key and only the shortcuts of Sunward itself work.";
        content.textProperties.color = MLTextColor();
        content.secondaryTextProperties.color = MLSecondaryTextColor();
        content.textToSecondaryTextVerticalPadding = 3;
        cell.contentConfiguration = content;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        __weak typeof(self) weakSelf = self;
        cell.accessoryView = MLMakeSwitch(KeyboardSupport.macShortcuts, content.text, ^(BOOL on) {
            KeyboardSupport.macShortcuts = on;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf.tableView reloadData];
            });
        });
        return cell;
    }
    
    if (section == _groups.count + 2) {
        UIListContentConfiguration* content = [cell defaultContentConfiguration];
        content.text = @"Reset all shortcuts";
        content.textProperties.color = [MLShortcuts changed] ? MLErrorColor() : MLMutedTextColor();
        content.textProperties.alignment = UIListContentTextAlignmentCenter;
        cell.contentConfiguration = content;
        return cell;
    }
    
    UIListContentConfiguration* content = [UIListContentConfiguration valueCellConfiguration];
    content.prefersSideBySideTextAndSecondaryText = YES;
    content.textProperties.color = MLTextColor();
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    if (section > _groups.count) {
        NSArray<NSString*>* row = [self deviceKeys][indexPath.row];
        content.text = row[0];
        content.secondaryText = row[1];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    else {
        MLShortcut* shortcut = [MLShortcuts shortcutsInGroup:_groups[section - 1]][indexPath.row];
        BOOL works = shortcut.action >= 0 || KeyboardSupport.macShortcuts || [shortcut.identifier isEqualToString:@"globeEscape"];
        content.text = shortcut.title;
        content.secondaryText = shortcut.on ? shortcut.keysLabel : @"Off";
        if (shortcut.on && shortcut.keys.count > 0) {
            cell.accessibilityLabel = shortcut.title;
            cell.accessibilityValue = [[shortcut.keys valueForKey:@"spokenLabel"] componentsJoinedByString:@", or "];
        }
        if (!shortcut.on || !works) {
            content.textProperties.color = MLMutedTextColor();
            content.secondaryTextProperties.color = MLMutedTextColor();
        }
        else if (shortcut.changed) {
            content.secondaryTextProperties.color = MLAccentColor();
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    cell.contentConfiguration = content;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSInteger section = indexPath.section;
    if (section >= 1 && section <= _groups.count) {
        MLShortcut* shortcut = [MLShortcuts shortcutsInGroup:_groups[section - 1]][indexPath.row];
        [self.navigationController pushViewController:[[MLShortcutViewController alloc] initWithShortcut:shortcut] animated:YES];
    }
    else if (section == _groups.count + 2 && [MLShortcuts changed]) {
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Reset all shortcuts?"
                                                                       message:@"Every shortcut gets its original keys back and is turned on."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
            [MLShortcuts resetAll];
            [self.tableView reloadData];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

@end
