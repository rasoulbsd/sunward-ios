//
//  SettingsViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/27/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "../Utility/MLTheme.h"
#import "SettingsViewController.h"
#import <objc/runtime.h>
#import "RelativeTouchHandler.h"
#import "KeyboardSupport.h"
#import "AbsoluteTouchHandler.h"
#import "StreamMenu.h"
#import "DeviceStatusView.h"
#import "PictureInPicture.h"
#import "ShortcutsViewController.h"
#import "TemporarySettings.h"
#import "DataManager.h"
#import "Utils.h"
#import "DisplayOptions.h"
#import "Tailnet.h"

#import <VideoToolbox/VideoToolbox.h>
#import <AVFoundation/AVFoundation.h>
@import Network;

#pragma mark - Trackpad gesture settings

typedef void (^MLChoiceHandler)(NSInteger choice);

// A simple checkmark list for picking one option
@interface MLChoiceViewController : UITableViewController
- (instancetype)initWithTitle:(NSString*)title options:(NSArray<NSString*>*)options selected:(NSInteger)selected handler:(MLChoiceHandler)handler;
// Shown under each option
@property (nonatomic) NSArray<NSString*>* details;
@property (nonatomic) NSString* footer;
@end

@implementation MLChoiceViewController {
    NSArray<NSString*>* _options;
    NSInteger _selected;
    MLChoiceHandler _handler;
}

- (instancetype)initWithTitle:(NSString*)title options:(NSArray<NSString*>*)options selected:(NSInteger)selected handler:(MLChoiceHandler)handler {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = title;
    _options = options;
    _selected = selected;
    _handler = handler;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _options.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"choice"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"choice"];
    }
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = _options[indexPath.row];
    content.textProperties.color = MLTextColor();
    content.secondaryText = indexPath.row < _details.count ? _details[indexPath.row] : nil;
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.textToSecondaryTextVerticalPadding = 3;
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    cell.accessoryType = indexPath.row == _selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    _selected = indexPath.row;
    MLHapticSelection();
    if (_handler) {
        _handler(_selected);
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end

// Numbered steps for things only the user can do
@interface MLGuideViewController : UITableViewController
// Each section has "title", "rows" and "footer"
- (instancetype)initWithTitle:(NSString*)title sections:(NSArray<NSDictionary*>*)sections;
// Guided Access, the only thing that stops iPadOS from acting on its own shortcuts and
// trackpad swipes during a stream
+ (instancetype)lockGuide;
// Going to another app and back
+ (instancetype)leaveGuide;
@end

@implementation MLGuideViewController {
    NSArray<NSDictionary*>* _sections;
}

- (instancetype)initWithTitle:(NSString*)title sections:(NSArray<NSDictionary*>*)sections {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = title;
    _sections = sections;
    return self;
}

+ (instancetype)leaveGuide {
    return [[self alloc] initWithTitle:@"iPad and PC" sections:@[
        @{ @"title": @"From the PC to the iPad",
           @"rows": @[ @"Press Globe+H for the Home Screen.",
                       @"Or swipe up from the bottom edge. Swipe twice if the first one only shows the bar.",
                       @"Or press Ctrl+Option+Shift+H, or choose Go to iPad in the round menu. One swipe is then enough." ],
           @"footer": @"The stream stays connected, the way you set it under \"When you switch apps\"." },
        @{ @"title": @"Back to the PC",
           @"rows": @[ @"Press Cmd+Tab and pick Sunward. If you swapped Command and Control on the iPad, press Control+Tab.",
                       @"Or tap the small window, or the Sunward icon." ],
           @"footer": @"With the two keys swapped, Control+Tab goes both ways, and Cmd+Tab switches windows on the PC." },
        @{ @"title": @"If the iPad is locked",
           @"rows": @[ @"Press the top button three times quickly.",
                       @"Enter your passcode, or use Face ID or Touch ID.",
                       @"Tap End in the top corner." ] },
    ]];
}

+ (instancetype)lockGuide {
    return [[self alloc] initWithTitle:@"Full iPad Lock" sections:@[
        @{ @"title": @"Set up once",
           @"rows": @[ @"Open the iPad's Settings, then Accessibility, then Guided Access.",
                       @"Turn on Guided Access and set a passcode. You can also turn on Face ID or Touch ID there." ],
           @"footer": @"iPadOS acts on shortcuts like Cmd+Space and on three-finger trackpad swipes before any app sees them. Guided Access turns them off. For desktops and Task View on the PC, hold Option and swipe with two fingers. For Cmd+Tab, also set up \"Cmd+Tab on the PC\" in the settings." },
        @{ @"title": @"Lock",
           @"rows": @[ @"Start a stream and press the top button (or the Home button) three times quickly.",
                       @"The first time, keep Touch and Keyboards on under Options, then tap Start." ],
           @"footer": @"Or tell Siri: \"Turn on Guided Access\"." },
        @{ @"title": @"Unlock",
           @"rows": @[ @"Press the same button three times quickly.",
                       @"Enter your passcode, or use Face ID or Touch ID.",
                       @"Tap End in the top corner." ],
           @"footer": @"Ctrl+Option+Shift+Z frees the pointer but leaves the iPad locked. Only the button ends the lock, because Apple doesn't let apps do it." },
        @{ @"title": @"Lock automatically",
           @"rows": @[ @"In the Shortcuts app, open Automation and add a new one.",
                       @"Choose App, pick Sunward, then Is Opened and Run Immediately.",
                       @"Search for the Guided Access action and choose to start it." ],
           @"footer": @"Opening Sunward then locks the iPad by itself, so you always need the button to leave." },
    ]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.tableView.allowsSelection = NO;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [_sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"title"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"step"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"step"];
    }
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = _sections[indexPath.section][@"rows"][indexPath.row];
    content.textProperties.color = MLTextColor();
    content.image = [UIImage systemImageNamed:[NSString stringWithFormat:@"%ld.circle.fill", (long)indexPath.row + 1]];
    content.imageProperties.tintColor = MLSecondaryTextColor();
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    return cell;
}

@end

// How to get Cmd+Tab and Cmd+Space to the PC without locking the iPad
@interface MLCommandTabViewController : UITableViewController
@end

typedef NS_ENUM(NSInteger, MLSetupState) {
    MLSetupStateOpen,    // Not done, or it can't be told
    MLSetupStateDone,
    MLSetupStateProblem,
};

// Everything that needs a permission or a step in iOS, on one page. Asks for what an app
// can ask for, and shows what's done already.
@interface MLSetupViewController : UITableViewController
@end

@implementation MLCommandTabViewController {
    NSArray<NSString*>* _steps;
    // Pressing Command here tells whether the iPad swaps the keys
    NSString* _checkText;
    NSString* _checkSymbol;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Cmd+Tab on the PC";
    _steps = @[ @"Open the iPad's Settings, then General, then Keyboard, then Hardware Keyboard, then Modifier Keys.",
                @"Set Command Key to Control, and Control Key to Command.",
                @"Come back here and press the Command key. The switch above turns on by itself." ];
    _checkText = @"Press the Command key to check";
    _checkSymbol = @"keyboard";
    return self;
}

- (BOOL)canBecomeFirstResponder {
    return YES;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self becomeFirstResponder];
}

- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)event {
    for (UIPress* press in presses) {
        BOOL control = NO;
        if (press.key != nil && [KeyboardSupport isCommandOrControl:press.key control:&control]) {
            // Command arriving as Control means the iPad swaps them
            KeyboardSupport.commandControlSwapped = control;
            _checkText = control ? @"Ready: Cmd+Tab goes to the PC" : @"The iPad still keeps Cmd+Tab: follow the steps below";
            _checkSymbol = control ? @"checkmark.circle.fill" : @"exclamationmark.triangle";
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
            return;
        }
    }
    [super pressesBegan:presses withEvent:event];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.tableView.allowsSelection = NO;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : _steps.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? nil : @"How to swap them";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 0 ?
        @"iPadOS keeps Cmd+Tab and Cmd+Space for itself, but it leaves Control to apps. With the two keys swapped, pressing Cmd+Tab switches windows on the PC. Sunward swaps them back, so every other shortcut stays where it is." :
        @"The swap applies to the whole iPad: in other apps, the Control key then does what Command did, so Control+Tab switches iPad apps. If you type in more than one language, Cmd+Space may switch the language instead.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.textProperties.color = MLTextColor();
    content.imageProperties.tintColor = MLSecondaryTextColor();
    if (indexPath.section == 0 && indexPath.row == 1) {
        content.text = _checkText;
        content.image = [UIImage systemImageNamed:_checkSymbol];
    }
    else if (indexPath.section == 0) {
        content.text = @"Command and Control are swapped";
        content.image = [UIImage systemImageNamed:@"command"];
        UISwitch* toggle = [[UISwitch alloc] init];
        toggle.on = KeyboardSupport.commandControlSwapped;
        toggle.onTintColor = MLAccentColor();
        toggle.accessibilityLabel = content.text;
        [toggle addAction:[UIAction actionWithHandler:^(UIAction* action) {
            MLHapticSelection();
            KeyboardSupport.commandControlSwapped = ((UISwitch*)action.sender).on;
        }] forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    }
    else {
        content.text = _steps[indexPath.row];
        content.image = [UIImage systemImageNamed:[NSString stringWithFormat:@"%ld.circle.fill", (long)indexPath.row + 1]];
    }
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    return cell;
}

@end

@implementation MLSetupViewController {
    nw_browser_t _browser;
    MLSetupState _localNetwork;
    NSArray<NSDictionary*>* _sections;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Set up Sunward";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem.tintColor = MLAccentColor(); // iOS 26 ignores the bar's color here
    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    // Back from the iPad's settings, or from a permission question
    [center addObserver:self selector:@selector(checkAgain) name:UIApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(refresh) name:MLTailnetChangedNotification object:nil];
    [center addObserver:self selector:@selector(refresh) name:UIAccessibilityGuidedAccessStatusDidChangeNotification object:nil];
    [self refresh];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self checkAgain];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self stopBrowser];
}

- (void)dealloc {
    [self stopBrowser];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)stopBrowser {
    if (_browser != nil) {
        nw_browser_cancel(_browser);
        _browser = nil;
    }
}

// Looking for PCs is what makes iOS ask about the local network. There's no way to read
// the answer, but the search fails with "policy denied" when it was no.
- (void)checkAgain {
    [self stopBrowser];
    nw_browser_t browser = nw_browser_create(nw_browse_descriptor_create_bonjour_service("_nvstream._tcp", NULL), nw_parameters_create());
    _browser = browser;
    nw_browser_set_queue(browser, dispatch_get_main_queue());
    __weak typeof(self) weakSelf = self;
    nw_browser_set_state_changed_handler(browser, ^(nw_browser_state_t state, nw_error_t error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_browser != browser) {
            return;
        }
        const int policyDenied = -65570; // kDNSServiceErr_PolicyDenied
        if (error != nil && nw_error_get_error_domain(error) == nw_error_domain_dns && nw_error_get_error_code(error) == policyDenied) {
            strongSelf->_localNetwork = MLSetupStateProblem;
        }
        else if (state == nw_browser_state_ready) {
            strongSelf->_localNetwork = MLSetupStateDone;
        }
        else {
            return;
        }
        [strongSelf refresh];
    });
    nw_browser_start(browser);
    [self refresh];
}

- (NSDictionary*)rowWithTitle:(NSString*)title detail:(NSString*)detail symbol:(NSString*)symbol state:(MLSetupState)state tapped:(void (^)(void))tapped {
    return @{ @"title": title, @"detail": detail, @"symbol": symbol, @"state": @(state), @"tapped": [tapped copy] };
}

- (void)refresh {
    __weak typeof(self) weakSelf = self;
    void (^openSettings)(void) = ^{
        [[UIApplication sharedApplication] openURL:[NSURL URLWithString:UIApplicationOpenSettingsURLString] options:@{} completionHandler:nil];
    };
    void (^push)(UIViewController*) = ^(UIViewController* page) {
        [weakSelf.navigationController pushViewController:page animated:YES];
    };
    BOOL iPad = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad;
    
    NSString* networkDetail = _localNetwork == MLSetupStateProblem ? @"Off, so Sunward can't find your PC. Tap, then turn on Local Network." :
        _localNetwork == MLSetupStateDone ? @"Sunward can find PCs on your Wi-Fi" : @"To find PCs on your Wi-Fi. Choose Allow when asked.";
    NSMutableArray* sections = [NSMutableArray array];
    [sections addObject:@{ @"title": @"Permissions", @"rows": @[
        [self rowWithTitle:@"Local network" detail:networkDetail symbol:@"wifi" state:_localNetwork tapped:^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_localNetwork == MLSetupStateOpen) {
                [strongSelf checkAgain];
            }
            else {
                openSettings();
            }
        }],
        [self rowWithTitle:@"Clipboard" detail:@"After you first use \"Type clipboard\", set Paste from Other Apps to Allow here, so it stops asking" symbol:@"doc.on.clipboard" state:MLSetupStateOpen tapped:openSettings],
    ] }];
    if (iPad) {
        BOOL locked = UIAccessibilityIsGuidedAccessEnabled();
        BOOL swapped = KeyboardSupport.commandControlSwapped;
        [sections addObject:@{ @"title": @"Keyboard and trackpad", @"rows": @[
            [self rowWithTitle:@"Cmd+Tab on the PC" detail:swapped ? @"Cmd+Tab and Cmd+Space go to the PC" : @"Swap two keys once, then press Command to check" symbol:@"command" state:swapped ? MLSetupStateDone : MLSetupStateOpen tapped:^{
                push([[MLCommandTabViewController alloc] init]);
            }],
            [self rowWithTitle:@"Between the iPad and the PC" detail:@"The keys for leaving a stream and coming back" symbol:@"arrow.left.arrow.right" state:MLSetupStateOpen tapped:^{
                push([MLGuideViewController leaveGuide]);
            }],
            [self rowWithTitle:@"Full iPad lock" detail:locked ? @"Locked now. Tap to see how to unlock." : @"Optional. Keeps every key and swipe in the stream." symbol:@"lock" state:locked ? MLSetupStateDone : MLSetupStateOpen tapped:^{
                push([MLGuideViewController lockGuide]);
            }],
        ], @"footer": @"Apple doesn't let apps change these, so each page has the steps." }];
    }
    BOOL connected = MLTailnet.state == MLTailnetStateConnected;
    [sections addObject:@{ @"title": @"Away from home", @"rows": @[
        [self rowWithTitle:@"Tailscale" detail:connected ? @"Connected" : @"Optional. Reach your PC from anywhere." symbol:@"network" state:connected ? MLSetupStateDone : MLSetupStateOpen tapped:^{
            push([[TailnetViewController alloc] init]);
        }],
    ], @"footer": @"You can open this page again from Settings." }];
    _sections = sections;
    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [_sections[section][@"rows"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section][@"title"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"setup"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"setup"];
    }
    NSDictionary* row = _sections[indexPath.section][@"rows"][indexPath.row];
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = row[@"title"];
    content.textProperties.color = MLTextColor();
    content.secondaryText = row[@"detail"];
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.textToSecondaryTextVerticalPadding = 3;
    content.image = [UIImage systemImageNamed:row[@"symbol"]];
    content.imageProperties.tintColor = MLSecondaryTextColor();
    cell.contentConfiguration = content;
    cell.backgroundColor = MLCardColor();
    
    MLSetupState state = (MLSetupState)[row[@"state"] integerValue];
    if (state == MLSetupStateOpen) {
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    else {
        BOOL done = state == MLSetupStateDone;
        UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:done ? @"checkmark.circle.fill" : @"exclamationmark.triangle.fill"]];
        icon.tintColor = done ? MLAccentColor() : MLErrorColor();
        icon.isAccessibilityElement = YES;
        icon.accessibilityLabel = done ? @"Done" : @"Needs attention";
        cell.accessoryView = icon;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    void (^tapped)(void) = _sections[indexPath.section][@"rows"][indexPath.row][@"tapped"];
    tapped();
}

@end

// Rows of the Keyboard & Stream section (also the tags of their switches)
typedef NS_ENUM(NSInteger, MLKeyboardRow) {
    MLKeyboardRowShortcuts = 100,
    MLKeyboardRowMenuButton,
    // iPad only
    MLKeyboardRowOptionSwipe,
    MLKeyboardRowLock,
    MLKeyboardRowLockReminder,
};

typedef NS_ENUM(NSInteger, MLTrackpadSection) {
    MLTrackpadSectionPointer = 0,
    MLTrackpadSectionPinch,
    MLTrackpadSectionTaps,
    MLTrackpadSectionThreeFinger,
    MLTrackpadSectionFourFinger,
    MLTrackpadSectionKeyboard,
    MLTrackpadSectionReset,
    MLTrackpadSectionCount
};

typedef NS_ENUM(NSInteger, MLPointerRow) {
    MLPointerRowPointerSpeed = 0,
    MLPointerRowScrollSpeed,
    MLPointerRowNaturalScrolling,
    MLPointerRowInertia,
    MLPointerRowHorizontal,
    MLPointerRowAcceleration,
    MLPointerRowTapToDrag,
    MLPointerRowThreeFingerDrag,
    MLPointerRowHaptics,
    MLPointerRowCount
};

@interface MLTrackpadSettingsViewController : UITableViewController
@end

@implementation MLTrackpadSettingsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Trackpad & Keyboard";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem.tintColor = MLAccentColor(); // iOS 26 ignores the bar's color here
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSArray<NSNumber*>*)gesturesForSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionTaps:
            return @[@(MLTrackpadGestureTwoFingerTap), @(MLTrackpadGestureTwoFingerDoubleTap),
                     @(MLTrackpadGestureThreeFingerTap), @(MLTrackpadGestureFourFingerTap)];
        case MLTrackpadSectionThreeFinger:
            return @[@(MLTrackpadGestureThreeFingerSwipeLeft), @(MLTrackpadGestureThreeFingerSwipeRight),
                     @(MLTrackpadGestureThreeFingerSwipeUp), @(MLTrackpadGestureThreeFingerSwipeDown)];
        case MLTrackpadSectionFourFinger:
            return @[@(MLTrackpadGestureFourFingerSwipeLeft), @(MLTrackpadGestureFourFingerSwipeRight),
                     @(MLTrackpadGestureFourFingerSwipeUp), @(MLTrackpadGestureFourFingerSwipeDown)];
        default:
            return @[];
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MLTrackpadSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer: return MLPointerRowCount;
        case MLTrackpadSectionPinch: return 1;
        case MLTrackpadSectionKeyboard: return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? 5 : 2;
        case MLTrackpadSectionReset: return 1;
        default: return [self gesturesForSection:section].count;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer: return @"Point & Scroll";
        case MLTrackpadSectionPinch: return @"Zoom";
        case MLTrackpadSectionTaps: return @"Taps";
        case MLTrackpadSectionThreeFinger: return @"Three-Finger Swipes";
        case MLTrackpadSectionFourFinger: return @"Four-Finger Swipes";
        case MLTrackpadSectionKeyboard: return @"Keyboard & Stream";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case MLTrackpadSectionPointer:
            return @"One finger moves the pointer. Tap to click, touch and hold to drag. Two fingers scroll.";
        case MLTrackpadSectionPinch:
            return @"Pinch to zoom, and keep both fingers down to move the picture. Double-tap with two fingers to reset. On the iPad keyboard's trackpad, pinch, then move the picture with two fingers.";
        case MLTrackpadSectionThreeFinger:
            return MLTrackpadSettings.threeFingerDrag ? @"Three-finger swipes are off while three-finger drag is on." : nil;
        case MLTrackpadSectionFourFinger:
            return @"These swipes are for the screen. iPadOS keeps them to itself on the iPad keyboard's trackpad, so hold Option and swipe with two fingers there. With Option+Shift it does the three-finger swipes.";
        case MLTrackpadSectionKeyboard:
            return @"During a stream the mouse and keyboard stay in the stream. Keyboard shortcuts has the full list, and lets you change the keys.";
        default:
            return nil;
    }
}

- (void)styleCell:(UITableViewCell*)cell {
    cell.backgroundColor = MLCardColor();
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    for (UIView* view in [cell.contentView.subviews copy]) {
        if (view.tag == 0x51) {
            [view removeFromSuperview];
        }
    }
}

- (UITableViewCell*)switchCellWithTitle:(NSString*)title symbol:(NSString*)symbol on:(BOOL)on tag:(NSInteger)tag {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"switch"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"switch"];
    }
    [self styleCell:cell];
    UIListContentConfiguration* content = [cell defaultContentConfiguration];
    content.text = title;
    content.textProperties.color = MLTextColor();
    content.image = [UIImage systemImageNamed:symbol];
    content.imageProperties.tintColor = MLSecondaryTextColor();
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UISwitch* toggle = [[UISwitch alloc] init];
    toggle.on = on;
    toggle.onTintColor = MLAccentColor();
    toggle.tag = tag;
    [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (UITableViewCell*)sliderCellWithTitle:(NSString*)title value:(float)value tag:(NSInteger)tag {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"slider"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"slider"];
    }
    [self styleCell:cell];
    cell.contentConfiguration = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UILabel* label = [[UILabel alloc] init];
    label.tag = 0x51;
    label.text = [NSString stringWithFormat:@"%@  %.1f×", title, value];
    label.textColor = MLTextColor();
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.translatesAutoresizingMaskIntoConstraints = NO;

    UISlider* slider = [[UISlider alloc] init];
    slider.tag = 0x51;
    slider.minimumValue = 0.5;
    slider.maximumValue = 3.0;
    slider.value = value;
    slider.minimumTrackTintColor = MLAccentColor();
    slider.translatesAutoresizingMaskIntoConstraints = NO;
    slider.accessibilityLabel = title;
    objc_setAssociatedObject(slider, "label", label, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slider, "title", title, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(slider, "kind", @(tag), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];

    [cell.contentView addSubview:label];
    [cell.contentView addSubview:slider];
    UILayoutGuide* margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [label.topAnchor constraintEqualToAnchor:margins.topAnchor],
        [label.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [label.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [slider.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:8],
        [slider.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [slider.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [slider.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor],
    ]];
    return cell;
}

- (UITableViewCell*)valueCellWithTitle:(NSString*)title value:(NSString*)value symbol:(NSString*)symbol {
    UITableViewCell* cell = [self.tableView dequeueReusableCellWithIdentifier:@"value"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"value"];
    }
    [self styleCell:cell];
    UIListContentConfiguration* content = [UIListContentConfiguration valueCellConfiguration];
    content.text = title;
    content.textProperties.color = MLTextColor();
    content.secondaryText = value;
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.image = [UIImage systemImageNamed:symbol];
    content.imageProperties.tintColor = MLSecondaryTextColor();
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (indexPath.section) {
        case MLTrackpadSectionPointer:
            switch (indexPath.row) {
                case MLPointerRowPointerSpeed:
                    return [self sliderCellWithTitle:@"Pointer speed" value:MLTrackpadSettings.pointerSpeed tag:MLPointerRowPointerSpeed];
                case MLPointerRowScrollSpeed:
                    return [self sliderCellWithTitle:@"Scroll speed" value:MLTrackpadSettings.scrollSpeed tag:MLPointerRowScrollSpeed];
                case MLPointerRowNaturalScrolling:
                    return [self switchCellWithTitle:@"Natural scrolling" symbol:@"arrow.up.arrow.down" on:MLTrackpadSettings.naturalScrolling tag:indexPath.row];
                case MLPointerRowInertia:
                    return [self switchCellWithTitle:@"Momentum scrolling" symbol:@"wind" on:MLTrackpadSettings.inertialScrolling tag:indexPath.row];
                case MLPointerRowHorizontal:
                    return [self switchCellWithTitle:@"Horizontal scrolling" symbol:@"arrow.left.arrow.right" on:MLTrackpadSettings.horizontalScrolling tag:indexPath.row];
                case MLPointerRowAcceleration:
                    return [self switchCellWithTitle:@"Pointer acceleration" symbol:@"speedometer" on:MLTrackpadSettings.pointerAcceleration tag:indexPath.row];
                case MLPointerRowTapToDrag:
                    return [self switchCellWithTitle:@"Double-tap and hold to drag" symbol:@"hand.draw" on:MLTrackpadSettings.tapToDrag tag:indexPath.row];
                case MLPointerRowThreeFingerDrag:
                    return [self switchCellWithTitle:@"Three-finger drag" symbol:@"hand.point.up.left.and.text" on:MLTrackpadSettings.threeFingerDrag tag:indexPath.row];
                default:
                    return [self switchCellWithTitle:@"Haptic feedback" symbol:@"iphone.radiowaves.left.and.right" on:MLTrackpadSettings.gestureHaptics tag:indexPath.row];
            }
        case MLTrackpadSectionPinch:
            return [self valueCellWithTitle:@"Pinch with two fingers"
                                      value:[MLTrackpadSettings nameForPinchMode:MLTrackpadSettings.pinchMode]
                                     symbol:@"arrow.up.left.and.arrow.down.right"];
        case MLTrackpadSectionKeyboard:
            switch (MLKeyboardRowShortcuts + indexPath.row) {
                case MLKeyboardRowShortcuts:
                    return [self valueCellWithTitle:@"Keyboard shortcuts" value:KeyboardSupport.macShortcuts ? nil : @"Mac shortcuts off" symbol:@"keyboard"];
                case MLKeyboardRowMenuButton:
                    return [self switchCellWithTitle:@"Round menu button during a stream" symbol:@"slider.horizontal.3" on:MLStreamMenu.showsButton tag:MLKeyboardRowMenuButton];
                case MLKeyboardRowOptionSwipe:
                    return [self switchCellWithTitle:@"Option + two-finger swipe" symbol:@"option" on:MLTrackpadSettings.optionSwipe tag:MLKeyboardRowOptionSwipe];
                case MLKeyboardRowLock:
                    return [self valueCellWithTitle:@"Full iPad lock" value:UIAccessibilityIsGuidedAccessEnabled() ? @"On" : @"How to" symbol:@"lock"];
                default:
                    return [self switchCellWithTitle:@"Remind me to lock the iPad" symbol:@"bell" on:MLStreamMenu.remindsToLock tag:MLKeyboardRowLockReminder];
            }
        case MLTrackpadSectionReset: {
            UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"reset"];
            if (cell == nil) {
                cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"reset"];
            }
            [self styleCell:cell];
            UIListContentConfiguration* content = [cell defaultContentConfiguration];
            content.text = @"Reset to Defaults";
            content.textProperties.color = MLErrorColor();
            content.textProperties.alignment = UIListContentTextAlignmentCenter;
            cell.contentConfiguration = content;
            return cell;
        }
        default: {
            MLTrackpadGesture gesture = (MLTrackpadGesture)[[self gesturesForSection:indexPath.section][indexPath.row] integerValue];
            UITableViewCell* cell = [self valueCellWithTitle:[MLTrackpadSettings nameForGesture:gesture]
                                                       value:[MLTrackpadSettings nameForAction:[MLTrackpadSettings actionForGesture:gesture]]
                                                      symbol:[MLTrackpadSettings symbolForGesture:gesture]];
            if (indexPath.section == MLTrackpadSectionThreeFinger && MLTrackpadSettings.threeFingerDrag) {
                cell.contentView.alpha = 0.4;
                cell.userInteractionEnabled = NO;
            }
            else {
                cell.contentView.alpha = 1.0;
                cell.userInteractionEnabled = YES;
            }
            return cell;
        }
    }
}

- (void)switchChanged:(UISwitch*)sender {
    MLHapticSelection();
    switch (sender.tag) {
        case MLPointerRowNaturalScrolling: MLTrackpadSettings.naturalScrolling = sender.on; break;
        case MLPointerRowInertia: MLTrackpadSettings.inertialScrolling = sender.on; break;
        case MLPointerRowHorizontal: MLTrackpadSettings.horizontalScrolling = sender.on; break;
        case MLPointerRowAcceleration: MLTrackpadSettings.pointerAcceleration = sender.on; break;
        case MLPointerRowTapToDrag: MLTrackpadSettings.tapToDrag = sender.on; break;
        case MLPointerRowThreeFingerDrag:
            MLTrackpadSettings.threeFingerDrag = sender.on;
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:MLTrackpadSectionThreeFinger] withRowAnimation:UITableViewRowAnimationFade];
            break;
        case MLPointerRowHaptics: MLTrackpadSettings.gestureHaptics = sender.on; break;
        case MLKeyboardRowMenuButton: MLStreamMenu.showsButton = sender.on; break;
        case MLKeyboardRowLockReminder: MLStreamMenu.remindsToLock = sender.on; break;
        case MLKeyboardRowOptionSwipe: MLTrackpadSettings.optionSwipe = sender.on; break;
        default: break;
    }
}

- (void)sliderChanged:(UISlider*)slider {
    // Snap to tenths
    float value = roundf(slider.value * 10.0f) / 10.0f;
    NSInteger kind = [objc_getAssociatedObject(slider, "kind") integerValue];
    if (kind == MLPointerRowPointerSpeed) {
        MLTrackpadSettings.pointerSpeed = value;
    }
    else {
        MLTrackpadSettings.scrollSpeed = value;
    }
    UILabel* label = objc_getAssociatedObject(slider, "label");
    NSString* title = objc_getAssociatedObject(slider, "title");
    label.text = [NSString stringWithFormat:@"%@  %.1f×", title, value];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    __weak typeof(self) weakSelf = self;

    if (indexPath.section == MLTrackpadSectionPinch) {
        NSMutableArray* options = [NSMutableArray array];
        for (NSInteger mode = MLTrackpadPinchZoomStream; mode <= MLTrackpadPinchOff; mode++) {
            [options addObject:[MLTrackpadSettings nameForPinchMode:(MLTrackpadPinchMode)mode]];
        }
        MLChoiceViewController* picker = [[MLChoiceViewController alloc] initWithTitle:@"Pinch" options:options selected:MLTrackpadSettings.pinchMode handler:^(NSInteger choice) {
            [MLTrackpadSettings setPinchMode:(MLTrackpadPinchMode)choice];
            [weakSelf.tableView reloadData];
        }];
        [self.navigationController pushViewController:picker animated:YES];
    }
    else if (indexPath.section == MLTrackpadSectionReset) {
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Reset trackpad and keyboard settings?"
                                                                       message:@"All gestures, speeds and options go back to their defaults."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction* action) {
            [MLTrackpadSettings resetToDefaults];
            [weakSelf.tableView reloadData];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
    else if (indexPath.section == MLTrackpadSectionKeyboard) {
        if (MLKeyboardRowShortcuts + indexPath.row == MLKeyboardRowShortcuts) {
            [self.navigationController pushViewController:[[ShortcutsViewController alloc] init] animated:YES];
        }
        else if (MLKeyboardRowShortcuts + indexPath.row == MLKeyboardRowLock) {
            [self.navigationController pushViewController:[MLGuideViewController lockGuide] animated:YES];
        }
    }
    else if (indexPath.section != MLTrackpadSectionPointer) {
        MLTrackpadGesture gesture = (MLTrackpadGesture)[[self gesturesForSection:indexPath.section][indexPath.row] integerValue];
        NSMutableArray* options = [NSMutableArray array];
        for (NSInteger action = 0; action < MLTrackpadActionCount; action++) {
            [options addObject:[MLTrackpadSettings nameForAction:(MLTrackpadAction)action]];
        }
        NSString* title = [MLTrackpadSettings nameForGesture:gesture];
        if (indexPath.section == MLTrackpadSectionThreeFinger) {
            title = [@"3 fingers: " stringByAppendingString:title];
        }
        else if (indexPath.section == MLTrackpadSectionFourFinger) {
            title = [@"4 fingers: " stringByAppendingString:title];
        }
        MLChoiceViewController* picker = [[MLChoiceViewController alloc] initWithTitle:title options:options selected:[MLTrackpadSettings actionForGesture:gesture] handler:^(NSInteger choice) {
            [MLTrackpadSettings setAction:(MLTrackpadAction)choice forGesture:gesture];
            [weakSelf.tableView reloadData];
        }];
        [self.navigationController pushViewController:picker animated:YES];
    }
}

@end

#pragma mark - Main settings

static const int bitrateTable[] = {
    500, 1000, 1500, 2000, 2500, 3000, 4000, 5000, 6000, 7000, 8000, 9000, 10000, 12000, 15000, 18000,
    20000, 30000, 40000, 50000, 60000, 70000, 80000, 100000, 120000, 150000,
};
static const int bitrateCount = sizeof(bitrateTable) / sizeof(bitrateTable[0]);

typedef NS_ENUM(NSInteger, MLSettingsRowKind) {
    MLSettingsRowKindPage,
    MLSettingsRowKindSwitch,
    MLSettingsRowKindBitrate,
    MLSettingsRowKindLink,
};

@interface MLSettingsRow : NSObject
@property (nonatomic) MLSettingsRowKind kind;
@property (nonatomic) NSString* title;
@property (nonatomic) NSString* detail;
@property (nonatomic) NSString* value;
@property (nonatomic) NSString* symbol;
@property (nonatomic) BOOL on;
@property (nonatomic) BOOL disabled;
@property (nonatomic, copy) void (^tapped)(void);
@property (nonatomic, copy) void (^switched)(BOOL on);
@end

@implementation MLSettingsRow
@end

@interface MLSettingsSection : NSObject
@property (nonatomic) NSString* title;
@property (nonatomic) NSString* footer;
@property (nonatomic) NSArray<MLSettingsRow*>* rows;
@end

@implementation MLSettingsSection
@end

@implementation MLSettingsNavigationController

- (instancetype)initWithRootViewController:(UIViewController *)rootViewController {
    self = [super initWithRootViewController:rootViewController];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.navigationBar.tintColor = MLAccentColor();
    self.modalPresentationStyle = UIModalPresentationFormSheet;
    self.preferredContentSize = CGSizeMake(640, 900);
    return self;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed && _closed != nil) {
        _closed();
        _closed = nil;
    }
}

@end

@implementation SettingsViewController {
    void (^_changed)(void);
    void (^_reconnect)(void);
    TemporarySettings* _settings;
    NSArray<MLSettingsSection*>* _sections;
    MLPicturePreview* _preview;
    UILabel* _previewTitle;
    UILabel* _previewDetail;
    CGSize _lastScreenSize;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    self.title = @"Settings";
    _settings = [[[DataManager alloc] init] getSettings];
    return self;
}

+ (MLSettingsNavigationController*)setupGuide {
    return [[MLSettingsNavigationController alloc] initWithRootViewController:[[MLSetupViewController alloc] init]];
}

+ (BOOL)shouldOfferSetup {
    NSString* const key = @"ml.setup.offered";
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:key]) {
        return NO;
    }
    [defaults setBool:YES forKey:key];
    return YES;
}

+ (MLSettingsNavigationController*)lockGuide {
    MLGuideViewController* guide = [MLGuideViewController lockGuide];
    MLSettingsNavigationController* nav = [[MLSettingsNavigationController alloc] initWithRootViewController:guide];
    __weak typeof(nav) weakNav = nav;
    guide.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:[UIAction actionWithHandler:^(UIAction* action) {
        [weakNav dismissViewControllerAnimated:YES completion:nil];
    }]];
    guide.navigationItem.rightBarButtonItem.tintColor = MLAccentColor();
    return nav;
}

- (instancetype)initForStreamWithChangeHandler:(void (^)(void))changed reconnectHandler:(void (^)(void))reconnect {
    self = [self init];
    self.title = @"Stream settings";
    _changed = [changed copy];
    _reconnect = [reconnect copy];
    return self;
}

// Everything the host and decoder are told when a stream starts
- (NSString*)connectionSettings {
    CGSize size = [self streamSize];
    return [NSString stringWithFormat:@"%.0f %.0f %@ %@ %d %d %d %d %d %d %d", size.width, size.height, _settings.framerate, _settings.bitrate,
            (int)_settings.preferredCodec, _settings.enableHdr, _settings.useFramePacing, _settings.optimizeGames,
            _settings.multiController, _settings.swapABXYButtons, _settings.playAudioOnPC];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = MLBackgroundColor();
    self.tableView.tintColor = MLAccentColor();
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52;
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];
    self.navigationItem.rightBarButtonItem.tintColor = MLAccentColor(); // iOS 26 ignores the bar's color here
    [self makePreview];
    [self refresh];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh) name:MLTailnetChangedNotification object:nil];
}

// The first moment our window is known, which the picture's size depends on, and
// before anything can be changed
- (void)viewIsAppearing:(BOOL)animated {
    [super viewIsAppearing:animated];
    if (_reconnect != nil && _connectedWith == nil) {
        _connectedWith = [self connectionSettings];
    }
    [self refresh];
}

// The display can change while we're open (like when an iPhone Duo is folded or unfolded)
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!CGSizeEqualToSize([self screenSize], _lastScreenSize)) {
        [self refresh];
    }
    UIView* header = self.tableView.tableHeaderView;
    if (header.bounds.size.width != self.tableView.bounds.size.width) {
        header.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, header.bounds.size.height);
        self.tableView.tableHeaderView = header;
    }
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (CGSize)screenSize {
    return [MLDisplayOptions displaySizeForWindow:self.view.window safeArea:NO scale:1.0];
}

- (CGSize)streamSize {
    return [MLDisplayOptions streamSizeForSettings:_settings window:self.view.window];
}

- (void)save {
    [[[DataManager alloc] init] saveSettings:_settings];
    [self refresh];
    if (_changed != nil) {
        _changed();
    }
}

// A new size or frame rate needs a new bitrate
- (void)saveWithRecommendedBitrate {
    _settings.bitrate = @(bitrateTable[[self sliderValueForBitrate:[MLDisplayOptions recommendedBitrateForSize:[self streamSize] frameRate:[_settings.framerate integerValue]]]]);
    [self save];
}

- (int)sliderValueForBitrate:(NSInteger)bitrate {
    for (int i = 0; i < bitrateCount; i++) {
        if (bitrate <= bitrateTable[i]) {
            return i;
        }
    }
    return bitrateCount - 1;
}

#pragma mark Preview

- (void)makePreview {
    UIView* header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 248)];
    _preview = [[MLPicturePreview alloc] initWithFrame:CGRectZero];
    _previewTitle = [[UILabel alloc] init];
    _previewTitle.font = [UIFont monospacedDigitSystemFontOfSize:17 weight:UIFontWeightSemibold];
    _previewTitle.textColor = MLTextColor();
    _previewDetail = [[UILabel alloc] init];
    _previewDetail.font = [UIFont systemFontOfSize:14];
    _previewDetail.textColor = MLMutedTextColor();
    for (UILabel* label in @[_previewTitle, _previewDetail]) {
        label.textAlignment = NSTextAlignmentCenter;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.7;
    }
    for (UIView* view in @[_preview, _previewTitle, _previewDetail]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [header addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [_preview.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [_preview.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [_preview.widthAnchor constraintEqualToConstant:280],
        [_preview.heightAnchor constraintEqualToConstant:176],
        [_previewTitle.topAnchor constraintEqualToAnchor:_preview.bottomAnchor constant:8],
        [_previewTitle.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [_previewTitle.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [_previewDetail.topAnchor constraintEqualToAnchor:_previewTitle.bottomAnchor constant:2],
        [_previewDetail.leadingAnchor constraintEqualToAnchor:_previewTitle.leadingAnchor],
        [_previewDetail.trailingAnchor constraintEqualToAnchor:_previewTitle.trailingAnchor],
    ]];
    self.tableView.tableHeaderView = header;
}

+ (NSString*)nameForSize:(CGSize)size {
    return [NSString stringWithFormat:@"%ld × %ld", (long)size.width, (long)size.height];
}

+ (NSString*)nameForBitrate:(NSInteger)bitrate {
    return bitrate % 1000 == 0 ? [NSString stringWithFormat:@"%ld Mbps", (long)bitrate / 1000] : [NSString stringWithFormat:@"%.1f Mbps", bitrate / 1000.0];
}

#pragma mark Rows

- (MLSettingsRow*)rowWithTitle:(NSString*)title symbol:(NSString*)symbol {
    MLSettingsRow* row = [[MLSettingsRow alloc] init];
    row.title = title;
    row.symbol = symbol;
    return row;
}

- (MLSettingsRow*)pageWithTitle:(NSString*)title symbol:(NSString*)symbol value:(NSString*)value tapped:(void (^)(void))tapped {
    MLSettingsRow* row = [self rowWithTitle:title symbol:symbol];
    row.kind = MLSettingsRowKindPage;
    row.value = value;
    row.tapped = tapped;
    return row;
}

- (MLSettingsRow*)switchWithTitle:(NSString*)title detail:(NSString*)detail symbol:(NSString*)symbol on:(BOOL)on switched:(void (^)(BOOL on))switched {
    MLSettingsRow* row = [self rowWithTitle:title symbol:symbol];
    row.kind = MLSettingsRowKindSwitch;
    row.detail = detail;
    row.on = on;
    row.switched = switched;
    return row;
}

- (MLSettingsRow*)linkWithTitle:(NSString*)title symbol:(NSString*)symbol url:(NSString*)url {
    MLSettingsRow* row = [self rowWithTitle:title symbol:symbol];
    row.kind = MLSettingsRowKindLink;
    row.tapped = ^{
        [Utils launchUrl:url];
    };
    return row;
}

- (MLSettingsSection*)sectionWithTitle:(NSString*)title footer:(NSString*)footer rows:(NSArray<MLSettingsRow*>*)rows {
    MLSettingsSection* section = [[MLSettingsSection alloc] init];
    section.title = title;
    section.footer = footer;
    section.rows = rows;
    return section;
}

- (void)refresh {
    if (!self.isViewLoaded) {
        return;
    }
    CGSize screen = [self screenSize];
    CGSize size = [self streamSize];
    _lastScreenSize = screen;
    [_preview setPicture:size scalingMode:_settings.videoScalingMode screen:screen];
    _previewTitle.text = [NSString stringWithFormat:@"%@ · %@ FPS · %@", [SettingsViewController nameForSize:size], _settings.framerate,
                          [SettingsViewController nameForBitrate:[_settings.bitrate integerValue]]];
    _previewDetail.text = [MLDisplayOptions descriptionForPicture:size scalingMode:_settings.videoScalingMode onScreen:screen];
    _sections = [self makeSections];
    [self.tableView reloadData];
}

- (NSArray<MLSettingsSection*>*)makeSections {
    __weak typeof(self) weakSelf = self;
    TemporarySettings* settings = _settings;
    MLPictureShape shape = [MLDisplayOptions shapeForSettings:settings];
    BOOL matching = shape == MLPictureShapeMatchDisplay;

    // -- Picture
    NSMutableArray<MLSettingsRow*>* picture = [NSMutableArray array];
    [picture addObject:[self pageWithTitle:@"Quick setup" symbol:@"wand.and.stars" value:nil tapped:^{ [weakSelf showQuickSetup]; }]];
    [picture addObject:[self pageWithTitle:@"Shape" symbol:@"aspectratio" value:[MLDisplayOptions nameForShape:shape] tapped:^{ [weakSelf showShapes]; }]];
    [picture addObject:[self pageWithTitle:@"Resolution" symbol:@"square.resize" value:[SettingsViewController nameForSize:[self streamSize]] tapped:^{ [weakSelf showResolutions]; }]];
    [picture addObject:[self pageWithTitle:@"On this screen" symbol:@"rectangle.inset.filled" value:[MLDisplayOptions nameForScalingMode:settings.videoScalingMode] tapped:^{ [weakSelf showScalingModes]; }]];
    if (matching) {
        [picture addObject:[self pageWithTitle:@"Duplicate on this screen" symbol:@"rectangle.on.rectangle" value:[MLDisplayOptions nameForScalingMode:MLDisplayOptions.monitorScalingMode] tapped:^{ [weakSelf showMonitorScalingModes]; }]];
    }
    CGSize safe = [MLDisplayOptions displaySizeForWindow:self.view.window safeArea:YES scale:1.0];
    if (matching && safe.width < [self screenSize].width) {
        [picture addObject:[self switchWithTitle:@"Avoid the camera cutout" detail:@"A slightly narrower picture, with nothing behind the rounded corners" symbol:@"iphone.landscape" on:settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA switched:^(BOOL on) {
            settings.resolutionMode = on ? RESOLUTION_MODE_SAFE_AREA : RESOLUTION_MODE_FULL;
            [weakSelf saveWithRecommendedBitrate];
        }]];
    }
    [picture addObject:[self switchWithTitle:@"Let the PC change its resolution" detail:@"Also optimizes some game settings" symbol:@"display" on:settings.optimizeGames switched:^(BOOL on) {
        settings.optimizeGames = on;
        [weakSelf save];
    }]];

    // -- Performance
    NSMutableArray<MLSettingsRow*>* performance = [NSMutableArray array];
    [performance addObject:[self pageWithTitle:@"Frame rate" symbol:@"speedometer" value:[NSString stringWithFormat:@"%@ FPS", settings.framerate] tapped:^{ [weakSelf showFrameRates]; }]];
    MLSettingsRow* bitrate = [self rowWithTitle:@"Bitrate" symbol:@"antenna.radiowaves.left.and.right"];
    bitrate.kind = MLSettingsRowKindBitrate;
    [performance addObject:bitrate];
    [performance addObject:[self pageWithTitle:@"Video codec" symbol:@"film" value:[self codecName:settings.preferredCodec] tapped:^{ [weakSelf showCodecs]; }]];
    BOOL hdrSupported = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) && (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
    MLSettingsRow* hdr = [self switchWithTitle:@"HDR" detail:hdrSupported ? @"Needs HDR turned on in Windows" : @"This device's screen doesn't support it" symbol:@"sun.max" on:hdrSupported && settings.enableHdr switched:^(BOOL on) {
        settings.enableHdr = on;
        [weakSelf save];
    }];
    hdr.disabled = !hdrSupported;
    [performance addObject:hdr];
    [performance addObject:[self switchWithTitle:@"Smoother video" detail:@"Evens out frames, with slightly more delay" symbol:@"waveform.path" on:settings.useFramePacing switched:^(BOOL on) {
        settings.useFramePacing = on;
        [weakSelf save];
    }]];
    [performance addObject:[self switchWithTitle:@"Show statistics" detail:@"Frame rate, delay and lost frames during a stream" symbol:@"chart.bar" on:settings.statsOverlay switched:^(BOOL on) {
        settings.statsOverlay = on;
        [weakSelf save];
    }]];

    // -- Control
    NSMutableArray<MLSettingsRow*>* control = [NSMutableArray array];
    [control addObject:[self pageWithTitle:@"Touching the screen" symbol:@"hand.tap" value:!settings.absoluteTouchMode ? @"Trackpad" : AbsoluteTouchHandler.oneFingerScroll ? @"One finger scrolls" : @"Two fingers scroll" tapped:^{ [weakSelf showTouchModes]; }]];
    [control addObject:[self pageWithTitle:@"Trackpad & Keyboard" symbol:@"hand.draw" value:nil tapped:^{
        [weakSelf.navigationController pushViewController:[[MLTrackpadSettingsViewController alloc] init] animated:YES];
    }]];
    [control addObject:[self pageWithTitle:@"Keyboard shortcuts" symbol:@"keyboard" value:[MLShortcuts changed] ? @"Changed" : nil tapped:^{
        [weakSelf.navigationController pushViewController:[[ShortcutsViewController alloc] init] animated:YES];
    }]];
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        [control addObject:[self pageWithTitle:@"Between the iPad and the PC" symbol:@"arrow.left.arrow.right" value:nil tapped:^{
            [weakSelf.navigationController pushViewController:[MLGuideViewController leaveGuide] animated:YES];
        }]];
        [control addObject:[self pageWithTitle:@"Full iPad lock" symbol:@"lock" value:UIAccessibilityIsGuidedAccessEnabled() ? @"On" : nil tapped:^{
            [weakSelf.navigationController pushViewController:[MLGuideViewController lockGuide] animated:YES];
        }]];
        [control addObject:[self pageWithTitle:@"Cmd+Tab on the PC" symbol:@"command" value:KeyboardSupport.commandControlSwapped ? @"On" : nil tapped:^{
            [weakSelf.navigationController pushViewController:[[MLCommandTabViewController alloc] init] animated:YES];
        }]];
    }

    // -- Controllers
    NSMutableArray<MLSettingsRow*>* controllers = [NSMutableArray array];
    MLSettingsRow* onscreen = [self pageWithTitle:@"On-screen controller" symbol:@"gamecontroller" value:[self onscreenControlNames][MIN(3, MAX(0, [settings.onscreenControls integerValue]))] tapped:^{ [weakSelf showOnscreenControls]; }];
    onscreen.disabled = settings.absoluteTouchMode;
    onscreen.detail = settings.absoluteTouchMode ? @"Only in Trackpad mode" : nil;
    [controllers addObject:onscreen];
    [controllers addObject:[self switchWithTitle:@"More than one controller" detail:nil symbol:@"person.2" on:settings.multiController switched:^(BOOL on) {
        settings.multiController = on;
        [weakSelf save];
    }]];
    [controllers addObject:[self switchWithTitle:@"Swap A/B and X/Y" detail:nil symbol:@"arrow.triangle.swap" on:settings.swapABXYButtons switched:^(BOOL on) {
        settings.swapABXYButtons = on;
        [weakSelf save];
    }]];

    NSMutableArray<MLSettingsSection*>* sections = [NSMutableArray arrayWithArray:@[
        [self sectionWithTitle:@"Picture" footer:matching ?
            @"If you still see black bars with Match, the PC isn't changing its resolution. Turn that on in Sunshine under Configuration, Audio/Video, or choose 16:9 here and fill the screen." :
            @"Choose the shape of the PC's monitor, then how it should sit on this screen." rows:picture],
        [self sectionWithTitle:@"Performance" footer:@"Lower the bitrate or the resolution if the video stutters." rows:performance],
        [self sectionWithTitle:@"Controllers" footer:nil rows:controllers],
        [self sectionWithTitle:@"Sound" footer:nil rows:@[
            [self switchWithTitle:@"Also play sound on the PC" detail:nil symbol:@"speaker.wave.2" on:settings.playAudioOnPC switched:^(BOOL on) {
                settings.playAudioOnPC = on;
                [weakSelf save];
            }],
        ]],
    ]];
    MLSettingsSection* controlSection = [self sectionWithTitle:@"Control" footer:nil rows:control];
    [sections addObject:[self appSwitchSection]];
    [sections addObject:[self statusSection]];
    
    if (_reconnect != nil) {
        // During a stream, what applies right away comes first
        [sections insertObject:controlSection atIndex:0];
        if (_connectedWith != nil && ![_connectedWith isEqualToString:[self connectionSettings]]) {
            MLSettingsRow* row = [self rowWithTitle:@"Reconnect to apply" symbol:@"arrow.clockwise"];
            row.kind = MLSettingsRowKindLink;
            row.detail = @"Takes a few seconds. Your apps on the PC keep running.";
            row.tapped = _reconnect;
            [sections insertObject:[self sectionWithTitle:nil footer:@"Some of your changes need a new connection." rows:@[row]] atIndex:0];
        }
        return sections;
    }
    
    [sections insertObject:controlSection atIndex:2];
    [sections insertObject:[self sectionWithTitle:@"Connection" footer:nil rows:@[
        [self pageWithTitle:@"Permissions and setup" symbol:@"checklist" value:nil tapped:^{
            [weakSelf.navigationController pushViewController:[[MLSetupViewController alloc] init] animated:YES];
        }],
        [self pageWithTitle:@"Tailscale" symbol:@"network" value:[self tailscaleStatus] tapped:^{ [weakSelf showTailscale]; }],
    ]] atIndex:2];
    NSDictionary* info = [NSBundle mainBundle].infoDictionary;
    [sections addObject:
        [self sectionWithTitle:@"About" footer:[NSString stringWithFormat:@"Sunward %@ (%@)", info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"]] rows:@[
            [self linkWithTitle:@"Help" symbol:@"questionmark" url:@"https://sunward.angrydevs.ca/support.html"],
            [self linkWithTitle:@"Privacy policy" symbol:@"hand.raised" url:@"https://sunward.angrydevs.ca/privacy.html"],
            [self linkWithTitle:@"Source code and license" symbol:@"chevron.left.forwardslash.chevron.right" url:@"https://github.com/rasoulbsd/sunward-ios/tree/redesign"],
        ]]];
    return sections;
}

#pragma mark Choices

- (void)showChoices:(NSString*)title options:(NSArray<NSString*>*)options details:(NSArray<NSString*>*)details footer:(NSString*)footer selected:(NSInteger)selected handler:(MLChoiceHandler)handler {
    MLChoiceViewController* picker = [[MLChoiceViewController alloc] initWithTitle:title options:options selected:selected handler:handler];
    picker.details = details;
    picker.footer = footer;
    [self.navigationController pushViewController:picker animated:YES];
}

- (MLSettingsSection*)statusSection {
    __weak typeof(self) weakSelf = self;
    BOOL iPad = [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad;
    NSString* device = iPad ? @"iPad" : @"iPhone";
    MLDeviceStatusMode mode = MLDeviceStatusView.preferredMode;
    NSMutableArray<MLSettingsRow*>* rows = [NSMutableArray array];
    [rows addObject:[self pageWithTitle:@"Show during a stream" symbol:iPad ? @"ipad.landscape" : @"iphone.landscape" value:[MLDeviceStatusView nameForMode:mode] tapped:^{ [weakSelf showStatusModes]; }]];
    if (mode != MLDeviceStatusModeOff) {
        [rows addObject:[self switchWithTitle:@"Clock" detail:nil symbol:@"clock" on:MLDeviceStatusView.showsClock switched:^(BOOL on) {
            MLDeviceStatusView.showsClock = on;
            [weakSelf save];
        }]];
        [rows addObject:[self switchWithTitle:@"Battery" detail:nil symbol:@"battery.100percent" on:MLDeviceStatusView.showsBattery switched:^(BOOL on) {
            MLDeviceStatusView.showsBattery = on;
            [weakSelf save];
        }]];
        [rows addObject:[self switchWithTitle:@"Wi-Fi or cellular" detail:nil symbol:@"wifi" on:MLDeviceStatusView.showsConnection switched:^(BOOL on) {
            MLDeviceStatusView.showsConnection = on;
            [weakSelf save];
        }]];
        [rows addObject:[self switchWithTitle:@"Delay to the PC" detail:nil symbol:@"timer" on:MLDeviceStatusView.showsDelay switched:^(BOOL on) {
            MLDeviceStatusView.showsDelay = on;
            [weakSelf save];
        }]];
    }
    return [self sectionWithTitle:[device stringByAppendingString:@" status"] footer:@"The round menu can switch this too." rows:rows];
}

- (MLSettingsSection*)appSwitchSection {
    __weak typeof(self) weakSelf = self;
    MLAppSwitchMode mode = MLAppSwitching.mode;
    NSMutableArray<MLSettingsRow*>* rows = [NSMutableArray array];
    [rows addObject:[self pageWithTitle:@"The stream" symbol:@"pip" value:[MLAppSwitching nameForMode:mode] tapped:^{ [weakSelf showAppSwitchModes]; }]];
    if (mode != MLAppSwitchModeEnd) {
        [rows addObject:[self switchWithTitle:@"Mute the PC" detail:@"Until you come back" symbol:@"speaker.slash" on:MLAppSwitching.mutes switched:^(BOOL on) {
            MLAppSwitching.mutes = on;
            [weakSelf save];
        }]];
        [rows addObject:[self pageWithTitle:@"End it when out of sight for" symbol:@"hourglass" value:[MLAppSwitching nameForMinutes:MLAppSwitching.minutes] tapped:^{ [weakSelf showAppSwitchMinutes]; }]];
    }
    return [self sectionWithTitle:@"When you switch apps" footer:nil rows:rows];
}

- (void)showAppSwitchModes {
    NSMutableArray* names = [NSMutableArray array];
    for (NSInteger mode = 0; mode < MLAppSwitchModeCount; mode++) {
        [names addObject:[MLAppSwitching nameForMode:(MLAppSwitchMode)mode]];
    }
    [self showChoices:@"When you switch apps" options:names
              details:@[@"The PC keeps showing in a small floating window", @"Stays connected without showing anything, so coming back is instant", @"Disconnects right away"]
               footer:nil selected:MLAppSwitching.mode handler:^(NSInteger choice) {
        MLAppSwitching.mode = (MLAppSwitchMode)choice;
        [self save];
    }];
}

- (void)showAppSwitchMinutes {
    NSArray<NSNumber*>* choices = @[@5, @30, @60, @0];
    NSMutableArray* names = [NSMutableArray array];
    for (NSNumber* minutes in choices) {
        [names addObject:[MLAppSwitching nameForMinutes:minutes.integerValue]];
    }
    NSUInteger selected = [choices indexOfObject:@(MLAppSwitching.minutes)];
    [self showChoices:@"End it when out of sight for" options:names details:nil footer:@"A stream in the background uses battery and data. The small window doesn't count as out of sight." selected:selected == NSNotFound ? -1 : selected handler:^(NSInteger choice) {
        MLAppSwitching.minutes = choices[choice].integerValue;
        [self save];
    }];
}

- (void)showStatusModes {
    [self showChoices:@"Show during a stream"
              options:@[[MLDeviceStatusView nameForMode:MLDeviceStatusModeOff], [MLDeviceStatusView nameForMode:MLDeviceStatusModePinned], [MLDeviceStatusView nameForMode:MLDeviceStatusModeFloating]]
              details:@[@"Only the PC's picture", @"A thin strip above the picture, which gets slightly smaller to make room", @"A small pill over the picture. Drag it anywhere."]
               footer:nil selected:MLDeviceStatusView.preferredMode handler:^(NSInteger choice) {
        MLDeviceStatusView.preferredMode = (MLDeviceStatusMode)choice;
        [self save];
    }];
}

- (NSString*)tailscaleStatus {
    switch (MLTailnet.state) {
        case MLTailnetStateOff: return @"Off";
        case MLTailnetStateConnected: return @"Connected";
        case MLTailnetStateNeedsSignIn: return @"Sign in";
        case MLTailnetStateNeedsApproval: return @"Needs approval";
        case MLTailnetStateFailed: return @"Problem";
        default: return @"Connecting…";
    }
}

- (void)showTailscale {
    TailnetViewController* page = [[TailnetViewController alloc] init];
    page.addPC = _addPC;
    [self.navigationController pushViewController:page animated:YES];
}

- (void)showQuickSetup {
    TemporarySettings* settings = _settings;
    [self showChoices:@"Quick setup"
              options:@[@"The PC adapts to this screen", @"16:9 PC, fill this screen", @"16:9 PC, show everything"]
              details:@[@"Sharpest, with no black bars. Sunshine must be allowed to change the PC's resolution.",
                        @"No black bars on any PC. The edges of the PC's picture are cut off.",
                        @"Nothing is cut off. Black bars on screens with another shape."]
               footer:@"Not sure? Try the first one. If you see black bars, use the second."
             selected:-1
              handler:^(NSInteger choice) {
        if (choice == 0) {
            settings.resolutionMode = RESOLUTION_MODE_FULL;
            settings.optimizeGames = YES;
            MLDisplayOptions.displayScale = 1.0;
        }
        else {
            settings.resolutionMode = RESOLUTION_MODE_FIXED;
            settings.width = @1920;
            settings.height = @1080;
        }
        settings.videoScalingMode = choice == 1 ? VIDEO_SCALING_FILL : VIDEO_SCALING_FIT;
        [self saveWithRecommendedBitrate];
    }];
}

- (void)showShapes {
    NSMutableArray* names = [NSMutableArray array];
    NSMutableArray* details = [NSMutableArray array];
    for (NSInteger shape = 0; shape < MLPictureShapeCount; shape++) {
        [names addObject:[MLDisplayOptions nameForShape:(MLPictureShape)shape]];
        [details addObject:[MLDisplayOptions detailForShape:(MLPictureShape)shape]];
    }
    TemporarySettings* settings = _settings;
    CGFloat height = [self streamSize].height;
    [self showChoices:@"Shape" options:names details:details footer:nil selected:[MLDisplayOptions shapeForSettings:settings] handler:^(NSInteger shape) {
        if (shape == MLPictureShapeCustom) {
            // After this page has closed
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self askForCustomSize]; });
            return;
        }
        if (shape == MLPictureShapeMatchDisplay) {
            if (settings.resolutionMode == RESOLUTION_MODE_FIXED) {
                settings.resolutionMode = RESOLUTION_MODE_FULL;
            }
        }
        else {
            // Keep about the same sharpness
            CGSize best = CGSizeZero;
            for (NSValue* value in [MLDisplayOptions sizesForShape:(MLPictureShape)shape]) {
                if (CGSizeEqualToSize(best, CGSizeZero) || fabs(value.CGSizeValue.height - height) < fabs(best.height - height)) {
                    best = value.CGSizeValue;
                }
            }
            settings.resolutionMode = RESOLUTION_MODE_FIXED;
            settings.width = @((NSInteger)best.width);
            settings.height = @((NSInteger)best.height);
        }
        [self saveWithRecommendedBitrate];
    }];
}

- (void)showResolutions {
    TemporarySettings* settings = _settings;
    MLPictureShape shape = [MLDisplayOptions shapeForSettings:settings];
    if (shape == MLPictureShapeCustom) {
        [self askForCustomSize];
        return;
    }

    NSMutableArray* names = [NSMutableArray array];
    NSInteger selected = -1;
    if (shape == MLPictureShapeMatchDisplay) {
        NSArray<NSNumber*>* scales = @[@1.0, @0.75, @0.5];
        for (NSNumber* scale in scales) {
            CGSize size = [MLDisplayOptions displaySizeForWindow:self.view.window safeArea:settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA scale:[scale doubleValue]];
            if (fabs([scale doubleValue] - MLDisplayOptions.displayScale) < 0.01) {
                selected = names.count;
            }
            [names addObject:[SettingsViewController nameForSize:size]];
        }
        [self showChoices:@"Resolution" options:names details:@[@"Full sharpness", @"Balanced: less data, text is larger", @"Light: for slow networks"]
                   footer:@"The PC needs to offer the size you choose." selected:selected handler:^(NSInteger choice) {
            MLDisplayOptions.displayScale = [scales[choice] doubleValue];
            [self saveWithRecommendedBitrate];
        }];
        return;
    }

    NSArray<NSValue*>* sizes = [MLDisplayOptions sizesForShape:shape];
    CGSize current = [self streamSize];
    for (NSValue* value in sizes) {
        if (CGSizeEqualToSize(value.CGSizeValue, current)) {
            selected = names.count;
        }
        [names addObject:[SettingsViewController nameForSize:value.CGSizeValue]];
    }
    [self showChoices:@"Resolution" options:names details:nil footer:@"More than the PC's own resolution doesn't look sharper." selected:selected handler:^(NSInteger choice) {
        settings.width = @((NSInteger)sizes[choice].CGSizeValue.width);
        settings.height = @((NSInteger)sizes[choice].CGSizeValue.height);
        [self saveWithRecommendedBitrate];
    }];
}

- (void)askForCustomSize {
    CGSize current = [self streamSize];
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Custom resolution" message:@"The PC has to support this size too." preferredStyle:UIAlertControllerStyleAlert];
    for (NSInteger i = 0; i < 2; i++) {
        [alert addTextFieldWithConfigurationHandler:^(UITextField* field) {
            field.placeholder = i == 0 ? @"Width" : @"Height";
            field.text = [NSString stringWithFormat:@"%ld", (long)(i == 0 ? current.width : current.height)];
            field.keyboardType = UIKeyboardTypeNumberPad;
            field.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController* weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Use" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
        NSInteger width = [weakAlert.textFields[0].text integerValue];
        NSInteger height = [weakAlert.textFields[1].text integerValue];
        if (width <= 0 || height <= 0) {
            return;
        }
        // H.264 and HEVC maximums. Video encoders require even dimensions.
        NSInteger largest = VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC) ? 8192 : 4096;
        self->_settings.resolutionMode = RESOLUTION_MODE_FIXED;
        self->_settings.width = @(MAX(256, MIN(largest, width)) & ~1);
        self->_settings.height = @(MAX(256, MIN(largest, height)) & ~1);
        [self saveWithRecommendedBitrate];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showScalingModes {
    NSMutableArray* names = [NSMutableArray array];
    NSMutableArray* details = [NSMutableArray array];
    for (NSInteger mode = VIDEO_SCALING_FIT; mode <= VIDEO_SCALING_STRETCH; mode++) {
        [names addObject:[MLDisplayOptions nameForScalingMode:mode]];
        [details addObject:[MLDisplayOptions detailForScalingMode:mode]];
    }
    TemporarySettings* settings = _settings;
    [self showChoices:@"On this screen" options:names details:details footer:@"You can also change this during a stream, from the round menu button." selected:settings.videoScalingMode handler:^(NSInteger mode) {
        settings.videoScalingMode = (typeof(settings.videoScalingMode))mode;
        [self save];
    }];
}

- (void)showMonitorScalingModes {
    NSMutableArray* names = [NSMutableArray array];
    NSMutableArray* details = [NSMutableArray array];
    for (NSInteger mode = VIDEO_SCALING_FIT; mode <= VIDEO_SCALING_STRETCH; mode++) {
        [names addObject:[MLDisplayOptions nameForScalingMode:mode]];
        [details addObject:[MLDisplayOptions descriptionForPicture:MLDisplayOptions.monitorSize scalingMode:mode onScreen:[self screenSize]]];
    }
    [self showChoices:@"Duplicate on this screen" options:names details:details footer:@"For the \"Duplicate\" app, which copies the PC's own monitor. The monitor keeps its resolution, so only the picture here changes. You can also switch it during a stream with Picture fit in the round menu." selected:MLDisplayOptions.monitorScalingMode handler:^(NSInteger mode) {
        MLDisplayOptions.monitorScalingMode = mode;
        [self save];
    }];
}

- (void)showFrameRates {
    UIScreen* screen = self.view.window.windowScene.screen ?: [UIScreen mainScreen];
    NSArray<NSNumber*>* rates = screen.maximumFramesPerSecond > 62 ? @[@30, @60, @120] : @[@30, @60];
    NSArray* details = @[@"For slow networks", @"Smooth, and right for most monitors", @"Smoothest, if the PC's monitor runs at 120 Hz or more"];
    NSMutableArray* names = [NSMutableArray array];
    for (NSNumber* rate in rates) {
        [names addObject:[NSString stringWithFormat:@"%@ FPS", rate]];
    }
    NSUInteger selected = [rates indexOfObject:_settings.framerate];
    TemporarySettings* settings = _settings;
    [self showChoices:@"Frame rate" options:names details:details footer:nil selected:selected == NSNotFound ? -1 : selected handler:^(NSInteger choice) {
        settings.framerate = rates[choice];
        [self saveWithRecommendedBitrate];
    }];
}

- (NSString*)codecName:(NSInteger)codec {
    switch (codec) {
        case CODEC_PREF_H264: return @"H.264";
        case CODEC_PREF_HEVC: return @"HEVC";
        case CODEC_PREF_AV1: return @"AV1";
        default: return @"Automatic";
    }
}

- (void)showCodecs {
    NSMutableArray<NSNumber*>* codecs = [NSMutableArray arrayWithObject:@(CODEC_PREF_AUTO)];
    NSMutableArray* details = [NSMutableArray arrayWithObject:@"The best one both sides support"];
    if (VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1)) {
        [codecs addObject:@(CODEC_PREF_AV1)];
        [details addObject:@"Best quality, needs a recent graphics card"];
    }
    if (VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)) {
        [codecs addObject:@(CODEC_PREF_HEVC)];
        [details addObject:@"Good quality at lower bitrates"];
    }
    [codecs addObject:@(CODEC_PREF_H264)];
    [details addObject:@"Works with every PC. Try it if the screen stays black."];
    NSMutableArray* names = [NSMutableArray array];
    for (NSNumber* codec in codecs) {
        [names addObject:[self codecName:[codec integerValue]]];
    }
    TemporarySettings* settings = _settings;
    NSUInteger selected = [codecs indexOfObject:@(settings.preferredCodec)];
    [self showChoices:@"Video codec" options:names details:details footer:nil selected:selected == NSNotFound ? 0 : selected handler:^(NSInteger choice) {
        settings.preferredCodec = (typeof(settings.preferredCodec))[codecs[choice] integerValue];
        [self save];
    }];
}

- (void)showTouchModes {
    TemporarySettings* settings = _settings;
    [self showChoices:@"Touching the screen" options:@[@"Trackpad", @"Touch, one finger scrolls", @"Touch, two fingers scroll"]
              details:@[@"The whole screen works like a MacBook trackpad, with gestures",
                        @"Like a tablet: tap to click, scroll with one or two fingers, pinch to zoom, hold for a right click",
                        @"Tap to click, drag with one finger to draw, select or move things, scroll with two, hold for a right click. Also for apps that ignore touch."]
               footer:@"Swipes and taps with three or four fingers work in all of them. Choose what they do in Trackpad & Keyboard."
             selected:!settings.absoluteTouchMode ? 0 : AbsoluteTouchHandler.oneFingerScroll ? 1 : 2 handler:^(NSInteger choice) {
        settings.absoluteTouchMode = choice != 0;
        if (choice != 0) {
            AbsoluteTouchHandler.oneFingerScroll = choice == 1;
        }
        [self save];
    }];
}

- (NSArray<NSString*>*)onscreenControlNames {
    return @[@"Off", @"Automatic", @"Simple", @"Full"];
}

- (void)showOnscreenControls {
    TemporarySettings* settings = _settings;
    [self showChoices:@"On-screen controller" options:[self onscreenControlNames]
              details:@[@"Best for using the desktop", @"Shown when no controller is connected", @"Only the main buttons", @"Sticks, buttons and triggers"]
               footer:nil selected:[settings.onscreenControls integerValue] handler:^(NSInteger choice) {
        settings.onscreenControls = @(choice);
        [self save];
    }];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _sections[section].rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section].title;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section].footer;
}

// Symbols have different widths, so each is centered in the same box to keep the titles in one column
+ (UIImage*)iconWithSymbol:(NSString*)symbol {
    CGSize size = CGSizeMake(28, 28);
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular];
    UIImage* glyph = [[UIImage systemImageNamed:symbol withConfiguration:config] imageWithTintColor:MLSecondaryTextColor() renderingMode:UIImageRenderingModeAlwaysOriginal];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGFloat scale = MIN(1.0, 24.0 / MAX(glyph.size.width, glyph.size.height));
        CGSize fitted = CGSizeMake(glyph.size.width * scale, glyph.size.height * scale);
        [glyph drawInRect:CGRectMake((size.width - fitted.width) / 2, (size.height - fitted.height) / 2, fitted.width, fitted.height)];
    }];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    MLSettingsRow* row = _sections[indexPath.section].rows[indexPath.row];
    UITableViewCell* cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = MLCardColor();
    UIImage* icon = [SettingsViewController iconWithSymbol:row.symbol];

    if (row.kind == MLSettingsRowKindBitrate) {
        [self fillBitrateCell:cell icon:icon];
        return cell;
    }

    UIListContentConfiguration* content = row.value != nil ? [UIListContentConfiguration valueCellConfiguration] : [UIListContentConfiguration subtitleCellConfiguration];
    content.image = icon;
    content.text = row.title;
    content.textProperties.color = MLTextColor();
    content.secondaryText = row.value ?: row.detail;
    content.secondaryTextProperties.color = MLSecondaryTextColor();
    content.textToSecondaryTextVerticalPadding = 2;
    cell.contentConfiguration = content;
    cell.contentView.alpha = row.disabled ? 0.45 : 1.0;
    cell.userInteractionEnabled = !row.disabled;

    if (row.kind == MLSettingsRowKindSwitch) {
        UISwitch* toggle = [[UISwitch alloc] init];
        toggle.on = row.on;
        toggle.enabled = !row.disabled;
        toggle.onTintColor = MLAccentColor();
        toggle.accessibilityLabel = row.title;
        __weak UISwitch* weakToggle = toggle;
        [toggle addAction:[UIAction actionWithHandler:^(UIAction* action) {
            MLHapticSelection();
            BOOL on = weakToggle.on;
            // Let the switch finish moving before the table reloads
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                row.switched(on);
            });
        }] forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    else {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)fillBitrateCell:(UITableViewCell*)cell icon:(UIImage*)icon {
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    UIImageView* iconView = [[UIImageView alloc] initWithImage:icon];
    UILabel* title = [[UILabel alloc] init];
    title.text = @"Bitrate";
    title.textColor = MLTextColor();
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    UILabel* value = [[UILabel alloc] init];
    value.textColor = MLMutedTextColor();
    value.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    value.textAlignment = NSTextAlignmentRight;
    value.text = [SettingsViewController nameForBitrate:[_settings.bitrate integerValue]];

    UISlider* slider = [[UISlider alloc] init];
    slider.maximumValue = bitrateCount - 1;
    slider.value = [self sliderValueForBitrate:[_settings.bitrate integerValue]];
    slider.minimumTrackTintColor = MLAccentColor();
    slider.accessibilityLabel = @"Bitrate";
    __weak UISlider* weakSlider = slider;
    __weak UILabel* weakValue = value;
    __weak typeof(self) weakSelf = self;
    [slider addAction:[UIAction actionWithHandler:^(UIAction* action) {
        weakValue.text = [SettingsViewController nameForBitrate:bitrateTable[(int)lroundf(weakSlider.value)]];
    }] forControlEvents:UIControlEventValueChanged];
    [slider addAction:[UIAction actionWithHandler:^(UIAction* action) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_settings.bitrate = @(bitrateTable[(int)lroundf(weakSlider.value)]);
            [strongSelf save];
        }
    }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    for (UIView* view in @[iconView, title, value, slider]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [cell.contentView addSubview:view];
    }
    UILayoutGuide* margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [iconView.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [iconView.topAnchor constraintEqualToAnchor:margins.topAnchor],
        [iconView.widthAnchor constraintEqualToConstant:30],
        [iconView.heightAnchor constraintEqualToConstant:30],
        [title.leadingAnchor constraintEqualToAnchor:iconView.trailingAnchor constant:16],
        [title.centerYAnchor constraintEqualToAnchor:iconView.centerYAnchor],
        [value.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [value.centerYAnchor constraintEqualToAnchor:iconView.centerYAnchor],
        [slider.topAnchor constraintEqualToAnchor:iconView.bottomAnchor constant:8],
        [slider.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [slider.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [slider.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor],
    ]];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    MLSettingsRow* row = _sections[indexPath.section].rows[indexPath.row];
    if (row.tapped != nil && !row.disabled) {
        row.tapped();
    }
}

@end
