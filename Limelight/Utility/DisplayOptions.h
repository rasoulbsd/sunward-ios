//
//  DisplayOptions.h
//  Moonlight
//
//  Picture shapes and sizes offered in Settings, and how they look on this display.
//

#import <UIKit/UIKit.h>
#import "TemporarySettings.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MLPictureShape) {
    MLPictureShapeMatchDisplay = 0,
    MLPictureShape16x9,
    MLPictureShape16x10,
    MLPictureShape3x2,
    MLPictureShape4x3,
    MLPictureShape21x9,
    MLPictureShapeCustom,
    MLPictureShapeCount
};

@interface MLDisplayOptions : NSObject

+ (NSString*)nameForShape:(MLPictureShape)shape;
+ (NSString*)detailForShape:(MLPictureShape)shape;
+ (NSString*)nameForScalingMode:(NSInteger)mode;
+ (NSString*)detailForScalingMode:(NSInteger)mode;
+ (NSString*)symbolForScalingMode:(NSInteger)mode;

// Sizes for a fixed shape, largest first (CGSize values)
+ (NSArray<NSValue*>*)sizesForShape:(MLPictureShape)shape;
+ (MLPictureShape)shapeForSettings:(TemporarySettings*)settings;

// How much of the display's own resolution to stream when matching it (1, 0.75 or 0.5)
@property (class, nonatomic) CGFloat displayScale;
// The display's resolution at the given scale
+ (CGSize)displaySizeForWindow:(nullable UIWindow*)window safeArea:(BOOL)safeArea scale:(CGFloat)scale;
// Once: replaces the original 1280x720 with the display's own resolution, unless
// the picture's settings were changed before
+ (void)applyDefaultsForWindow:(UIWindow*)window;
// What a stream started now would ask the host for
+ (CGSize)streamSizeForSettings:(TemporarySettings*)settings window:(nullable UIWindow*)window;

// An app on the host that copies the PC's own monitor (called "Duplicate"). Nothing on the
// PC changes size for it, so matching this display would only add black bars to the video.
// It gets the monitor's size instead, and its own way to fit this screen.
+ (BOOL)copiesMonitor:(nullable NSString*)appName;
+ (CGSize)monitorSize;
@property (class, nonatomic) NSInteger monitorScalingMode;

+ (NSInteger)recommendedBitrateForSize:(CGSize)size frameRate:(NSInteger)frameRate;

// Where a picture of the given size ends up on a screen (may extend past it when it's cropped)
+ (CGRect)rectForPicture:(CGSize)picture scalingMode:(NSInteger)mode inScreen:(CGRect)screen;
// "Fills the screen", "Black bars above and below", ...
+ (NSString*)descriptionForPicture:(CGSize)picture scalingMode:(NSInteger)mode onScreen:(CGSize)screen;

@end

// A drawing of this device's screen with the stream's picture on it
@interface MLPicturePreview : UIView
- (void)setPicture:(CGSize)picture scalingMode:(NSInteger)mode screen:(CGSize)screen;
@end

NS_ASSUME_NONNULL_END
