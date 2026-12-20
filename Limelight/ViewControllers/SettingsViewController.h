//
//  SettingsViewController.h
//  Moonlight
//
//  Created by Diego Waxemberg on 10/27/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import <UIKit/UIKit.h>
#import "AppDelegate.h"
#import "TailnetViewController.h"

@class MLSettingsNavigationController;

// Present inside an MLSettingsNavigationController. Changes are saved as they're made.
@interface SettingsViewController : UITableViewController

// Lets the Tailscale page add PCs to the main screen
@property (nonatomic, copy) MLAddPCHandler addPC;

// For a running stream: changed is called after each change, to apply what can be
// applied right away. The page offers to reconnect for the rest.
- (instancetype)initForStreamWithChangeHandler:(void (^)(void))changed reconnectHandler:(void (^)(void))reconnect;
// What the stream was started with, so the offer to reconnect stays until it's taken.
// Filled in when the page first appears; pass it on to the next page of the same stream.
@property (nonatomic, copy) NSString* connectedWith;

// Permissions and what to turn on in iOS, with what's done already
+ (MLSettingsNavigationController*)setupGuide;
// True once: the first time the app opens
+ (BOOL)shouldOfferSetup;
+ (MLSettingsNavigationController*)lockGuide;

@end

// The settings sheet
@interface MLSettingsNavigationController : UINavigationController

// Called after the sheet is gone, however it was closed
@property (nonatomic, copy) void (^closed)(void);

@end
