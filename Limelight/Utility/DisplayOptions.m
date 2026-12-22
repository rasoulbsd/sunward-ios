//
//  DisplayOptions.m
//  Moonlight
//

#import "DisplayOptions.h"
#import "MLTheme.h"
#import "Utils.h"
#import "DataManager.h"

#import <VideoToolbox/VideoToolbox.h>

static NSString* const kDisplayScaleKey = @"ml.display.scale";
static NSString* const kMonitorScalingKey = @"ml.display.monitorScaling";
static NSString* const kDefaultsAppliedKey = @"ml.display.defaultsApplied";

@implementation MLDisplayOptions

+ (NSString*)deviceName {
    return [UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"iPad" : @"iPhone";
}

+ (NSString*)nameForShape:(MLPictureShape)shape {
    switch (shape) {
        case MLPictureShapeMatchDisplay: return [@"Match this " stringByAppendingString:[self deviceName]];
        case MLPictureShape16x9: return @"16:9";
        case MLPictureShape16x10: return @"16:10";
        case MLPictureShape3x2: return @"3:2";
        case MLPictureShape4x3: return @"4:3";
        case MLPictureShape21x9: return @"21:9";
        default: return @"Custom";
    }
}

+ (NSString*)detailForShape:(MLPictureShape)shape {
    switch (shape) {
        case MLPictureShapeMatchDisplay: return @"Asks the PC for exactly this screen's shape. Works when Sunshine is set to change the PC's resolution.";
        case MLPictureShape16x9: return @"Most monitors and TVs, and almost every game";
        case MLPictureShape16x10: return @"Many laptops";
        case MLPictureShape3x2: return @"Surface and some laptops";
        case MLPictureShape4x3: return @"Classic iPad shape and older monitors";
        case MLPictureShape21x9: return @"Ultrawide monitors";
        default: return @"Type a width and height";
    }
}

+ (NSString*)nameForScalingMode:(NSInteger)mode {
    switch (mode) {
        case VIDEO_SCALING_FILL: return @"Fill the screen";
        case VIDEO_SCALING_STRETCH: return @"Stretch";
        default: return @"Show everything";
    }
}

+ (NSString*)detailForScalingMode:(NSInteger)mode {
    switch (mode) {
        case VIDEO_SCALING_FILL: return @"No black bars. The edges that don't fit are cut off.";
        case VIDEO_SCALING_STRETCH: return @"No black bars and nothing cut off, but the picture is distorted.";
        default: return @"The whole picture, with black bars where the shapes differ.";
    }
}

+ (NSString*)symbolForScalingMode:(NSInteger)mode {
    switch (mode) {
        case VIDEO_SCALING_FILL: return @"rectangle.fill";
        case VIDEO_SCALING_STRETCH: return @"arrow.up.and.down";
        default: return @"rectangle.center.inset.filled";
    }
}

+ (NSArray<NSValue*>*)sizesForShape:(MLPictureShape)shape {
    NSArray<NSValue*>* sizes;
    switch (shape) {
        case MLPictureShape16x9:
            sizes = @[@(CGSizeMake(3840, 2160)), @(CGSizeMake(2560, 1440)), @(CGSizeMake(1920, 1080)), @(CGSizeMake(1280, 720)), @(CGSizeMake(640, 360))];
            break;
        case MLPictureShape16x10:
            sizes = @[@(CGSizeMake(3840, 2400)), @(CGSizeMake(2560, 1600)), @(CGSizeMake(1920, 1200)), @(CGSizeMake(1280, 800))];
            break;
        case MLPictureShape3x2:
            sizes = @[@(CGSizeMake(2736, 1824)), @(CGSizeMake(2160, 1440)), @(CGSizeMake(1620, 1080)), @(CGSizeMake(1080, 720))];
            break;
        case MLPictureShape4x3:
            sizes = @[@(CGSizeMake(2732, 2048)), @(CGSizeMake(2048, 1536)), @(CGSizeMake(1600, 1200)), @(CGSizeMake(1440, 1080)), @(CGSizeMake(1024, 768))];
            break;
        case MLPictureShape21x9:
            sizes = @[@(CGSizeMake(3440, 1440)), @(CGSizeMake(2560, 1080))];
            break;
        default:
            return @[];
    }
    if (!VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC)) {
        // Devices without HEVC are too old for 4K
        sizes = [sizes filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSValue* size, NSDictionary* bindings) {
            return size.CGSizeValue.width < 3840;
        }]];
    }
    return sizes;
}

+ (MLPictureShape)shapeForSettings:(TemporarySettings*)settings {
    if (settings.resolutionMode != RESOLUTION_MODE_FIXED) {
        return MLPictureShapeMatchDisplay;
    }
    CGSize size = CGSizeMake([settings.width integerValue], [settings.height integerValue]);
    for (NSInteger shape = MLPictureShape16x9; shape < MLPictureShapeCustom; shape++) {
        if ([[self sizesForShape:(MLPictureShape)shape] containsObject:@(size)]) {
            return (MLPictureShape)shape;
        }
    }
    return MLPictureShapeCustom;
}

+ (CGFloat)displayScale {
    CGFloat scale = [[NSUserDefaults standardUserDefaults] doubleForKey:kDisplayScaleKey];
    return scale >= 0.25 && scale <= 1.0 ? scale : 1.0;
}

+ (void)setDisplayScale:(CGFloat)scale {
    [[NSUserDefaults standardUserDefaults] setDouble:scale forKey:kDisplayScaleKey];
}

+ (CGSize)displaySizeForWindow:(UIWindow*)window safeArea:(BOOL)safeArea scale:(CGFloat)scale {
    CGSize size = [Utils getDisplayResolutionForWindow:window safeArea:safeArea];
    if (scale >= 1.0) {
        return size;
    }
    // Video encoders require even dimensions
    return CGSizeMake(MAX(256L, lround(size.width * scale) & ~1L), MAX(256L, lround(size.height * scale) & ~1L));
}

+ (void)applyDefaultsForWindow:(UIWindow*)window {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if (window == nil || [defaults boolForKey:kDefaultsAppliedKey]) {
        return;
    }
    [defaults setBool:YES forKey:kDefaultsAppliedKey];

    DataManager* dataMan = [[DataManager alloc] init];
    TemporarySettings* settings = [dataMan getSettings];
    if (settings.resolutionMode != RESOLUTION_MODE_FIXED || [settings.width integerValue] != 1280 || [settings.height integerValue] != 720 ||
        [settings.bitrate integerValue] != 10000 || settings.videoScalingMode != VIDEO_SCALING_FIT) {
        return;
    }
    settings.resolutionMode = RESOLUTION_MODE_FULL;
    settings.bitrate = @([self recommendedBitrateForSize:[self streamSizeForSettings:settings window:window] frameRate:[settings.framerate integerValue]]);
    [dataMan saveSettings:settings];
    Log(LOG_I, @"Matching the display by default");
}

+ (CGSize)streamSizeForSettings:(TemporarySettings*)settings window:(UIWindow*)window {
    if (settings.resolutionMode != RESOLUTION_MODE_FIXED) {
        return [self displaySizeForWindow:window safeArea:settings.resolutionMode == RESOLUTION_MODE_SAFE_AREA scale:self.displayScale];
    }
    return CGSizeMake([settings.width integerValue], [settings.height integerValue]);
}

+ (BOOL)copiesMonitor:(NSString*)appName {
    return appName != nil && [appName caseInsensitiveCompare:@"Duplicate"] == NSOrderedSame;
}

+ (CGSize)monitorSize {
    return CGSizeMake(1920, 1080);
}

+ (NSInteger)monitorScalingMode {
    NSNumber* mode = [[NSUserDefaults standardUserDefaults] objectForKey:kMonitorScalingKey];
    return mode != nil ? MAX(VIDEO_SCALING_FIT, MIN(VIDEO_SCALING_STRETCH, [mode integerValue])) : VIDEO_SCALING_STRETCH;
}

+ (void)setMonitorScalingMode:(NSInteger)mode {
    [[NSUserDefaults standardUserDefaults] setInteger:mode forKey:kMonitorScalingKey];
}

// From Moonlight Qt:
// https://github.com/moonlight-stream/moonlight-qt/blob/master/app/settings/streamingpreferences.cpp
+ (NSInteger)recommendedBitrateForSize:(CGSize)size frameRate:(NSInteger)frameRate {
    // Don't scale bitrate linearly beyond 60 FPS. It's definitely not a linear
    // bitrate increase for frame rate once we get to values that high.
    float frameRateFactor = (frameRate <= 60 ? frameRate : (sqrtf(frameRate / 60.f) * 60.f)) / 30.f;

    static const struct { NSInteger pixels; float factor; } table[] = {
        { 640 * 360, 1 }, { 854 * 480, 2 }, { 1280 * 720, 5 },
        { 1920 * 1080, 10 }, { 2560 * 1440, 20 }, { 3840 * 2160, 40 },
    };
    const int count = sizeof(table) / sizeof(table[0]);

    // Interpolate between the two entries around our size
    NSInteger pixels = size.width * size.height;
    float factor = table[count - 1].factor;
    for (int i = 0; i < count; i++) {
        if (pixels <= table[i].pixels) {
            factor = i == 0 ? table[0].factor :
                table[i-1].factor + (table[i].factor - table[i-1].factor) * (pixels - table[i-1].pixels) / (table[i].pixels - table[i-1].pixels);
            break;
        }
    }
    return MIN(lroundf(factor * frameRateFactor) * 1000, 100000);
}

+ (CGRect)rectForPicture:(CGSize)picture scalingMode:(NSInteger)mode inScreen:(CGRect)screen {
    if (picture.width <= 0 || picture.height <= 0 || mode == VIDEO_SCALING_STRETCH) {
        return screen;
    }
    CGFloat scaleX = screen.size.width / picture.width, scaleY = screen.size.height / picture.height;
    CGFloat scale = mode == VIDEO_SCALING_FILL ? MAX(scaleX, scaleY) : MIN(scaleX, scaleY);
    CGSize size = CGSizeMake(picture.width * scale, picture.height * scale);
    return CGRectMake(CGRectGetMidX(screen) - size.width / 2, CGRectGetMidY(screen) - size.height / 2, size.width, size.height);
}

+ (NSString*)descriptionForPicture:(CGSize)picture scalingMode:(NSInteger)mode onScreen:(CGSize)screen {
    if (picture.height <= 0 || screen.height <= 0) {
        return @"";
    }
    CGFloat ratio = (picture.width / picture.height) / (screen.width / screen.height);
    if (fabs(ratio - 1.0) < 0.01) {
        return @"Fills the whole screen";
    }
    BOOL wider = ratio > 1.0;
    long percent = lround((1.0 - (wider ? 1.0 / ratio : ratio)) * 100);
    switch (mode) {
        case VIDEO_SCALING_FILL:
            return [NSString stringWithFormat:@"Fills the screen, %ld%% cut off at the %@", percent, wider ? @"sides" : @"top and bottom"];
        case VIDEO_SCALING_STRETCH:
            return [NSString stringWithFormat:@"Fills the screen, stretched %@", wider ? @"taller" : @"wider"];
        default:
            return [NSString stringWithFormat:@"Black bars %@ (%ld%% of the screen)", wider ? @"above and below" : @"on the left and right", percent];
    }
}

@end

@implementation MLPicturePreview {
    CGSize _picture;
    CGSize _screen;
    NSInteger _mode;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    self.backgroundColor = [UIColor clearColor];
    self.contentMode = UIViewContentModeRedraw;
    self.isAccessibilityElement = YES;
    return self;
}

- (void)setPicture:(CGSize)picture scalingMode:(NSInteger)mode screen:(CGSize)screen {
    _picture = picture;
    _mode = mode;
    _screen = screen;
    self.accessibilityLabel = [@"Preview: " stringByAppendingString:[MLDisplayOptions descriptionForPicture:picture scalingMode:mode onScreen:screen]];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    if (_screen.width <= 0 || _screen.height <= 0) {
        return;
    }
    // The device
    const CGFloat bezel = 7;
    CGRect area = CGRectInset(self.bounds, bezel + 2, bezel + 2);
    CGRect screen = [MLDisplayOptions rectForPicture:_screen scalingMode:VIDEO_SCALING_FIT inScreen:area];
    UIBezierPath* body = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(screen, -bezel, -bezel) cornerRadius:16];
    [MLCardRaisedColor() setFill];
    [body fill];
    [[UIColor colorWithWhite:1 alpha:0.25] setStroke];
    [body stroke];

    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    [[UIBezierPath bezierPathWithRoundedRect:screen cornerRadius:9] addClip];
    [[UIColor blackColor] setFill];
    UIRectFill(screen);

    // The PC's desktop on it
    CGRect picture = [MLDisplayOptions rectForPicture:_picture scalingMode:_mode inScreen:screen];
    CGContextSaveGState(context);
    CGContextClipToRect(context, picture);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)@[(id)MLColorHex(0x2E3440, 1).CGColor, (id)MLColorHex(0x71504F, 1).CGColor, (id)MLColorHex(0xCF7A42, 1).CGColor], NULL);
    CGContextDrawLinearGradient(context, gradient, picture.origin, CGPointMake(CGRectGetMinX(picture), CGRectGetMaxY(picture)), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);

    CGFloat w = picture.size.width, h = picture.size.height;
    CGRect window = CGRectMake(picture.origin.x + w * 0.2, picture.origin.y + h * 0.16, w * 0.6, h * 0.56);
    [MLCardRaisedColor() setFill];
    [[UIBezierPath bezierPathWithRoundedRect:window cornerRadius:4] fill];
    [MLColorHex(0x55555A, 1) setFill];
    UIRectFill(CGRectMake(window.origin.x, window.origin.y + 4, window.size.width, h * 0.06));
    // Taskbar, with round icons that show when the picture is distorted
    [[UIColor colorWithWhite:0 alpha:0.45] setFill];
    UIRectFillUsingBlendMode(CGRectMake(picture.origin.x, CGRectGetMaxY(picture) - h * 0.1, w, h * 0.1), kCGBlendModeNormal);
    CGFloat pictureRatio = _picture.height > 0 ? _picture.width / _picture.height : 1;
    CGFloat iconHeight = h * 0.055, iconWidth = iconHeight * (w / h) / pictureRatio;
    [[UIColor whiteColor] setFill];
    for (int i = -2; i <= 2; i++) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(CGRectGetMidX(picture) + i * iconWidth * 1.6 - iconWidth / 2, CGRectGetMaxY(picture) - h * 0.05 - iconHeight / 2, iconWidth, iconHeight)] fill];
    }
    CGContextRestoreGState(context);
    CGContextRestoreGState(context);
}

@end
