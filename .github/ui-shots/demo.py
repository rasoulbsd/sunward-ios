"""Adds demo data to the app for the simulator screenshots. Changes only the runner's copy of the code."""
P = "Limelight/ViewControllers/MainFrameViewController.m"
s = open(P).read()
anchor = "    _discMan = [[DiscoveryManager alloc] initWithHosts:[hostList allObjects] andCallback:self];\n"
assert s.count(anchor) == 1
s = s.replace(anchor, anchor + """    if (getenv("SUNWARD_DEMO") != NULL) {
        [self performSelector:@selector(showDemo:) withObject:@(getenv("SUNWARD_DEMO")) afterDelay:3];
    }
""")
demo = r"""
- (TemporaryHost*)demoHost:(NSString*)name state:(State)state pair:(PairState)pair game:(NSString*)game {
    TemporaryHost* host = [[TemporaryHost alloc] init];
    host.name = name; host.uuid = name; host.state = state; host.pairState = pair; host.currentGame = game;
    host.appList = [NSSet set];
    return host;
}

- (void)showDemo:(NSString*)mode {
    [_discMan stopDiscovery];
    if ([mode isEqualToString:@"empty"]) { return; }
    BOOL store = [mode hasPrefix:@"store-"]; // For the App Store page
    if (store) { mode = [mode substringFromIndex:6]; }
    // The simulator's own screenshots of an iPad are upright, with black bars around this landscape app
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 7 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        UIWindow* window = self.view.window;
        UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat preferredFormat];
        format.opaque = YES;
        format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
        UIImage* image = [[[UIGraphicsImageRenderer alloc] initWithSize:window.bounds.size format:format] imageWithActions:^(UIGraphicsImageRendererContext* c) {
            [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:YES];
        }];
        NSString* folder = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        [UIImagePNGRepresentation(image) writeToFile:[folder stringByAppendingPathComponent:@"shot.png"] atomically:YES];
    });
    TemporaryHost* pc = [self demoHost:store ? @"Gaming PC" : @"DESKTOP" state:StateOnline pair:PairStatePaired game:[mode isEqualToString:@"apps"] ? @"2" : @"0"];
    if ([mode isEqualToString:@"hosts"] || [mode isEqualToString:@"one"]) {
        [hostList removeAllObjects];
        [hostList addObject:pc];
        if ([mode isEqualToString:@"hosts"]) {
            [hostList addObject:[self demoHost:@"Living room" state:StateOffline pair:PairStatePaired game:nil]];
            [hostList addObject:[self demoHost:store ? @"Office" : @"New PC" state:StateOnline pair:store ? PairStatePaired : PairStateUnpaired game:store ? @"0" : nil]];
        }
        [self updateHosts];
    }
    else if ([mode isEqualToString:@"apps"]) {
        NSMutableSet* apps = [NSMutableSet set];
        NSArray* names = store ? @[@"Desktop", @"Extended screen", @"Games", @"Photo editing", @"Music"] : @[@"Stream only", @"Duplicate", @"Steam Big Picture", @"A game with a long name that needs two lines"];
        for (NSUInteger i = 0; i < names.count; i++) {
            TemporaryApp* app = [[TemporaryApp alloc] init];
            app.id = [NSString stringWithFormat:@"%d", (int)i + 1]; app.name = names[i]; app.host = pc;
            [apps addObject:app];
            if (store || i < 2) {
                UIView* art = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 300, 400)];
                art.backgroundColor = MLCardColor();
                MLPCSceneView* scene = [[MLPCSceneView alloc] initWithWidth:220];
                [scene setSun:store && i % 2 ? MLSunOnLine : MLSunUp animated:NO];
                scene.center = CGPointMake(150, 160);
                [art addSubview:scene];
                UIImage* image = [[[UIGraphicsImageRenderer alloc] initWithSize:art.bounds.size] imageWithActions:^(UIGraphicsImageRendererContext* c) { [art.layer renderInContext:c.CGContext]; }];
                NSString* path = [AppAssetManager boxArtPathForApp:app];
                [[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
                [UIImagePNGRepresentation(image) writeToFile:path atomically:YES];
            }
        }
        pc.appList = apps;
        _selectedHost = pc;
        [self updateTitle];
        [self updateAppsForHost:pc];
    }
    else if ([mode isEqualToString:@"settings"]) {
        [self showSettings];
    }
    else if ([mode isEqualToString:@"setup"]) {
        [self presentViewController:[SettingsViewController setupGuide] animated:NO completion:nil];
    }
    else if ([mode isEqualToString:@"shortcuts"]) {
        [self presentViewController:[[MLSettingsNavigationController alloc] initWithRootViewController:[[ShortcutsViewController alloc] init]] animated:NO completion:nil];
    }
    else if ([mode isEqualToString:@"trackpad"]) {
        [self presentViewController:[[MLSettingsNavigationController alloc] initWithRootViewController:[[NSClassFromString(@"MLTrackpadSettingsViewController") alloc] init]] animated:NO completion:nil];
    }
    else if ([mode isEqualToString:@"lock"]) {
        [self presentViewController:[SettingsViewController lockGuide] animated:NO completion:nil];
    }
    else if ([mode isEqualToString:@"menu"]) {
        NSArray* rows = @[@[@"Keyboard", @"keyboard"], @[@"Trackpad", @"hand.draw"], @[@"Settings", @"gearshape"], @[@"Statistics", @"chart.bar"], @[@"Release mouse", @"lock.open"], @[@"Disconnect", @"xmark.circle"]];
        MLStreamMenu* menu = [[MLStreamMenu alloc] initWithItems:^NSArray<MLStreamMenuItem*>*{
            NSMutableArray* items = [NSMutableArray array];
            for (NSArray* row in rows) {
                MLStreamMenuItem* item = [MLStreamMenuItem itemWithTitle:row[0] symbol:row[1] handler:^{}];
                item.destructive = [row[0] isEqualToString:@"Disconnect"];
                [items addObject:item];
            }
            return items;
        }];
        UIView* window = self.navigationController.view;
        menu.frame = window.bounds;
        menu.backgroundColor = [UIColor colorWithRed:0.45 green:0.58 blue:0.68 alpha:1];
        [window addSubview:menu];
        [menu layoutIfNeeded];
        [menu performSelector:NSSelectorFromString(@"openPanel")];
    }
}

"""
i = s.rindex("@end")
s = s[:i] + "#if !TARGET_OS_TV" + demo + "#endif\n" + s[i:]
s = s.replace('#import "ComputerScrollView.h"\n', '#import "ComputerScrollView.h"\n#import "StreamMenu.h"\n#import "ShortcutsViewController.h"\n', 1)
open(P, "w").write(s)
