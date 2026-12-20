//
//  Utils.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/20/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "Utils.h"

#include <arpa/inet.h>
#include <netinet/in.h>
#include <netdb.h>

@implementation Utils

+ (NSData*) randomBytes:(NSInteger)length {
    char* bytes = malloc(length);
    arc4random_buf(bytes, length);
    NSData* randomData = [NSData dataWithBytes:bytes length:length];
    free(bytes);
    return randomData;
}

+ (NSData*) hexToBytes:(NSString*) hex {
    unsigned long len = [hex length];
    NSMutableData* data = [NSMutableData dataWithCapacity:len / 2];
    char byteChars[3] = {'\0','\0','\0'};
    unsigned long wholeByte;
    
    const char *chars = [hex UTF8String];
    int i = 0;
    while (i < len) {
        byteChars[0] = chars[i++];
        byteChars[1] = chars[i++];
        wholeByte = strtoul(byteChars, NULL, 16);
        [data appendBytes:&wholeByte length:1];
    }
    
    return data;
}

+ (NSString*) bytesToHex:(NSData*)data {
    const unsigned char* bytes = [data bytes];
    NSMutableString *hex = [[NSMutableString alloc] init];
    for (int i = 0; i < [data length]; i++) {
        [hex appendFormat:@"%02X" , bytes[i]];
    }
    return hex;
}

+ (BOOL)isActiveNetworkVPN {
    NSDictionary *dict = CFBridgingRelease(CFNetworkCopySystemProxySettings());
    NSArray *keys = [dict[@"__SCOPED__"] allKeys];
    for (NSString *key in keys) {
        if ([key containsString:@"tap"] ||
            [key containsString:@"tun"] ||
            [key containsString:@"ppp"] ||
            [key containsString:@"ipsec"]) {
            return YES;
        }
    }
    return NO;
}

#if !TARGET_OS_TV
+ (void) launchUrl:(NSString*)urlString {
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:urlString] options:@{} completionHandler:nil];
}
#endif

+ (void) addHelpOptionToDialog:(UIAlertController*)dialog {
#if !TARGET_OS_TV
    // tvOS doesn't have a browser
    [dialog addAction:[UIAlertAction actionWithTitle:@"Help" style:UIAlertActionStyleDefault handler:^(UIAlertAction* action){
        [Utils launchUrl:@"https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting"];
    }]];
#endif
}

+ (BOOL) parseAddressPortString:(NSString*)addressPort address:(NSRange*)address port:(NSRange*)port {
    if (![addressPort containsString:@":"]) {
        // If there's no port or IPv6 separator, the whole thing is an address
        *address = NSMakeRange(0, [addressPort length]);
        *port = NSMakeRange(NSNotFound, 0);
        return TRUE;
    }
    
    NSInteger locationOfOpeningBracket = [addressPort rangeOfString:@"["].location;
    NSInteger locationOfClosingBracket = [addressPort rangeOfString:@"]"].location;
    if (locationOfOpeningBracket != NSNotFound || locationOfClosingBracket != NSNotFound) {
        // If we have brackets, it's an IPv6 address
        if (locationOfOpeningBracket == NSNotFound || locationOfClosingBracket == NSNotFound ||
            locationOfClosingBracket < locationOfOpeningBracket) {
            // Invalid address format
            return FALSE;
        }
        
        // Cut at the brackets
        *address = NSMakeRange(locationOfOpeningBracket + 1, locationOfClosingBracket - locationOfOpeningBracket - 1);
    }
    else {
        // It's an IPv4 address, so just cut at the port separator
        *address = NSMakeRange(0, [addressPort rangeOfString:@":"].location);
    }
    
    NSUInteger remainingStringLocation = address->location + address->length;
    NSRange remainingStringRange = NSMakeRange(remainingStringLocation, [addressPort length] - remainingStringLocation);
    NSInteger locationOfPortSeparator = [addressPort rangeOfString:@":" options:0 range:remainingStringRange].location;
    if (locationOfPortSeparator != NSNotFound) {
        *port = NSMakeRange(locationOfPortSeparator + 1, [addressPort length] - locationOfPortSeparator - 1);
    }
    else {
        *port = NSMakeRange(NSNotFound, 0);
    }
    
    return TRUE;
}

+ (NSString*) addressPortStringToAddress:(NSString*)addressPort {
    NSRange addressRange, portRange;
    if (![self parseAddressPortString:addressPort address:&addressRange port:&portRange]) {
        return nil;
    }
    
    return [addressPort substringWithRange:addressRange];
}

+ (unsigned short) addressPortStringToPort:(NSString*)addressPort {
    NSRange addressRange, portRange;
    if (![self parseAddressPortString:addressPort address:&addressRange port:&portRange] || portRange.location == NSNotFound) {
        return 47989;
    }
    
    return [[addressPort substringWithRange:portRange] integerValue];
}

+ (NSString*) addressAndPortToAddressPortString:(NSString*)address port:(unsigned short)port {
    if ([address containsString:@":"]) {
        // IPv6 addresses require escaping
        return [NSString stringWithFormat:@"[%@]:%u", address, port];
    }
    else {
        return [NSString stringWithFormat:@"%@:%u", address, port];
    }
}

#if !TARGET_OS_TV
// With Display Zoom on More Space, iPadOS draws a larger picture than the display has
// pixels (2852x2006 on a 2360x1640 one) and reports that size. Hosts only offer sizes of
// real displays, so find the one this is.
+ (CGSize) panelSizeForReportedSize:(CGSize)reported {
    static const CGSize panels[] = {
        { 2048, 1536 }, { 2160, 1620 }, { 2224, 1668 }, { 2266, 1488 }, { 2360, 1640 },
        { 2388, 1668 }, { 2420, 1668 }, { 2732, 2048 }, { 2752, 2064 },
    };
    const int count = sizeof(panels) / sizeof(panels[0]);
    NSString* const panelKey = @"ml.display.panel";
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];

    for (int i = 0; i < count; i++) {
        if (CGSizeEqualToSize(panels[i], reported)) {
            // The display as it is. Remember it for when it's zoomed.
            [defaults setObject:NSStringFromCGSize(reported) forKey:panelKey];
            return reported;
        }
    }

    CGSize known = CGSizeFromString([defaults stringForKey:panelKey] ?: @"");
    if (CGSizeEqualToSize(known, CGSizeZero) && CGSizeEqualToSize(reported, CGSizeMake(2852, 2006))) {
        // An 11-inch iPad Air, whose shape is also close to that of other iPads
        return CGSizeMake(2360, 1640);
    }
    CGSize best = reported;
    CGFloat bestDifference = 0.025;
    for (int i = 0; i < count; i++) {
        CGFloat area = (reported.width * reported.height) / (panels[i].width * panels[i].height);
        CGFloat difference = fabs((reported.width / reported.height) / (panels[i].width / panels[i].height) - 1.0);
        if (area < 1.25 || area > 1.6 || difference > 0.025) {
            continue;
        }
        if (CGSizeEqualToSize(panels[i], known)) {
            return known;
        }
        if (difference < bestDifference) {
            bestDifference = difference;
            best = panels[i];
        }
    }
    return best;
}
#endif

+ (CGSize) getDisplayResolutionForWindow:(UIWindow*)window safeArea:(BOOL)safeArea {
    if (window == nil) {
        // The caller may not be in a window yet, so use the first one we can find
        for (UIScene* scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                window = ((UIWindowScene*)scene).windows.firstObject;
                if (window != nil) {
                    break;
                }
            }
        }
    }

    UIScreen* screen = window.windowScene.screen ?: window.screen ?: [UIScreen mainScreen];
    CGRect bounds = window != nil ? window.bounds : screen.bounds;
#if !TARGET_OS_TV
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        // On iPad we can be in a window of any size. Use the whole display: the host only
        // offers sizes of real displays, and the window can be made full screen later.
        CGSize display = screen.bounds.size;
        bounds = CGRectMake(0, 0, MAX(display.width, display.height), MIN(display.width, display.height));
    }
#endif

    CGFloat width = bounds.size.width;
    if (safeArea && window != nil) {
        // The video is centered, so leave room for the larger inset on both sides
        // (the insets are one-sided on displays like those of iPhone Duo)
        width -= 2 * MAX(window.safeAreaInsets.left, window.safeAreaInsets.right);
    }

    // Use the native scale rather than the UI scale, so we match the physical pixels
    // of displays that downsample the UI (like the inner display of iPhone Duo, which
    // renders at 3x but has a 2670x1878 panel). Video encoders require even dimensions.
    CGFloat nativeScale = screen.nativeScale > 0 ? screen.nativeScale : screen.scale;
    NSInteger pixelWidth = MAX(256L, lround(width * nativeScale) & ~1L);
    NSInteger pixelHeight = MAX(256L, lround(bounds.size.height * nativeScale) & ~1L);
#if !TARGET_OS_TV
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        return [self panelSizeForReportedSize:CGSizeMake(pixelWidth, pixelHeight)];
    }
#endif
    return CGSizeMake(pixelWidth, pixelHeight);
}

@end

@implementation NSString (NSStringWithTrim)

- (NSString *)trim {
    return [self stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@end
