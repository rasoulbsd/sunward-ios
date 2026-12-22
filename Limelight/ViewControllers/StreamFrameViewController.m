//
//  StreamFrameViewController.m
//  Moonlight
//
//  Created by Diego Waxemberg on 1/18/14.
//  Copyright (c) 2015 Moonlight Stream. All rights reserved.
//

#import "StreamFrameViewController.h"
#import "MainFrameViewController.h"
#import "VideoDecoderRenderer.h"
#import "StreamManager.h"
#import "ControllerSupport.h"
#import "DataManager.h"
#import "KeyboardSupport.h"
#import "AbsoluteTouchHandler.h"
#import "StreamMenu.h"
#import "../Utility/DisplayOptions.h"
#if !TARGET_OS_TV
#import "SettingsViewController.h"
#import "DeviceStatusView.h"
#import "PictureInPicture.h"
#import "Tailnet.h"
#endif
#import "../Utility/MLTheme.h"

#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <Limelight.h>

#if TARGET_OS_TV
#import <AVFoundation/AVDisplayCriteria.h>
#import <AVKit/AVDisplayManager.h>
#import <AVKit/UIWindow.h>
#endif

@interface AVDisplayCriteria()
@property(readonly) int videoDynamicRange;
@property(readonly, nonatomic) float refreshRate;
- (id)initWithRefreshRate:(float)arg1 videoDynamicRange:(int)arg2;
@end

#if !TARGET_OS_TV
// How far a swipe from the left edge must go to end the stream. Taps and short
// drags near the edge (like on a dock at the side of the host's desktop) stay
// well under this, while a deliberate swipe easily covers it.
static const CGFloat MIN_EXIT_SWIPE_DISTANCE = 100;
#endif

@implementation StreamFrameViewController {
    ControllerSupport *_controllerSupport;
    StreamManager *_streamMan;
    TemporarySettings *_settings;
    NSTimer *_inactivityTimer;
    NSTimer *_statsUpdateTimer;
    UITapGestureRecognizer *_menuTapGestureRecognizer;
    UITapGestureRecognizer *_menuDoubleTapGestureRecognizer;
    UITapGestureRecognizer *_playPauseTapGestureRecognizer;
    UITextView *_overlayView;
    UILabel *_stageLabel;
    UILabel *_tipLabel;
    UIActivityIndicatorView *_spinner;
    StreamView *_streamView;
    BOOL _touchscreen; // Touchscreen instead of trackpad mode
    BOOL _captureOnReturn; // The mouse and keyboard were freed to leave for another app
    BOOL _userIsInteracting;
    
#if !TARGET_OS_TV
    UIScreenEdgePanGestureRecognizer *_exitSwipeRecognizer;
    UIView *_inputHintView;
    MLStreamMenu *_streamMenu;
    MLDeviceStatusView *_statusView;
    BOOL _settingsOpen;
    BOOL _connected;
    BOOL _inBackground;
    BOOL _lostInBackground;
    NSString *_connectedWith;
#endif
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    
#if !TARGET_OS_TV
    [[self revealViewController] setPrimaryViewController:self];
#endif
}

#if TARGET_OS_TV
- (void)controllerPauseButtonPressed:(id)sender { }
- (void)controllerPauseButtonDoublePressed:(id)sender {
    Log(LOG_I, @"Menu double-pressed -- backing out of stream");
    [self returnToMainFrame];
}
- (void)controllerPlayPauseButtonPressed:(id)sender {
    Log(LOG_I, @"Play/Pause button pressed -- backing out of stream");
    [self returnToMainFrame];
}
#endif


- (void)viewDidLoad
{
    [super viewDidLoad];
    
    [self.navigationController setNavigationBarHidden:YES animated:YES];
    
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    
    _settings = [[[DataManager alloc] init] getSettings];
    
    _stageLabel = [[UILabel alloc] init];
    [_stageLabel setUserInteractionEnabled:NO];
    [_stageLabel setText:[NSString stringWithFormat:@"Starting %@...", self.streamConfig.appName]];
    [_stageLabel sizeToFit];
    _stageLabel.textAlignment = NSTextAlignmentCenter;
    _stageLabel.textColor = [UIColor whiteColor];
    _stageLabel.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height / 2);
    
    _spinner = [[UIActivityIndicatorView alloc] init];
    [_spinner setUserInteractionEnabled:NO];
#if TARGET_OS_TV
    [_spinner setActivityIndicatorViewStyle:UIActivityIndicatorViewStyleLarge];
#else
    [_spinner setActivityIndicatorViewStyle:UIActivityIndicatorViewStyleMedium];
#endif
    [_spinner setColor:[UIColor whiteColor]];
    [_spinner sizeToFit];
    [_spinner startAnimating];
    _spinner.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height / 2 - _stageLabel.frame.size.height - _spinner.frame.size.height);
    
    // A new stream starts with the keyboard and mouse captured
    [KeyboardSupport resetForNewStream];
    [Connection setMuted:NO];
    
    _controllerSupport = [[ControllerSupport alloc] initWithConfig:self.streamConfig delegate:self];
    _inactivityTimer = nil;
    
    _streamView = [[StreamView alloc] initWithFrame:self.view.frame];
    [_streamView setupStreamView:_controllerSupport interactionDelegate:self config:self.streamConfig];
    
#if TARGET_OS_TV
    if (!_menuTapGestureRecognizer || !_menuDoubleTapGestureRecognizer || !_playPauseTapGestureRecognizer) {
        _menuTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonPressed:)];
        _menuTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];

        _playPauseTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPlayPauseButtonPressed:)];
        _playPauseTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypePlayPause)];
        
        _menuDoubleTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(controllerPauseButtonDoublePressed:)];
        _menuDoubleTapGestureRecognizer.numberOfTapsRequired = 2;
        [_menuTapGestureRecognizer requireGestureRecognizerToFail:_menuDoubleTapGestureRecognizer];
        _menuDoubleTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];
    }
    
    [self.view addGestureRecognizer:_menuTapGestureRecognizer];
    [self.view addGestureRecognizer:_menuDoubleTapGestureRecognizer];
    [self.view addGestureRecognizer:_playPauseTapGestureRecognizer];

#else
    _exitSwipeRecognizer = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(edgeSwiped:)];
    _exitSwipeRecognizer.edges = UIRectEdgeLeft;
    
    // Only a finger can swipe to end the stream, so dragging a mouse
    // along the edge of the screen won't end it
    _exitSwipeRecognizer.allowedTouchTypes = @[@(UITouchTypeDirect)];
    
    _exitSwipeRecognizer.delaysTouchesBegan = NO;
    _exitSwipeRecognizer.delaysTouchesEnded = NO;
    
    [self.view addGestureRecognizer:_exitSwipeRecognizer];
#endif
    
    _tipLabel = [[UILabel alloc] init];
    [_tipLabel setUserInteractionEnabled:NO];
    
#if TARGET_OS_TV
    [_tipLabel setText:@"Tip: Tap the Play/Pause button on the Apple TV Remote to disconnect from your PC"];
#else
    [_tipLabel setText:@"Tip: Swipe from the left edge to disconnect from your PC"];
#endif
    
    [_tipLabel sizeToFit];
    _tipLabel.textColor = [UIColor whiteColor];
    _tipLabel.textAlignment = NSTextAlignmentCenter;
    _tipLabel.center = CGPointMake(self.view.frame.size.width / 2, self.view.frame.size.height * 0.9);
    
    _streamMan = [[StreamManager alloc] initWithConfig:self.streamConfig
                                            renderView:_streamView
                                   connectionCallbacks:self];
    NSOperationQueue* opQueue = [[NSOperationQueue alloc] init];
    [opQueue addOperation:_streamMan];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationWillResignActive:)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidBecomeActive:)
                                                 name: UIApplicationDidBecomeActiveNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(applicationDidEnterBackground:)
                                                 name: UIApplicationDidEnterBackgroundNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(inputCaptureChanged:)
                                                 name: MLInputCaptureChangedNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(inputQuitRequested:)
                                                 name: MLInputQuitRequestedNotification
                                               object: nil];
    
#if !TARGET_OS_TV
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(guidedAccessChanged:)
                                                 name: UIAccessibilityGuidedAccessStatusDidChangeNotification
                                               object: nil];
    
    [[NSNotificationCenter defaultCenter] addObserver: self
                                             selector: @selector(inputAction:)
                                                 name: MLInputActionNotification
                                               object: nil];
#endif
    
    _touchscreen = _settings.absoluteTouchMode;
    [self.view addSubview:_streamView];
    
    [self.view addSubview:_stageLabel];
    [self.view addSubview:_spinner];
    [self.view addSubview:_tipLabel];
}

// Where the stream goes: everything, or what's below the pinned device status
- (CGRect)streamArea {
    CGRect area = self.view.bounds;
#if !TARGET_OS_TV
    if (_statusView.mode == MLDeviceStatusModePinned) {
        CGFloat top = self.view.safeAreaInsets.top + [MLDeviceStatusView pinnedHeight];
        area.origin.y += top;
        area.size.height -= top;
    }
#endif
    return area;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    // Our view can change size mid-stream (rotation, iPad multitasking, or
    // folding and unfolding a foldable like iPhone Duo), so keep the stream
    // filling it. The StreamView will adapt the video and on-screen controls.
    CGRect bounds = self.view.bounds;
    CGRect area = [self streamArea];
    // Zooming the stream sets a transform, so lay it out with bounds and center
    // (frame is undefined for transformed views) and drop the zoom if our size changes.
    CGRect localBounds = CGRectMake(0, 0, area.size.width, area.size.height);
    CGPoint center = CGPointMake(CGRectGetMidX(area), CGRectGetMidY(area));
    if (!CGRectEqualToRect(_streamView.bounds, localBounds) || !CGPointEqualToPoint(_streamView.center, center)) {
        _streamView.transform = CGAffineTransformIdentity;
        _streamView.bounds = localBounds;
        _streamView.center = center;
    }

    _stageLabel.center = CGPointMake(bounds.size.width / 2, bounds.size.height / 2);
    _spinner.center = CGPointMake(bounds.size.width / 2, bounds.size.height / 2 - _stageLabel.frame.size.height - _spinner.frame.size.height);
    _tipLabel.center = CGPointMake(bounds.size.width / 2, bounds.size.height * 0.9);
    if (_overlayView != nil) {
        _overlayView.center = CGPointMake(bounds.size.width / 2, _overlayView.frame.size.height / 2);
    }
#if !TARGET_OS_TV
    [_statusView refresh];
#endif
}

- (void)willMoveToParentViewController:(UIViewController *)parent {
    // Only cleanup when we're being destroyed
    if (parent == nil) {
        [_controllerSupport cleanup];
        [KeyboardSupport streamEnded];
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        [_streamMan stopStream];
        if (_inactivityTimer != nil) {
            [_inactivityTimer invalidate];
            _inactivityTimer = nil;
        }
        [[NSNotificationCenter defaultCenter] removeObserver:self];
    }
}

- (void)setStatsOverlayVisible:(BOOL)visible {
    if (visible && _statsUpdateTimer == nil) {
        _statsUpdateTimer = [NSTimer scheduledTimerWithTimeInterval:1.0f
                                                             target:self
                                                           selector:@selector(updateStatsOverlay)
                                                           userInfo:nil
                                                            repeats:YES];
    }
    else if (!visible && _statsUpdateTimer != nil) {
        [_statsUpdateTimer invalidate];
        _statsUpdateTimer = nil;
        [self updateOverlayText:nil];
    }
}

- (void)updateStatsOverlay {
    NSString* overlayText = [self->_streamMan getStatsOverlayText];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateOverlayText:overlayText];
    });
}

- (void)updateOverlayText:(NSString*)text {
    if (_overlayView == nil) {
        _overlayView = [[UITextView alloc] init];
#if !TARGET_OS_TV
        [_overlayView setEditable:NO];
#endif
        [_overlayView setUserInteractionEnabled:NO];
        [_overlayView setSelectable:NO];
        [_overlayView setScrollEnabled:NO];
        
        // HACK: If not using stats overlay, center the text
        if (_statsUpdateTimer == nil) {
            [_overlayView setTextAlignment:NSTextAlignmentCenter];
        }
        
        [_overlayView setTextColor:[UIColor lightGrayColor]];
        [_overlayView setBackgroundColor:[UIColor blackColor]];
#if TARGET_OS_TV
        [_overlayView setFont:[UIFont systemFontOfSize:24]];
#else
        [_overlayView setFont:[UIFont systemFontOfSize:12]];
#endif
        [_overlayView setAlpha:0.5];
        [self.view addSubview:_overlayView];
    }
    
    if (text != nil) {
        // We set our bounds to the maximum width in order to work around a bug where
        // sizeToFit interacts badly with the UITextView's line breaks, causing the
        // width to get smaller and smaller each time as more line breaks are inserted.
        [_overlayView setBounds:CGRectMake(self.view.frame.origin.x,
                                           _overlayView.frame.origin.y,
                                           self.view.frame.size.width,
                                           _overlayView.frame.size.height)];
        [_overlayView setText:text];
        [_overlayView sizeToFit];
        [_overlayView setCenter:CGPointMake(self.view.frame.size.width / 2, _overlayView.frame.size.height / 2)];
        [_overlayView setHidden:NO];
    }
    else {
        [_overlayView setHidden:YES];
    }
}

- (void) returnToMainFrame {
#if !TARGET_OS_TV
    [self closeStreamSettings];
#endif
    // Let go of anything still held on the host
    [KeyboardSupport releaseAllKeys];
    
    // Reset display mode back to default
    [self updatePreferredDisplayMode:NO];
    
    [_statsUpdateTimer invalidate];
    _statsUpdateTimer = nil;
    
    [self.navigationController popToRootViewControllerAnimated:YES];
}

// This will fire if the user opens control center or gets a low battery message
- (void)applicationWillResignActive:(NSNotification *)notification {
    // Key-ups won't reach us while another app or system UI is in front
    [KeyboardSupport releaseAllKeys];
    
    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
    }
    
#if !TARGET_OS_TV
    // Moonlight on a PC doesn't mind losing the focus, and neither do we, unless the
    // user wants to
    if (MLAppSwitching.mode != MLAppSwitchModeEnd) {
        return;
    }
    
    // Terminate the stream if the app is inactive for 60 seconds
    Log(LOG_I, @"Starting inactivity termination timer");
    _inactivityTimer = [NSTimer scheduledTimerWithTimeInterval:60
                                                      target:self
                                                    selector:@selector(inactiveTimerExpired:)
                                                    userInfo:nil
                                                     repeats:NO];
#endif
}

- (void)inactiveTimerExpired:(NSTimer*)timer {
    Log(LOG_I, @"Terminating stream after inactivity");

    [self returnToMainFrame];
    
    _inactivityTimer = nil;
}

- (void)applicationDidBecomeActive:(NSNotification *)notification {
#if !TARGET_OS_TV
    [self returnFromBackground];
#endif
    
    // Stop the background timer, since we're foregrounded again
    if (_inactivityTimer != nil) {
        Log(LOG_I, @"Stopping inactivity timer after becoming active again");
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
}

// This fires when the home button is pressed
- (void)applicationDidEnterBackground:(UIApplication *)application {
#if !TARGET_OS_TV
    if (_connected && MLAppSwitching.mode != MLAppSwitchModeEnd) {
        [self continueInBackground];
        return;
    }
#endif
    
    Log(LOG_I, @"Terminating stream immediately for backgrounding");

    if (_inactivityTimer != nil) {
        [_inactivityTimer invalidate];
        _inactivityTimer = nil;
    }
    
    [self returnToMainFrame];
}

#if !TARGET_OS_TV
// The sound keeps us running in the background, so the connection stays up
- (void)continueInBackground {
    Log(LOG_I, @"Keeping the stream in the background");
    _inBackground = YES;
    [Connection setMuted:MLAppSwitching.mutes];
    [self updateBackgroundVideo];
}

- (void)updateBackgroundVideo {
    if (!_inBackground) {
        return;
    }
    BOOL window = _streamMan.renderer.pictureInPicture.active;
    _streamMan.renderer.output = window ? MLVideoOutputWindow : MLVideoOutputNone;
    
    // Nobody sees it without the window, so don't use the battery and data forever
    [_inactivityTimer invalidate];
    _inactivityTimer = nil;
    NSInteger minutes = MLAppSwitching.minutes;
    if (!window && minutes > 0) {
        _inactivityTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60
                                                            target:self
                                                          selector:@selector(inactiveTimerExpired:)
                                                          userInfo:nil
                                                           repeats:NO];
    }
}

- (void)returnFromBackground {
    if (!_inBackground) {
        return;
    }
    Log(LOG_I, @"Back from the background");
    _inBackground = NO;
    [Connection setMuted:NO];
    _streamMan.renderer.output = MLVideoOutputScreen;
    [_streamMan.renderer.pictureInPicture stop];
    
    if (_lostInBackground) {
        // Connect again without asking
        _lostInBackground = NO;
        [MLTailnet returnedFromBackground];
        [self reconnect];
        return;
    }
    if (self.presentedViewController == nil) {
        [_streamView becomeFirstResponder];
    }
    if (_captureOnReturn) {
        _captureOnReturn = NO;
        [KeyboardSupport setInputCaptured:YES];
    }
    [self setNeedsUpdateOfPrefersPointerLocked];
}

- (void)updatePictureInPicture {
    MLPictureInPicture* pictureInPicture = _streamMan.renderer.pictureInPicture;
    pictureInPicture.automatic = MLAppSwitching.mode == MLAppSwitchModeWindow;
    __weak typeof(self) weakSelf = self;
    pictureInPicture.changed = ^(BOOL active) {
        [weakSelf updateBackgroundVideo];
    };
}

- (void)inputAction:(NSNotification *)notification {
    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* settings = [dataMan getSettings];
    switch ((MLInputAction)[notification.object integerValue]) {
        case MLInputActionStatistics:
            settings.statsOverlay = !settings.statsOverlay;
            [dataMan saveSettings:settings];
            [self applyLiveSettings];
            break;
        case MLInputActionTouchMode:
            [self toggleTouchMode];
            break;
        case MLInputActionTypeClipboard:
            [self typeClipboard];
            break;
        case MLInputActionLeave:
            [self leaveForDevice];
            break;
        case MLInputActionPictureFit:
            [self nextScalingMode];
            break;
        case MLInputActionResetZoom:
            [self resetZoom];
            break;
        case MLInputActionSmallWindow:
            [_streamMan.renderer.pictureInPicture start];
            break;
        case MLInputActionSettings:
            [self showStreamSettings];
            break;
        case MLInputActionCapture:
        case MLInputActionQuit:
            break;
    }
}

// Types this device's clipboard on the host, so it works in any program there
- (void)typeClipboard {
    NSString* text = [[UIPasteboard generalPasteboard].string stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    if (text.length == 0) {
        [self showInputHint:@"There's no text on the clipboard" symbol:@"doc.on.clipboard"];
        return;
    }
    const char* utf8 = text.UTF8String;
    LiSendUtf8TextEvent(utf8, (unsigned int)strlen(utf8));
}

- (void)edgeSwiped:(UIScreenEdgePanGestureRecognizer*)gesture {
    // Wait for a deliberate swipe, so a tap or short drag near the edge of
    // the screen (like on a dock at the side of the host's desktop) doesn't
    // end the stream
    if (gesture.state != UIGestureRecognizerStateEnded ||
        [gesture translationInView:self.view].x < MIN_EXIT_SWIPE_DISTANCE) {
        return;
    }
    
    Log(LOG_I, @"User swiped to end stream");
    
    [self returnToMainFrame];
}
#endif

- (void) connectionStarted {
    Log(LOG_I, @"Connection started");
    dispatch_async(dispatch_get_main_queue(), ^{
        // Leave the spinner spinning until it's obscured by
        // the first frame of video.
        self->_stageLabel.hidden = YES;
        self->_tipLabel.hidden = YES;
        
        [self->_streamView showOnScreenControls];
        
        [self->_controllerSupport connectionEstablished];
        
#if !TARGET_OS_TV
        if ([self hasHardwareInput]) {
            NSMutableArray* hints = [NSMutableArray arrayWithObject:@"Globe+H goes to the iPad"];
            if ([UIDevice currentDevice].userInterfaceIdiom != UIUserInterfaceIdiomPad) {
                [hints removeAllObjects];
            }
            NSString* capture = [MLShortcuts labelFor:@"capture"];
            if (capture != nil) {
                [hints addObject:[capture stringByAppendingString:@" frees the mouse and keyboard"]];
            }
            NSString* quit = [MLShortcuts labelFor:@"quit"];
            if (quit != nil) {
                [hints addObject:[quit stringByAppendingString:@" ends the stream"]];
            }
            [self showInputHint:hints.count > 0 ? [hints componentsJoinedByString:@" · "] : @"The keyboard and mouse go to the PC"
                         symbol:@"keyboard"];
            
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (![KeyboardSupport streamOwnsKeyboard]) {
                    return;
                }
                if ([weakSelf isInSmallWindow]) {
                    // iPadOS only lets us lock the pointer in full screen
                    [weakSelf showInputHint:@"Make Sunward full screen, so the mouse stays in and the picture is bigger"
                                     symbol:@"arrow.up.left.and.arrow.down.right" duration:6];
                }
                else if (MLStreamMenu.remindsToLock) {
                    [weakSelf showLockHint];
                }
            });
        }
        [self addStreamMenu];
        [self updateStatusView];
        self->_connected = YES;
        [self updatePictureInPicture];
#endif
        
        [self setStatsOverlayVisible:self->_settings.statsOverlay];
    });
}

- (void)connectionTerminated:(int)errorCode {
    Log(LOG_I, @"Connection terminated: %d", errorCode);
    
    unsigned int portFlags = LiGetPortFlagsFromTerminationErrorCode(errorCode);
    unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443, portFlags);
    
    dispatch_async(dispatch_get_main_queue(), ^{
        // Allow the display to go to sleep now
        [UIApplication sharedApplication].idleTimerDisabled = NO;
#if !TARGET_OS_TV
        if (self->_inBackground && errorCode != ML_ERROR_GRACEFUL_TERMINATION) {
            // Nobody is there to read a message: connect again on return
            self->_lostInBackground = YES;
            [self->_streamMan.renderer.pictureInPicture stop];
            return;
        }
        [self closeStreamSettings];
#endif
        
        NSString* title;
        NSString* message;
        
        if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
            title = @"Connection Error";
            message = @"Your device's network connection is blocking Sunward. Streaming may not work while connected to this network.";
        }
        else {
            switch (errorCode) {
                case ML_ERROR_GRACEFUL_TERMINATION:
                    [self returnToMainFrame];
                    return;
                    
                case ML_ERROR_NO_VIDEO_TRAFFIC:
                    title = @"Connection Error";
                    message = @"No video received from host.";
                    if (portFlags != 0) {
                        char failingPorts[256];
                        LiStringifyPortFlags(portFlags, "\n", failingPorts, sizeof(failingPorts));
                        message = [message stringByAppendingString:[NSString stringWithFormat:@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts]];
                    }
                    break;
                    
                case ML_ERROR_NO_VIDEO_FRAME:
                    title = @"Connection Error";
                    message = @"Your network connection isn't performing well. Reduce your video bitrate setting or try a faster connection.";
                    break;
                    
                case ML_ERROR_UNEXPECTED_EARLY_TERMINATION:
                case ML_ERROR_PROTECTED_CONTENT:
                    title = @"Connection Error";
                    message = @"Something went wrong on your host PC when starting the stream.\n\nMake sure you don't have any DRM-protected content open on your host PC. You can also try restarting your host PC.\n\nIf the issue persists, try reinstalling your GPU drivers and GeForce Experience.";
                    break;
                    
                case ML_ERROR_FRAME_CONVERSION:
                    title = @"Connection Error";
                    message = @"The host PC reported a fatal video encoding error.\n\nTry disabling HDR mode, changing the streaming resolution, or changing your host PC's display resolution.";
                    break;
                    
                default:
                {
                    NSString* errorString;
                    if (abs(errorCode) > 1000) {
                        // We'll assume large errors are hex values
                        errorString = [NSString stringWithFormat:@"%08X", (uint32_t)errorCode];
                    }
                    else {
                        // Smaller values will just be printed as decimal (probably errno.h values)
                        errorString = [NSString stringWithFormat:@"%d", errorCode];
                    }
                    
                    title = @"Connection Terminated";
                    message = [NSString stringWithFormat: @"The connection was terminated\n\nError code: %@", errorString];
                    break;
                }
            }
        }
        
        UIAlertController* conTermAlert = [UIAlertController alertControllerWithTitle:title
                                                                              message:message
                                                                       preferredStyle:UIAlertControllerStyleAlert];
        [Utils addHelpOptionToDialog:conTermAlert];
        [conTermAlert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self returnToMainFrame];
        }]];
        [self presentViewController:conTermAlert animated:YES completion:nil];
    });

    [_streamMan stopStream];
}

- (void) stageStarting:(const char*)stageName {
    Log(LOG_I, @"Starting %s", stageName);
    dispatch_async(dispatch_get_main_queue(), ^{
        NSString* lowerCase = [NSString stringWithFormat:@"%s in progress...", stageName];
        NSString* titleCase = [[[lowerCase substringToIndex:1] uppercaseString] stringByAppendingString:[lowerCase substringFromIndex:1]];
        [self->_stageLabel setText:titleCase];
        [self->_stageLabel sizeToFit];
        self->_stageLabel.center = CGPointMake(self.view.frame.size.width / 2, self->_stageLabel.center.y);
    });
}

- (void) stageComplete:(const char*)stageName {
}

- (void) stageFailed:(const char*)stageName withError:(int)errorCode portTestFlags:(int)portTestFlags {
    Log(LOG_I, @"Stage %s failed: %d", stageName, errorCode);
    
    unsigned int portTestResults = LiTestClientConnectivity(CONN_TEST_SERVER, 443, portTestFlags);

    dispatch_async(dispatch_get_main_queue(), ^{
        // Allow the display to go to sleep now
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        
        NSString* message = [NSString stringWithFormat:@"%s failed with error %d", stageName, errorCode];
        if (portTestFlags != 0) {
            char failingPorts[256];
            LiStringifyPortFlags(portTestFlags, "\n", failingPorts, sizeof(failingPorts));
            message = [message stringByAppendingString:[NSString stringWithFormat:@"\n\nCheck your firewall and port forwarding rules for port(s):\n%s", failingPorts]];
        }
        if (portTestResults != ML_TEST_RESULT_INCONCLUSIVE && portTestResults != 0) {
            message = [message stringByAppendingString:@"\n\nYour device's network connection is blocking Sunward. Streaming may not work while connected to this network."];
        }
        
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Connection Failed"
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [Utils addHelpOptionToDialog:alert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self returnToMainFrame];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    });
    
    [_streamMan stopStream];
}

- (void) launchFailed:(NSString*)message {
    Log(LOG_I, @"Launch failed: %@", message);
    
    dispatch_async(dispatch_get_main_queue(), ^{
        // Allow the display to go to sleep now
        [UIApplication sharedApplication].idleTimerDisabled = NO;
        
        UIAlertController* alert = [UIAlertController alertControllerWithTitle:@"Connection Error"
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [Utils addHelpOptionToDialog:alert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
            [self returnToMainFrame];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    });
}

- (void)rumble:(unsigned short)controllerNumber lowFreqMotor:(unsigned short)lowFreqMotor highFreqMotor:(unsigned short)highFreqMotor {
    Log(LOG_I, @"Rumble on gamepad %d: %04x %04x", controllerNumber, lowFreqMotor, highFreqMotor);
    
    [_controllerSupport rumble:controllerNumber lowFreqMotor:lowFreqMotor highFreqMotor:highFreqMotor];
}

- (void) rumbleTriggers:(uint16_t)controllerNumber leftTrigger:(uint16_t)leftTrigger rightTrigger:(uint16_t)rightTrigger {
    Log(LOG_I, @"Trigger rumble on gamepad %d: %04x %04x", controllerNumber, leftTrigger, rightTrigger);
    
    [_controllerSupport rumbleTriggers:controllerNumber leftTrigger:leftTrigger rightTrigger:rightTrigger];
}

- (void) setMotionEventState:(uint16_t)controllerNumber motionType:(uint8_t)motionType reportRateHz:(uint16_t)reportRateHz {
    Log(LOG_I, @"Set motion state on gamepad %d: %02x %u Hz", controllerNumber, motionType, reportRateHz);
    
    [_controllerSupport setMotionEventState:controllerNumber motionType:motionType reportRateHz:reportRateHz];
}

- (void) setControllerLed:(uint16_t)controllerNumber r:(uint8_t)r g:(uint8_t)g b:(uint8_t)b {
    Log(LOG_I, @"Set controller LED on gamepad %d: l%02x%02x%02x", controllerNumber, r, g, b);
    
    [_controllerSupport setControllerLed:controllerNumber r:r g:g b:b];
}

- (void)connectionStatusUpdate:(int)status {
    Log(LOG_W, @"Connection status update: %d", status);

    // The stats overlay takes precedence over these warnings
    if (_statsUpdateTimer != nil) {
        return;
    }
    
    dispatch_async(dispatch_get_main_queue(), ^{
        switch (status) {
            case CONN_STATUS_OKAY:
                [self updateOverlayText:nil];
                break;
                
            case CONN_STATUS_POOR:
                if (self->_streamConfig.bitRate > 5000) {
                    [self updateOverlayText:@"Slow connection to PC\nReduce your bitrate"];
                }
                else {
                    [self updateOverlayText:@"Poor connection to PC"];
                }
                break;
        }
    });
}

- (void) updatePreferredDisplayMode:(BOOL)streamActive {
#if TARGET_OS_TV
    UIWindow* window = self.view.window;
    if (window == nil) {
        window = [[[UIApplication sharedApplication] delegate] window];
    }
    if (window == nil) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                window = ((UIWindowScene*)scene).windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }
    AVDisplayManager* displayManager = [window avDisplayManager];
    
    // This logic comes from Kodi and MrMC
    if (streamActive) {
        int dynamicRange;
        
        if (LiGetCurrentHostDisplayHdrMode()) {
            dynamicRange = 2; // HDR10
        }
        else {
            dynamicRange = 0; // SDR
        }
        
        AVDisplayCriteria* displayCriteria = [[AVDisplayCriteria alloc] initWithRefreshRate:[_settings.framerate floatValue]
                                                                          videoDynamicRange:dynamicRange];
        displayManager.preferredDisplayCriteria = displayCriteria;
    }
    else {
        // Switch back to the default display mode
        displayManager.preferredDisplayCriteria = nil;
    }
#endif
}

- (void) setHdrMode:(bool)enabled {
    Log(LOG_I, @"HDR is now: %s", enabled ? "active" : "inactive");
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updatePreferredDisplayMode:YES];
    });
}

- (void) videoContentShown {
    [_spinner stopAnimating];
    [self.view setBackgroundColor:[UIColor blackColor]];
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    // Dispose of any resources that can be recreated.
}

- (void)gamepadPresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)mousePresenceChanged {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfPrefersPointerLocked];
#endif
}

- (void)inputCaptureChanged:(NSNotification *)notification {
#if !TARGET_OS_TV
    [self setNeedsUpdateOfPrefersPointerLocked];
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
    [self setNeedsUpdateOfScreenEdgesDeferringSystemGestures];
    if (_settingsOpen) {
        return;
    }
    if ([KeyboardSupport inputCaptured]) {
        [self showInputHint:@"Mouse and keyboard captured" symbol:@"lock.fill"];
    }
    else {
        [self showInputHint:@"Released to iPad · ⌃⌥⇧Z to capture again" symbol:@"lock.open.fill"];
    }
    MLHapticTap();
#endif
}

- (void)inputQuitRequested:(NSNotification *)notification {
    Log(LOG_I, @"Keyboard combo requested stream exit");
    
    [self returnToMainFrame];
}

#if !TARGET_OS_TV
- (BOOL)hasHardwareInput {
    return GCKeyboard.coalescedKeyboard != nil || [GCMouse mice].count > 0;
}

// iPadOS acts on shortcuts like Cmd+Space and on trackpad swipes before any app
// sees them. Only Guided Access, which the user has to start, turns them off.
- (BOOL)canLockDevice {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad && !UIAccessibilityIsGuidedAccessEnabled();
}

- (BOOL)isInSmallWindow {
    UIWindow* window = self.view.window;
    CGSize display = window.windowScene.screen.bounds.size;
    return window != nil && window.bounds.size.width * window.bounds.size.height < 0.95 * display.width * display.height;
}

- (void)showLockHint {
    if ([self canLockDevice]) {
        [self showInputHint:@"iPad not locked · The round menu explains how to lock it to this stream"
                     symbol:@"lock.open.fill" duration:6];
    }
}

// Apps can't lock or unlock the iPad themselves, so say exactly what to press
- (void)showLockSteps {
    if (self.presentedViewController != nil) {
        return;
    }
    BOOL locked = UIAccessibilityIsGuidedAccessEnabled();
    NSString* message = locked ?
        @"1. Press the iPad's top button three times quickly.\n2. Enter your passcode, or use Face ID or Touch ID.\n3. Tap End in the top corner.\n\nApple only allows this with the button, not from an app." :
        @"1. Press the iPad's top button three times quickly.\n2. Tap Start if it asks.\n\nOr tell Siri: \"Turn on Guided Access\".\n\nTo unlock, press the button three times again, enter your passcode and tap End.";
    UIAlertController* alert = [UIAlertController alertControllerWithTitle:locked ? @"Unlock the iPad" : @"Lock the iPad to Sunward"
                                                                   message:message preferredStyle:UIAlertControllerStyleAlert];
    // The mouse and keyboard have to work here while it's open
    BOOL wasCaptured = [KeyboardSupport inputCaptured];
    [KeyboardSupport setInputCaptured:NO];
    __weak typeof(self) weakSelf = self;
    void (^closed)(void) = ^{
        [KeyboardSupport setInputCaptured:wasCaptured];
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf->_streamView becomeFirstResponder];
        }
    };
    if (!locked) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Nothing happens?" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action) {
            MLSettingsNavigationController* guide = [SettingsViewController lockGuide];
            guide.closed = closed;
            [weakSelf presentViewController:guide animated:YES completion:nil];
        }]];
    }
    UIAlertAction* done = [UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:^(UIAlertAction* action) {
        closed();
    }];
    [alert addAction:done];
    [self presentViewController:alert animated:YES completion:nil];
}

// An app can't open the Home Screen, but it can get out of the way: with the mouse and
// keyboard freed, one swipe leaves the stream. They're captured again on return.
- (void)leaveForDevice {
    if (UIAccessibilityIsGuidedAccessEnabled()) {
        [self showLockSteps];
        return;
    }
    if ([KeyboardSupport inputCaptured]) {
        _captureOnReturn = YES;
        [KeyboardSupport setInputCaptured:NO];
    }
    NSString* back = KeyboardSupport.commandControlSwapped ? @"Control+Tab" : @"Cmd+Tab";
    [self showInputHint:[self hasHardwareInput] ?
        [NSString stringWithFormat:@"Swipe up or press Globe+H to leave · %@ brings you back", back] :
        @"Swipe up to leave · Open Sunward again to come back" symbol:@"arrow.up.forward.app" duration:8];
}

- (void)guidedAccessChanged:(NSNotification *)notification {
    if (UIAccessibilityIsGuidedAccessEnabled()) {
        [self showInputHint:@"iPad locked · To unlock: top button three times, passcode, then End" symbol:@"lock.fill" duration:8];
    }
    else {
        [self showInputHint:@"iPad unlocked" symbol:@"lock.open.fill"];
    }
}

- (void)addStreamMenu {
    if (_streamMenu != nil || !MLStreamMenu.showsButton) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    _streamMenu = [[MLStreamMenu alloc] initWithItems:^NSArray<MLStreamMenuItem *> *{
        return [weakSelf streamMenuItems] ?: @[];
    }];
    _streamMenu.frame = self.view.bounds;
    _streamMenu.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_streamMenu];
    
    // Dragging the button away from the left edge must not end the stream
    [_exitSwipeRecognizer requireGestureRecognizerToFail:_streamMenu.dragRecognizer];
}

- (NSArray<MLStreamMenuItem *> *)streamMenuItems {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<MLStreamMenuItem *>* items = [NSMutableArray array];
    
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Keyboard" symbol:@"keyboard" handler:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf != nil) {
            [strongSelf->_streamView toggleKeyboard];
        }
    }]];
    if ([self hasHardwareInput]) {
        BOOL captured = [KeyboardSupport inputCaptured];
        [items addObject:[MLStreamMenuItem itemWithTitle:captured ? @"Free mouse" : @"Capture" symbol:captured ? @"cursorarrow.rays" : @"cursorarrow.square" handler:^{
            [KeyboardSupport setInputCaptured:!captured];
        }]];
    }
    BOOL touchscreen = _touchscreen;
    [items addObject:[MLStreamMenuItem itemWithTitle:touchscreen ? @"Use trackpad" : @"Use touch" symbol:touchscreen ? @"hand.draw" : @"hand.tap" handler:^{
        [weakSelf toggleTouchMode];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Settings" symbol:@"gearshape" handler:^{
        [weakSelf showStreamSettings];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Picture fit" symbol:[MLDisplayOptions symbolForScalingMode:_streamView.videoScalingMode] handler:^{
        [weakSelf nextScalingMode];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Status" symbol:@"battery.75percent" handler:^{
        [weakSelf nextStatusMode];
    }]];
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        BOOL locked = UIAccessibilityIsGuidedAccessEnabled();
        [items addObject:[MLStreamMenuItem itemWithTitle:@"Go to iPad" symbol:@"arrow.up.forward.app" handler:^{
            [weakSelf leaveForDevice];
        }]];
        [items addObject:[MLStreamMenuItem itemWithTitle:locked ? @"Unlock iPad" : @"Lock iPad" symbol:locked ? @"lock.open" : @"lock" handler:^{
            [weakSelf showLockSteps];
        }]];
    }
    if (_streamMan.renderer.pictureInPicture != nil && [MLPictureInPicture supported]) {
        [items addObject:[MLStreamMenuItem itemWithTitle:@"Small window" symbol:@"pip.enter" handler:^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (strongSelf != nil) {
                [strongSelf->_streamMan.renderer.pictureInPicture start];
            }
        }]];
    }
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Type clipboard" symbol:@"doc.on.clipboard" handler:^{
        [weakSelf typeClipboard];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Start menu" symbol:@"square.grid.2x2" handler:^{
        [KeyboardSupport tapKey:0x5B ctrl:NO alt:NO shift:NO win:NO];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Task View" symbol:@"rectangle.on.rectangle" handler:^{
        [KeyboardSupport tapKey:0x09 ctrl:NO alt:NO shift:NO win:YES];
    }]];
    // Win+Shift+Right: the active window moves to the next screen, for when this
    // device is a second screen
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Bring window" symbol:@"macwindow.badge.plus" handler:^{
        [KeyboardSupport tapKey:0x27 ctrl:NO alt:NO shift:YES win:YES];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Desktop" symbol:@"desktopcomputer" handler:^{
        [KeyboardSupport tapKey:0x44 ctrl:NO alt:NO shift:NO win:YES];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Escape" symbol:@"escape" handler:^{
        [KeyboardSupport tapKey:0x1B ctrl:NO alt:NO shift:NO win:NO];
    }]];
    [items addObject:[MLStreamMenuItem itemWithTitle:@"Screenshot" symbol:@"camera.viewfinder" handler:^{
        [KeyboardSupport tapKey:0x53 ctrl:NO alt:NO shift:YES win:YES];
    }]];
    if (!CGAffineTransformIsIdentity(_streamView.transform)) {
        [items addObject:[MLStreamMenuItem itemWithTitle:@"Reset zoom" symbol:@"arrow.down.right.and.arrow.up.left" handler:^{
            [weakSelf resetZoom];
        }]];
    }
    MLStreamMenuItem* end = [MLStreamMenuItem itemWithTitle:@"End stream" symbol:@"xmark.circle" handler:^{
        Log(LOG_I, @"Stream menu requested stream exit");
        [weakSelf returnToMainFrame];
    }];
    end.destructive = YES;
    [items addObject:end];
    return items;
}

- (void)toggleTouchMode {
    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* settings = [dataMan getSettings];
    settings.absoluteTouchMode = !_touchscreen;
    [dataMan saveSettings:settings];
    [self applyLiveSettings];
    
    if (settings.absoluteTouchMode) {
        [self showInputHint:AbsoluteTouchHandler.oneFingerScroll ?
            @"Touchscreen · Scroll with one finger, pinch to zoom" :
            @"Touchscreen · Tap to click, scroll with two fingers" symbol:@"hand.tap"];
    }
    else {
        [self showInputHint:@"Trackpad · The whole screen moves the pointer" symbol:@"hand.draw"];
    }
}

// Saved settings that can change without reconnecting
- (void)applyLiveSettings {
    TemporarySettings* settings = [[[DataManager alloc] init] getSettings];
    
    if (settings.absoluteTouchMode != _touchscreen) {
        // Nothing may stay pressed on the host when the touch handling changes
        [KeyboardSupport releaseAllKeys];
        _touchscreen = settings.absoluteTouchMode;
    }
    [_streamView setAbsoluteTouchMode:settings.absoluteTouchMode onscreenControls:[settings.onscreenControls integerValue]];
    int scalingMode = self.streamConfig.copiesMonitor ? (int)MLDisplayOptions.monitorScalingMode : (int)settings.videoScalingMode;
    if (_streamView.videoScalingMode != scalingMode) {
        _streamView.videoScalingMode = scalingMode;
    }
    [self setStatsOverlayVisible:settings.statsOverlay];
    [self updateStatusView];
    [self updatePictureInPicture];
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
}

// Shows this device's clock, battery and connection the way the user wants it
- (void)updateStatusView {
    MLDeviceStatusMode mode = MLDeviceStatusView.preferredMode;
    if (_statusView.mode == mode && (_statusView != nil || mode == MLDeviceStatusModeOff)) {
        [_statusView refresh];
        return;
    }
    [_statusView removeFromSuperview];
    _statusView = nil;
    if (mode != MLDeviceStatusModeOff) {
        _statusView = [[MLDeviceStatusView alloc] initWithMode:mode];
        // Below the round menu, so its button can always be reached
        if (_streamMenu != nil) {
            [self.view insertSubview:_statusView belowSubview:_streamMenu];
        }
        else {
            [self.view addSubview:_statusView];
        }
        if (_statusView.dragRecognizer != nil) {
            [_exitSwipeRecognizer requireGestureRecognizerToFail:_statusView.dragRecognizer];
        }
    }
    // A pinned status makes room for itself
    [self.view setNeedsLayout];
}

- (void)nextStatusMode {
    MLDeviceStatusView.preferredMode = (MLDeviceStatusMode)((MLDeviceStatusView.preferredMode + 1) % MLDeviceStatusModeCount);
    [self updateStatusView];
    [self showInputHint:[@"Device status · " stringByAppendingString:[MLDeviceStatusView nameForMode:MLDeviceStatusView.preferredMode]] symbol:@"battery.75percent"];
}

- (void)showStreamSettings {
    if (self.presentedViewController != nil) {
        return;
    }
    // The mouse and keyboard work in the settings while they're open
    BOOL wasCaptured = [KeyboardSupport inputCaptured];
    _settingsOpen = YES;
    [KeyboardSupport setInputCaptured:NO];
    
    __weak typeof(self) weakSelf = self;
    SettingsViewController* settings = [[SettingsViewController alloc] initForStreamWithChangeHandler:^{
        [weakSelf applyLiveSettings];
    } reconnectHandler:^{
        [weakSelf reconnect];
    }];
    settings.connectedWith = _connectedWith;
    MLSettingsNavigationController* nav = [[MLSettingsNavigationController alloc] initWithRootViewController:settings];
    __weak SettingsViewController* weakSettings = settings;
    nav.closed = ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        [KeyboardSupport setInputCaptured:wasCaptured];
        strongSelf->_settingsOpen = NO;
        strongSelf->_connectedWith = weakSettings.connectedWith ?: strongSelf->_connectedWith;
        [strongSelf->_streamView becomeFirstResponder];
    };
    [self presentViewController:nav animated:YES completion:nil];
}

// Make way for an alert, or for leaving the stream
- (void)closeStreamSettings {
    if ([self.presentedViewController isKindOfClass:[MLSettingsNavigationController class]]) {
        [self dismissViewControllerAnimated:NO completion:nil];
    }
}

- (void)reconnect {
    Log(LOG_I, @"Reconnecting to apply new settings");
    UIViewController* root = self.navigationController.viewControllers.firstObject;
    if ([root isKindOfClass:[MainFrameViewController class]]) {
        [(MainFrameViewController*)root reconnectAfterReturning];
    }
    if (self.presentedViewController != nil) {
        [self dismissViewControllerAnimated:YES completion:^{
            [self returnToMainFrame];
        }];
    }
    else {
        [self returnToMainFrame];
    }
}

// Show everything -> fill -> stretch, kept for the next stream
- (void)nextScalingMode {
    int mode = (_streamView.videoScalingMode + 1) % (VIDEO_SCALING_STRETCH + 1);
    _streamView.videoScalingMode = mode;
    
    if (self.streamConfig.copiesMonitor) {
        MLDisplayOptions.monitorScalingMode = mode;
    }
    else {
        DataManager* dataMan = [[DataManager alloc] init];
        TemporarySettings* settings = [dataMan getSettings];
        settings.videoScalingMode = (typeof(settings.videoScalingMode))mode;
        [dataMan saveSettings:settings];
    }
    
    CGSize picture = CGSizeMake(self.streamConfig.width, self.streamConfig.height);
    [self showInputHint:[NSString stringWithFormat:@"%@ · %@", [MLDisplayOptions nameForScalingMode:mode],
                         [MLDisplayOptions descriptionForPicture:picture scalingMode:mode onScreen:_streamView.bounds.size]]
                 symbol:[MLDisplayOptions symbolForScalingMode:mode]];
}

- (void)resetZoom {
    [UIView animateWithDuration:0.25 animations:^{
        self->_streamView.transform = CGAffineTransformIdentity;
    }];
}

- (void)showInputHint:(NSString*)text symbol:(NSString*)symbol {
    [self showInputHint:text symbol:symbol duration:3];
}

// A small pill at the top of the stream that fades away by itself
- (void)showInputHint:(NSString*)text symbol:(NSString*)symbol duration:(NSTimeInterval)duration {
    [_inputHintView removeFromSuperview];
    
    UIVisualEffectView* pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    pill.userInteractionEnabled = NO;
    pill.layer.cornerRadius = 18;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.layer.borderWidth = 1;
    pill.layer.borderColor = MLBorderColor().CGColor;
    pill.clipsToBounds = YES;
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    
    UIImageView* icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.tintColor = MLSecondaryTextColor();
    icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
    
    UILabel* label = [[UILabel alloc] init];
    label.text = text;
    label.textColor = MLTextColor();
    label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    
    UIStackView* row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label]];
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [pill.contentView addSubview:row];
    [self.view addSubview:pill];
    
    UILayoutGuide* safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [row.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor constant:9],
        [row.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor constant:-9],
        [row.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor constant:16],
        [row.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor constant:-16],
        [pill.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [pill.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [pill.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor constant:-32],
    ]];
    _inputHintView = pill;
    
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    pill.alpha = 0;
    if (!reduceMotion) {
        pill.transform = CGAffineTransformMakeTranslation(0, -12);
    }
    [UIView animateWithDuration:0.25 animations:^{
        pill.alpha = 1;
        pill.transform = CGAffineTransformIdentity;
    }];
    [UIView animateWithDuration:0.4 delay:duration options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        pill.alpha = 0;
    } completion:^(BOOL finished) {
        if (finished) {
            [pill removeFromSuperview];
        }
    }];
}
#endif

- (void) streamExitRequested {
    Log(LOG_I, @"Gamepad combo requested stream exit");
    
    [self returnToMainFrame];
}

- (void)userInteractionBegan {
    // Disable hiding home bar when user is interacting.
    // iOS will force it to be shown anyway, but it will
    // also discard our edges deferring system gestures unless
    // we willingly give up home bar hiding preference.
    _userIsInteracting = YES;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

- (void)userInteractionEnded {
    // Enable home bar hiding again if conditions allow
    _userIsInteracting = NO;
#if !TARGET_OS_TV
    [self setNeedsUpdateOfHomeIndicatorAutoHidden];
#endif
}

#if !TARGET_OS_TV
// Require a confirmation when streaming to activate a system gesture
- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures {
    return [KeyboardSupport inputCaptured] ? UIRectEdgeAll : UIRectEdgeNone;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
    if ([_controllerSupport getConnectedGamepadCount] > 0 &&
        [_streamView getCurrentOscState] == OnScreenControlsLevelOff &&
        _userIsInteracting == NO) {
        // Autohide the home bar when a gamepad is connected
        // and the on-screen controls are disabled. We can't
        // do this all the time because any touch on the display
        // will cause the home indicator to reappear, and our
        // preferredScreenEdgesDeferringSystemGestures will also
        // be suppressed (leading to possible errant exits of the
        // stream).
        return YES;
    }
    
    if ([KeyboardSupport inputCaptured] &&
        [GCMouse mice].count > 0 &&
        [_streamView getCurrentOscState] == OnScreenControlsLevelOff &&
        _userIsInteracting == NO) {
        // Same for a captured mouse or trackpad (an iPad with a Magic Keyboard)
        return YES;
    }
    
    return NO;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 270100 // Xcode 27
- (UIVerticalBarBehavior)preferredVerticalBarBehavior API_AVAILABLE(ios(27.1)) {
    // The stream is fullscreen video, so keep the vertical bar on
    // displays like the inner display of iPhone Duo out of the way
    return UIVerticalBarBehaviorDisabled;
}
#endif

- (BOOL)prefersPointerLocked {
    // Pointer lock breaks the UIKit mouse APIs, which is a problem because
    // GCMouse is horribly broken on iOS 14.0 for certain mice. Only lock
    // the cursor if there is a GCMouse present. Ctrl+Option+Shift+Z frees it.
    return [GCMouse mice].count > 0 && [KeyboardSupport inputCaptured];
}
#endif

@end
