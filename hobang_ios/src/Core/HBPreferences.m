#import "HBPreferences.h"
#import "HBLayoutEngine.h"
#import "HBDefaultWallpaperData.h"
#import <CoreFoundation/CoreFoundation.h>
#import <ImageIO/ImageIO.h>

NSNotificationName const HBPreferencesDidChangeNotification = @"HBPreferencesDidChangeNotification";

@implementation HBThemePalette

+ (instancetype)paletteForLight:(BOOL)isLight {
    HBThemePalette *p = [[HBThemePalette alloc] init];
    p.isLight = isLight;
    if (isLight) {
        p.bg = [UIColor colorWithRed:0.91 green:0.94 blue:0.97 alpha:1.0];
        p.dockBg = [UIColor colorWithRed:0.97 green:0.98 blue:1.00 alpha:1.0];
        p.surface = [UIColor whiteColor];
        p.surfaceAlt = [UIColor colorWithRed:0.94 green:0.96 blue:0.98 alpha:1.0];
        p.border = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.09];
        p.textPrimary = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:1.0];
        p.textSecondary = [UIColor colorWithRed:0.39 green:0.45 blue:0.55 alpha:1.0];
        p.pillBg = [UIColor colorWithWhite:1.0 alpha:0.84];
        p.accent = [UIColor colorWithRed:0.14 green:0.48 blue:0.96 alpha:1.0];
        p.accentGreen = [UIColor colorWithRed:0.09 green:0.64 blue:0.29 alpha:1.0];
        p.danger = [UIColor colorWithRed:0.86 green:0.15 blue:0.15 alpha:1.0];
        p.amber = [UIColor colorWithRed:0.85 green:0.47 blue:0.02 alpha:1.0];
    } else {
        // VinFast Midnight Cobalt palette harmonizing with metallic V-chevron & cyan AC bar
        p.bg = [UIColor colorWithRed:0.024 green:0.043 blue:0.086 alpha:1.0];
        p.dockBg = [UIColor colorWithRed:0.043 green:0.082 blue:0.165 alpha:1.0];
        p.surface = [UIColor colorWithRed:0.047 green:0.078 blue:0.145 alpha:1.0];
        p.surfaceAlt = [UIColor colorWithRed:0.075 green:0.118 blue:0.212 alpha:1.0];
        p.border = [UIColor colorWithWhite:1.0 alpha:0.12];
        p.textPrimary = [UIColor colorWithRed:0.97 green:0.98 blue:1.00 alpha:1.0];
        p.textSecondary = [UIColor colorWithRed:0.60 green:0.68 blue:0.80 alpha:1.0];
        p.pillBg = [UIColor colorWithRed:0.043 green:0.082 blue:0.165 alpha:0.76];
        p.accent = [UIColor colorWithRed:0.22 green:0.62 blue:1.00 alpha:1.0];
        p.accentGreen = [UIColor colorWithRed:0.20 green:0.85 blue:0.62 alpha:1.0];
        p.danger = [UIColor colorWithRed:0.94 green:0.27 blue:0.27 alpha:1.0];
        p.amber = [UIColor colorWithRed:0.96 green:0.62 blue:0.04 alpha:1.0];
    }
    return p;
}

+ (UIImage *)mediaWidgetIconImage {
    static UIImage *sMediaIcon = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(64.0, 64.0);
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        fmt.scale = 2.0;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
        sMediaIcon = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
            UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, sz.width, sz.height) cornerRadius:15.0];
            [clip addClip];
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            NSArray *colors = @[
                (id)[UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.02 green:0.71 blue:0.83 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.49 green:0.23 blue:0.93 alpha:1.0].CGColor
            ];
            CGFloat locs[3] = { 0.0, 0.55, 1.0 };
            CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, locs);
            if (grad) {
                CGContextDrawLinearGradient(ctx.CGContext, grad, CGPointZero, CGPointMake(sz.width, sz.height), 0);
                CGGradientRelease(grad);
            }
            CGColorSpaceRelease(cs);
            UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:28.0 weight:UIImageSymbolWeightBold];
            UIImage *sym = [[UIImage systemImageNamed:@"music.note" withConfiguration:cfg] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (sym) {
                [[UIColor whiteColor] set];
                [sym drawInRect:CGRectMake((sz.width - sym.size.width) * 0.5, (sz.height - sym.size.height) * 0.5, sym.size.width, sym.size.height)];
            }
        }];
    });
    return sMediaIcon;
}

+ (UIImage *)clockWidgetIconImage {
    static UIImage *sClockIcon = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize sz = CGSizeMake(64.0, 64.0);
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.opaque = NO;
        fmt.scale = 2.0;
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
        sClockIcon = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
            CGContextRef c = ctx.CGContext;
            UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, sz.width, sz.height) cornerRadius:15.0];
            [clip addClip];
            CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
            NSArray *colors = @[
                (id)[UIColor colorWithRed:0.16 green:0.18 blue:0.23 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.05 green:0.06 blue:0.08 alpha:1.0].CGColor
            ];
            CGGradientRef grad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)colors, NULL);
            if (grad) {
                CGContextDrawLinearGradient(c, grad, CGPointZero, CGPointMake(sz.width, sz.height), 0);
                CGGradientRelease(grad);
            }
            CGColorSpaceRelease(cs);

            // Brushed steel watch dial ring
            CGRect dialRect = CGRectMake(9.0, 9.0, 46.0, 46.0);
            [[UIColor colorWithWhite:0.07 alpha:1.0] setFill];
            CGContextFillEllipseInRect(c, dialRect);
            [[UIColor colorWithRed:0.80 green:0.84 blue:0.90 alpha:0.95] setStroke];
            CGContextSetLineWidth(c, 2.2);
            CGContextStrokeEllipseInRect(c, dialRect);

            // 12 fine hour markers + dual subdials tint
            CGPoint center = CGPointMake(32.0, 32.0);
            for (NSInteger i = 0; i < 12; i++) {
                CGFloat a = (CGFloat)i * (M_PI / 6.0);
                CGContextMoveToPoint(c, center.x + cos(a) * 16.0, center.y + sin(a) * 16.0);
                CGContextAddLineToPoint(c, center.x + cos(a) * 19.5, center.y + sin(a) * 19.5);
                CGContextSetLineWidth(c, (i % 3 == 0) ? 1.5 : 0.9);
                [[UIColor colorWithWhite:0.86 alpha:0.90] setStroke];
                CGContextStrokePath(c);
            }
            [[UIColor colorWithWhite:1.0 alpha:0.10] setFill];
            CGContextFillEllipseInRect(c, CGRectMake(18.0, 27.5, 9.0, 9.0));
            CGContextFillEllipseInRect(c, CGRectMake(37.0, 27.5, 9.0, 9.0));

            // 10:10 Dauphine hands + crimson chronograph hand
            [[UIColor whiteColor] setStroke];
            CGContextSetLineCap(c, kCGLineCapRound);
            CGContextSetLineWidth(c, 2.2);
            CGContextMoveToPoint(c, 32.0, 32.0);
            CGContextAddLineToPoint(c, 24.5, 25.0);
            CGContextStrokePath(c);
            CGContextSetLineWidth(c, 1.7);
            CGContextMoveToPoint(c, 32.0, 32.0);
            CGContextAddLineToPoint(c, 42.0, 22.0);
            CGContextStrokePath(c);
            [[UIColor colorWithRed:0.85 green:0.22 blue:0.18 alpha:1.0] setStroke];
            CGContextSetLineWidth(c, 1.1);
            CGContextMoveToPoint(c, 32.0, 36.0);
            CGContextAddLineToPoint(c, 32.0, 14.5);
            CGContextStrokePath(c);
            [[UIColor colorWithWhite:0.92 alpha:1.0] setFill];
            CGContextFillEllipseInRect(c, CGRectMake(30.0, 30.0, 4.0, 4.0));
        }];
    });
    return sClockIcon;
}

@end

static void HBPreferencesDarwinCallback(CFNotificationCenterRef center,
                                        void *observer,
                                        CFStringRef name,
                                        const void *object,
                                        CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[HBPreferences sharedInstance] reload];
        [[NSNotificationCenter defaultCenter] postNotificationName:HBPreferencesDidChangeNotification object:nil];
    });
}

@interface HBPreferences ()
@property (nonatomic, assign, readwrite) NSUInteger deviceRAMMB;
@property (nonatomic, strong, nullable) UIImage *cachedWallpaperImage;
@property (nonatomic, strong, nullable) UIImage *cachedDefaultWallpaperImage;
@property (nonatomic, strong, nullable) NSDate *cachedWallpaperModDate;
@property (nonatomic, assign) NSInteger cachedWallpaperMaxPx;
@end

@implementation HBPreferences

+ (instancetype)sharedInstance {
    static HBPreferences *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HBPreferences alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _deviceRAMMB = (NSUInteger)([NSProcessInfo processInfo].physicalMemory / (1024ULL * 1024ULL));
        [self reload];

        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self,
            HBPreferencesDarwinCallback,
            (__bridge CFStringRef)kHBPreferencesChangedNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
    }
    return self;
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self);
}

- (NSString *)prefsFilePath {
    // /var/mobile/Library/Preferences luôn thuộc quyền ghi của user mobile trên CẢ Rootful (iOS 13-14) và Rootless (iOS 15-18)
    return @"/var/mobile/Library/Preferences/com.hobang.carplay.prefs.plist";
}

- (id)val:(NSString *)key inDict:(NSDictionary *)dict def:(id)defVal {
    id v = dict[key];
    if (!v || [v isKindOfClass:[NSNull class]]) return defVal;
    return v;
}

- (void)reload {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);
    NSDictionary *rawDict = [NSDictionary dictionaryWithContentsOfFile:[self prefsFilePath]] ?: @{};

    // One-time v3 personalization migration: fix legacy iOS 15 forced-native distortion,
    // clear stuck old wallpaper / hidden-header flags, and prioritize Google Maps + Chronograph.
    if (![rawDict[@"louhoangPrefsV3Migrated"] boolValue]) {
        NSMutableDictionary *migrated = [rawDict mutableCopy];
        migrated[kHBPrefKeepNativeAppLayout] = @NO;
        migrated[kHBPrefWallpaperEnabled] = @NO;
        migrated[kHBPrefShowPaneHeaders] = @YES;
        migrated[kHBPrefAutoFadeHeaders] = @YES;
        NSArray *oldPanes = migrated[kHBPrefPaneApps];
        BOOL alreadyPersonalized = ([oldPanes isKindOfClass:[NSArray class]] &&
                                    [oldPanes containsObject:@"com.google.Maps"] &&
                                    [oldPanes containsObject:kHBClockWidgetBundleID]);
        if (!alreadyPersonalized) {
            migrated[kHBPrefPaneApps] = @[@"", @"", @"", @""];
        }
        migrated[@"louhoangPrefsV3Migrated"] = @YES;
        [migrated writeToFile:[self prefsFilePath] atomically:YES];
        CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);
        rawDict = migrated;
    }
    NSDictionary *dict = rawDict;

    _enabled = [[self val:kHBPrefEnabled inDict:dict def:@YES] boolValue];
    _autoLaunchOnCarPlay = [[self val:kHBPrefAutoLaunch inDict:dict def:@YES] boolValue];

    NSInteger rawLayout = [[self val:kHBPrefLayoutMode inDict:dict def:@(HBLayoutModeTripleTopMain)] integerValue];
    BOOL isAllowedLayout = (rawLayout == HBLayoutModeSingleFull ||
                            rawLayout == HBLayoutModeSplitTopBottom ||
                            rawLayout == HBLayoutModeTripleLeftMain ||
                            rawLayout == HBLayoutModeTripleTopMain ||
                            rawLayout == HBLayoutModePictureInPicture);
    if (!isAllowedLayout) rawLayout = HBLayoutModeTripleTopMain;
    _layoutMode = (HBLayoutMode)rawLayout;

    _primarySplitRatio = MIN(0.80, MAX(0.20, [[self val:kHBPrefPrimaryRatio inDict:dict def:@(0.54)] doubleValue]));
    _secondarySplitRatio = MIN(0.80, MAX(0.20, [[self val:kHBPrefSecondaryRatio inDict:dict def:@(0.50)] doubleValue]));
    _lowRAMSetting = (HBLowRAMSetting)[[self val:kHBPrefLowRAMMode inDict:dict def:@(HBLowRAMAuto)] integerValue];

    _maxActivePanes = MIN(4, MAX(1, [[self val:kHBPrefMaxActivePanes inDict:dict def:@(3)] integerValue]));
    NSInteger neededForSavedLayout = [HBLayoutEngine paneCountForLayout:_layoutMode];
    if (_maxActivePanes < neededForSavedLayout && neededForSavedLayout <= 4) {
        _maxActivePanes = neededForSavedLayout;
    }
    _showPaneHeaders = [[self val:kHBPrefShowPaneHeaders inDict:dict def:@YES] boolValue];
    _dockPosition = (HBDockPosition)[[self val:kHBPrefDockPosition inDict:dict def:@(HBDockPositionBottom)] integerValue];
    _allowAllAppsOnCarPlay = [[self val:kHBPrefAllowAllCarPlay inDict:dict def:@NO] boolValue];
    _themeMode = (HBThemeMode)[[self val:kHBPrefThemeMode inDict:dict def:@(HBThemeModeAuto)] integerValue];
    _uiScaleSize = (HBUiScaleSize)[[self val:kHBPrefUiScale inDict:dict def:@(HBUiScaleStandard)] integerValue];
    _layoutLocked = [[self val:kHBPrefLayoutLocked inDict:dict def:@NO] boolValue];
    _showGPSSpeed = [[self val:kHBPrefShowGPSSpeed inDict:dict def:@NO] boolValue];
    _showMediaControls = [[self val:kHBPrefShowMediaControls inDict:dict def:@YES] boolValue];
    _showNowPlayingBar = [[self val:kHBPrefShowNowPlaying inDict:dict def:@NO] boolValue];
    _drivingGesturesEnabled = [[self val:kHBPrefDrivingGestures inDict:dict def:@NO] boolValue];
    _deepSleepEnabled = [[self val:kHBPrefDeepSleep inDict:dict def:@YES] boolValue];
    _autoParkingPinEnabled = [[self val:kHBPrefAutoParkingPin inDict:dict def:@YES] boolValue];
    _antiFreezeWatchdog = [[self val:kHBPrefAntiFreeze inDict:dict def:@YES] boolValue];
    _showSplashScreen = [[self val:kHBPrefShowSplash inDict:dict def:@YES] boolValue];
    _splashDurationSeconds = MIN(8.0, MAX(1.5, [[self val:kHBPrefSplashDuration inDict:dict def:@(3.5)] doubleValue]));
    _swipeRightAllAppsEnabled = [[self val:kHBPrefSwipeRightApps inDict:dict def:@YES] boolValue];
    _showDockBar = [[self val:kHBPrefShowDockBar inDict:dict def:@YES] boolValue];
    _dockTransparent = [[self val:kHBPrefDockTransparent inDict:dict def:@YES] boolValue];
    _showClockAndBattery = [[self val:kHBPrefShowClockBattery inDict:dict def:@NO] boolValue];
    _showVoiceButton = [[self val:kHBPrefShowVoiceBtn inDict:dict def:@NO] boolValue];
    _showLockButton = [[self val:kHBPrefShowLockBtn inDict:dict def:@NO] boolValue];
    _wallpaperEnabled = NO;
    _wallpaperDimLevel = MIN(85, MAX(0, [[self val:kHBPrefWallpaperDim inDict:dict def:@(45)] integerValue]));
    _reduceMotion = [[self val:kHBPrefReduceMotion inDict:dict def:@YES] boolValue];
    NSString *lang = [self val:kHBPrefLanguage inDict:dict def:@"vi"];
    _appLanguage = ([lang isKindOfClass:[NSString class]] && [lang isEqualToString:@"en"]) ? @"en" : @"vi";
    _autoHideDock = [[self val:kHBPrefAutoHideDock inDict:dict def:@NO] boolValue];
    NSInteger hideDelay = [[self val:kHBPrefAutoHideDockDelay inDict:dict def:@(7)] integerValue];
    _autoHideDockDelay = MIN(10, MAX(5, hideDelay));
    _fullScreenSplit = [[self val:kHBPrefFullScreenSplit inDict:dict def:@NO] boolValue];
    // Always default NO across all iOS versions (including iOS 15) so scene bounds match pane aspect ratio 1:1 without stretching.
    _keepNativeAppLayout = [[self val:kHBPrefKeepNativeAppLayout inDict:dict def:@NO] boolValue];
    _screenShrinkEnabled = [[self val:kHBPrefScreenShrinkEnabled inDict:dict def:@NO] boolValue];
    _screenShrinkBottomPct = MIN(35, MAX(0, [[self val:kHBPrefScreenShrinkBottomPct inDict:dict def:@(12)] integerValue]));
    _screenShrinkTopPct = MIN(35, MAX(0, [[self val:kHBPrefScreenShrinkTopPct inDict:dict def:@(0)] integerValue]));
    _screenShrinkLeftPct = MIN(35, MAX(0, [[self val:kHBPrefScreenShrinkLeftPct inDict:dict def:@(0)] integerValue]));
    _screenShrinkRightPct = MIN(35, MAX(0, [[self val:kHBPrefScreenShrinkRightPct inDict:dict def:@(0)] integerValue]));
    _hasSeenSettingsIntro = [[self val:kHBPrefHasSeenIntro inDict:dict def:@NO] boolValue];
    _paneCornerStyle = MIN(2, MAX(0, [[self val:kHBPrefPaneCornerStyle inDict:dict def:@(1)] integerValue]));
    _autoFadeHeaders = [[self val:kHBPrefAutoFadeHeaders inDict:dict def:@YES] boolValue];
    _pipSizePreset = MIN(2, MAX(0, [[self val:kHBPrefPipSizePreset inDict:dict def:@(1)] integerValue]));

    NSArray *apps = dict[kHBPrefEnabledApps];
    _enabledApps = [apps isKindOfClass:[NSArray class]] ? [apps copy] : @[
        @"com.google.Maps",
        @"com.google.ios.youtube",
        @"com.spotify.client",
        @"com.zing.mp3",
        @"com.apple.Music",
        @"vn.vietmap.live",
        @"com.apple.Maps"
    ];

    NSArray *panes = dict[kHBPrefPaneApps];
    NSMutableArray<NSString *> *normPanes = [NSMutableArray arrayWithCapacity:4];
    for (NSInteger i = 0; i < 4; i++) {
        NSString *bid = ([panes isKindOfClass:[NSArray class]] && i < (NSInteger)panes.count && [panes[i] isKindOfClass:[NSString class]]) ? panes[i] : @"";
        [normPanes addObject:bid];
    }
    _paneApps = [normPanes copy];

    NSArray *scales = dict[kHBPrefPaneScales];
    NSMutableArray<NSNumber *> *normScales = [NSMutableArray arrayWithCapacity:4];
    for (NSInteger i = 0; i < 4; i++) {
        CGFloat sc = ([scales isKindOfClass:[NSArray class]] && i < (NSInteger)scales.count && [scales[i] isKindOfClass:[NSNumber class]]) ? [scales[i] doubleValue] : 1.0;
        [normScales addObject:@(MIN(1.0, MAX(0.75, sc)))];
    }
    _paneScales = [normScales copy];

    NSArray *recents = dict[kHBPrefRecentSetups];
    _recentSetups = [recents isKindOfClass:[NSArray class]] ? [recents copy] : @[];
}

- (void)save {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:[self prefsFilePath]] ?: [NSMutableDictionary dictionary];
    dict[kHBPrefEnabled] = @(_enabled);
    dict[kHBPrefAutoLaunch] = @(_autoLaunchOnCarPlay);
    dict[kHBPrefLayoutMode] = @(_layoutMode);
    dict[kHBPrefPrimaryRatio] = @(_primarySplitRatio);
    dict[kHBPrefSecondaryRatio] = @(_secondarySplitRatio);
    dict[kHBPrefLowRAMMode] = @(_lowRAMSetting);
    dict[kHBPrefMaxActivePanes] = @(_maxActivePanes);
    dict[kHBPrefShowPaneHeaders] = @(_showPaneHeaders);
    dict[kHBPrefDockPosition] = @(_dockPosition);
    dict[kHBPrefAllowAllCarPlay] = @(_allowAllAppsOnCarPlay);
    dict[kHBPrefThemeMode] = @(_themeMode);
    dict[kHBPrefUiScale] = @(_uiScaleSize);
    dict[kHBPrefLayoutLocked] = @(_layoutLocked);
    dict[kHBPrefShowGPSSpeed] = @(_showGPSSpeed);
    dict[kHBPrefShowMediaControls] = @(_showMediaControls);
    dict[kHBPrefShowNowPlaying] = @(_showNowPlayingBar);
    dict[kHBPrefDrivingGestures] = @(_drivingGesturesEnabled);
    dict[kHBPrefDeepSleep] = @(_deepSleepEnabled);
    dict[kHBPrefAutoParkingPin] = @(_autoParkingPinEnabled);
    dict[kHBPrefAntiFreeze] = @(_antiFreezeWatchdog);
    dict[kHBPrefShowSplash] = @(_showSplashScreen);
    dict[kHBPrefSplashDuration] = @(_splashDurationSeconds);
    dict[kHBPrefSwipeRightApps] = @(_swipeRightAllAppsEnabled);
    dict[kHBPrefShowDockBar] = @(_showDockBar);
    dict[kHBPrefDockTransparent] = @(_dockTransparent);
    dict[kHBPrefShowClockBattery] = @(_showClockAndBattery);
    dict[kHBPrefShowVoiceBtn] = @(_showVoiceButton);
    dict[kHBPrefShowLockBtn] = @(_showLockButton);
    dict[kHBPrefWallpaperEnabled] = @(_wallpaperEnabled);
    dict[kHBPrefWallpaperDim] = @(_wallpaperDimLevel);
    dict[kHBPrefReduceMotion] = @(_reduceMotion);
    dict[kHBPrefLanguage] = _appLanguage ?: @"vi";
    dict[kHBPrefAutoHideDock] = @(_autoHideDock);
    dict[kHBPrefAutoHideDockDelay] = @(_autoHideDockDelay);
    dict[kHBPrefFullScreenSplit] = @(_fullScreenSplit);
    dict[kHBPrefKeepNativeAppLayout] = @(_keepNativeAppLayout);
    dict[kHBPrefScreenShrinkEnabled] = @(_screenShrinkEnabled);
    dict[kHBPrefScreenShrinkBottomPct] = @(MIN(35, MAX(0, _screenShrinkBottomPct)));
    dict[kHBPrefScreenShrinkTopPct] = @(MIN(35, MAX(0, _screenShrinkTopPct)));
    dict[kHBPrefScreenShrinkLeftPct] = @(MIN(35, MAX(0, _screenShrinkLeftPct)));
    dict[kHBPrefScreenShrinkRightPct] = @(MIN(35, MAX(0, _screenShrinkRightPct)));
    dict[kHBPrefHasSeenIntro] = @(_hasSeenSettingsIntro);
    dict[kHBPrefPaneCornerStyle] = @(_paneCornerStyle);
    dict[kHBPrefAutoFadeHeaders] = @(_autoFadeHeaders);
    dict[kHBPrefPipSizePreset] = @(_pipSizePreset);
    dict[kHBPrefEnabledApps] = _enabledApps ?: @[];
    dict[kHBPrefPaneApps] = _paneApps ?: @[@"", @"", @"", @""];
    dict[kHBPrefPaneScales] = _paneScales ?: @[@1.0, @1.0, @1.0, @1.0];
    dict[kHBPrefRecentSetups] = _recentSetups ?: @[];

    [dict writeToFile:[self prefsFilePath] atomically:YES];
    CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);

    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kHBPreferencesChangedNotification,
        NULL,
        NULL,
        YES
    );
}

- (void)clearWallpaperCache {
    self.cachedWallpaperImage = nil;
    self.cachedDefaultWallpaperImage = nil;
    self.cachedWallpaperModDate = nil;
    self.cachedWallpaperMaxPx = 0;
}

- (BOOL)hasActiveCustomWallpaper {
    return (self.wallpaperEnabled && [[NSFileManager defaultManager] fileExistsAtPath:kHBWallpaperFilePath]);
}

- (nullable UIImage *)loadBuiltInDefaultWallpaper {
    if (self.cachedDefaultWallpaperImage) return self.cachedDefaultWallpaperImage;
    NSData *data = [NSData dataWithBytesNoCopy:(void *)kHBDefaultWallpaperJPGBytes length:kHBDefaultWallpaperJPGSize freeWhenDone:NO];
    UIImage *img = [UIImage imageWithData:data];
    self.cachedDefaultWallpaperImage = img;
    return img;
}

- (nullable UIImage *)loadCustomWallpaperImage {
    return [self loadCustomWallpaperImageForTargetSize:CGSizeMake(1024.0, 600.0)];
}

- (nullable UIImage *)loadCustomWallpaperImageForTargetSize:(CGSize)targetSize {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (!self.wallpaperEnabled) {
        self.cachedWallpaperImage = nil;
        self.cachedWallpaperModDate = nil;
        self.cachedWallpaperMaxPx = 0;
        return nil;
    }
    if (![fm fileExistsAtPath:kHBWallpaperFilePath]) {
        self.cachedWallpaperImage = nil;
        self.cachedWallpaperModDate = nil;
        self.cachedWallpaperMaxPx = 0;
        // Nếu người dùng bật ảnh nền nhưng chưa chọn ảnh riêng -> dùng ảnh nền tích hợp
        return [self loadBuiltInDefaultWallpaper];
    }

    // Giới hạn kích thước giải mã đúng màn hình xe (ImageIO Downsampling -> tiết kiệm 30-50MB RAM)
    CGFloat longest = MAX(targetSize.width, targetSize.height);
    if (longest < 200.0) longest = 960.0;
    CGFloat scaleCap = self.isLowRAMOptimizationActive ? 1.0 : 1.5;
    NSInteger maxPx = (NSInteger)MIN(1600.0, MAX(640.0, floor(longest * scaleCap)));

    NSDictionary *attrs = [fm attributesOfItemAtPath:kHBWallpaperFilePath error:nil];
    NSDate *modDate = attrs[NSFileModificationDate];
    if (self.cachedWallpaperImage &&
        self.cachedWallpaperMaxPx == maxPx &&
        ((!modDate && !self.cachedWallpaperModDate) || [modDate isEqualToDate:self.cachedWallpaperModDate])) {
        return self.cachedWallpaperImage;
    }

    NSURL *fileURL = [NSURL fileURLWithPath:kHBWallpaperFilePath];
    NSDictionary *srcOpts = @{ (__bridge NSString *)kCGImageSourceShouldCache: @NO };
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)fileURL, (__bridge CFDictionaryRef)srcOpts);
    UIImage *result = nil;
    if (src) {
        NSDictionary *thumbOpts = @{
            (__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES,
            (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @(maxPx)
        };
        CGImageRef cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)thumbOpts);
        if (cgImg) {
            result = [UIImage imageWithCGImage:cgImg];
            CGImageRelease(cgImg);
        }
        CFRelease(src);
    }
    if (!result) {
        NSData *data = [NSData dataWithContentsOfFile:kHBWallpaperFilePath];
        if (data.length > 0) result = [UIImage imageWithData:data];
    }

    self.cachedWallpaperImage = result;
    self.cachedWallpaperModDate = modDate;
    self.cachedWallpaperMaxPx = maxPx;
    return result;
}

+ (NSString *)locVi:(NSString *)vi en:(NSString *)en {
    return [self sharedInstance].isEnglish ? (en ?: vi) : (vi ?: en);
}

- (BOOL)isEnglish {
    return [_appLanguage isEqualToString:@"en"];
}

- (BOOL)isLowRAMOptimizationActive {
    // Only strip visual Cobalt/blur/shadows when explicitly forced to LITE mode;
    // watchdog & background suspension stay active independently on 2GB RAM devices.
    return (_lowRAMSetting == HBLowRAMForceOn);
}

- (BOOL)effectiveReduceMotion {
    return (_reduceMotion || self.isLowRAMOptimizationActive);
}

- (NSInteger)effectiveMaxActivePanes {
    return MIN(4, MAX(1, _maxActivePanes));
}

- (BOOL)isLightThemeActiveNow {
    if (_themeMode == HBThemeModeAlwaysLight) return YES;
    if (_themeMode == HBThemeModeAlwaysDark) return NO;
    NSInteger hour = [[NSCalendar currentCalendar] component:NSCalendarUnitHour fromDate:[NSDate date]];
    return (hour >= 6 && hour < 18);
}

- (CGFloat)uiScaleMultiplier {
    switch (_uiScaleSize) {
        case HBUiScaleCompact:  return 0.88;
        case HBUiScaleLargeCar: return 1.16;
        default:                return 1.0;
    }
}

- (HBThemePalette *)currentPalette {
    return [HBThemePalette paletteForLight:self.isLightThemeActiveNow];
}

- (BOOL)isAppEnabledForCarPlay:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    if (_allowAllAppsOnCarPlay) return YES;
    return [_enabledApps containsObject:bundleID];
}

- (void)setApp:(NSString *)bundleID enabled:(BOOL)enabled {
    if (bundleID.length == 0) return;
    NSMutableArray *m = [_enabledApps mutableCopy] ?: [NSMutableArray array];
    if (enabled) {
        if (![m containsObject:bundleID]) [m addObject:bundleID];
    } else {
        [m removeObject:bundleID];
    }
    _enabledApps = [m copy];
    [self save];
}

- (nullable NSString *)bundleIDForPaneIndex:(NSInteger)paneIndex {
    if (paneIndex < 0 || paneIndex >= (NSInteger)_paneApps.count) return nil;
    NSString *bid = _paneApps[paneIndex];
    return bid.length > 0 ? bid : nil;
}

- (void)setBundleID:(nullable NSString *)bundleID forPaneIndex:(NSInteger)paneIndex {
    if (paneIndex < 0 || paneIndex >= 4) return;
    NSMutableArray *m = [_paneApps mutableCopy];
    while (m.count < 4) [m addObject:@""];
    m[paneIndex] = bundleID ?: @"";
    _paneApps = [m copy];
    [self save];
}

- (void)swapPane:(NSInteger)indexA withPane:(NSInteger)indexB {
    if (indexA < 0 || indexA >= 4 || indexB < 0 || indexB >= 4 || indexA == indexB) return;
    NSMutableArray *m = [_paneApps mutableCopy];
    while (m.count < 4) [m addObject:@""];
    [m exchangeObjectAtIndex:indexA withObjectAtIndex:indexB];
    _paneApps = [m copy];
    [self save];
}

- (CGFloat)scaleForPaneIndex:(NSInteger)paneIndex {
    if (paneIndex < 0 || paneIndex >= (NSInteger)_paneScales.count) return 1.0;
    return [_paneScales[paneIndex] doubleValue];
}

- (CGFloat)cycleScaleForPaneIndex:(NSInteger)paneIndex {
    if (paneIndex < 0 || paneIndex >= 4) return 1.0;
    CGFloat cur = [self scaleForPaneIndex:paneIndex];
    CGFloat next = (cur > 0.95) ? 0.90 : ((cur > 0.80) ? 0.75 : 1.0);
    NSMutableArray *m = [_paneScales mutableCopy];
    while (m.count < 4) [m addObject:@(1.0)];
    m[paneIndex] = @(next);
    _paneScales = [m copy];
    [self save];
    return next;
}

- (void)recordCurrentAsRecentSetup {
    NSInteger panes = [HBLayoutEngine paneCountForLayout:_layoutMode];
    BOOL anyApp = NO;
    for (NSInteger i = 0; i < panes; i++) {
        if ([self bundleIDForPaneIndex:i].length > 0) { anyApp = YES; break; }
    }
    if (!anyApp) return;

    CGFloat roundedRatio = floor(_primarySplitRatio * 20.0 + 0.5) / 20.0;
    NSArray<NSString *> *activeSlice = [_paneApps subarrayWithRange:NSMakeRange(0, MIN(panes, (NSInteger)_paneApps.count))];

    NSMutableArray<NSDictionary *> *list = [_recentSetups mutableCopy] ?: [NSMutableArray array];
    NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < list.count; i++) {
        NSDictionary *item = list[i];
        NSInteger itemLayout = [item[@"layout"] integerValue];
        CGFloat itemRatio = [item[@"ratio"] doubleValue];
        NSArray *itemApps = item[@"apps"];
        NSArray *itemSlice = ([itemApps isKindOfClass:[NSArray class]] && (NSInteger)itemApps.count >= panes)
            ? [itemApps subarrayWithRange:NSMakeRange(0, panes)] : @[];
        if (itemLayout == _layoutMode && [itemSlice isEqualToArray:activeSlice] && fabs(itemRatio - roundedRatio) < 0.04) {
            [toRemove addIndex:i];
        }
    }
    [list removeObjectsAtIndexes:toRemove];

    NSDictionary *entry = @{
        @"layout": @(_layoutMode),
        @"ratio": @(roundedRatio),
        @"secondaryRatio": @(_secondarySplitRatio),
        @"apps": _paneApps ?: @[@"", @"", @"", @""],
        @"ts": @([[NSDate date] timeIntervalSince1970])
    };
    [list insertObject:entry atIndex:0];
    if (list.count > 4) {
        [list removeObjectsInRange:NSMakeRange(4, list.count - 4)];
    }
    _recentSetups = [list copy];
    [self save];
}

- (void)applyRecentSetup:(NSDictionary *)setup {
    if (![setup isKindOfClass:[NSDictionary class]]) return;
    NSInteger lay = [setup[@"layout"] integerValue];
    if (lay >= 0 && lay <= HBLayoutModeTripleBottomMain) _layoutMode = (HBLayoutMode)lay;
    if (setup[@"ratio"]) _primarySplitRatio = MIN(0.80, MAX(0.20, [setup[@"ratio"] doubleValue]));
    if (setup[@"secondaryRatio"]) _secondarySplitRatio = MIN(0.80, MAX(0.20, [setup[@"secondaryRatio"] doubleValue]));
    NSArray *apps = setup[@"apps"];
    if ([apps isKindOfClass:[NSArray class]]) {
        NSMutableArray *norm = [NSMutableArray arrayWithCapacity:4];
        for (NSInteger i = 0; i < 4; i++) {
            [norm addObject:(i < (NSInteger)apps.count && [apps[i] isKindOfClass:[NSString class]]) ? apps[i] : @""];
        }
        _paneApps = [norm copy];
    }
    [self recordCurrentAsRecentSetup];
}

- (void)saveParkingLatitude:(double)lat longitude:(double)lon {
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:[self prefsFilePath]] ?: [NSMutableDictionary dictionary];
    double now = [[NSDate date] timeIntervalSince1970];
    dict[kHBPrefParkLat] = @(lat);
    dict[kHBPrefParkLon] = @(lon);
    dict[kHBPrefParkTime] = @(now);
    dict[kHBPrefParkStatus] = @"ok";
    dict[kHBPrefParkStatusTime] = @(now);
    [dict writeToFile:[self prefsFilePath] atomically:YES];
    CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);
}

- (nullable NSDictionary *)savedParkingLocation {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:[self prefsFilePath]];
    if (!dict[kHBPrefParkLat] || !dict[kHBPrefParkLon]) return nil;
    return @{
        @"lat": dict[kHBPrefParkLat],
        @"lon": dict[kHBPrefParkLon],
        @"time": dict[kHBPrefParkTime] ?: @(0)
    };
}

- (NSString *)exportToJSONString {
    NSDictionary *payload = @{
        @"version": @(16),
        @"layoutMode": @(_layoutMode),
        @"primaryRatio": @(_primarySplitRatio),
        @"secondaryRatio": @(_secondarySplitRatio),
        @"dockPosition": @(_dockPosition),
        @"themeMode": @(_themeMode),
        @"uiScaleSize": @(_uiScaleSize),
        @"lowRAMSetting": @(_lowRAMSetting),
        @"maxActivePanes": @(_maxActivePanes),
        @"showPaneHeaders": @(_showPaneHeaders),
        @"showGPSSpeed": @(_showGPSSpeed),
        @"showMediaControls": @(_showMediaControls),
        @"showNowPlayingBar": @(_showNowPlayingBar),
        @"drivingGesturesEnabled": @(_drivingGesturesEnabled),
        @"deepSleepEnabled": @(_deepSleepEnabled),
        @"autoParkingPinEnabled": @(_autoParkingPinEnabled),
        @"appLanguage": _appLanguage ?: @"vi",
        @"autoHideDock": @(_autoHideDock),
        @"autoHideDockDelay": @(_autoHideDockDelay),
        @"fullScreenSplit": @(_fullScreenSplit),
        @"keepNativeAppLayout": @(_keepNativeAppLayout),
        @"screenShrinkEnabled": @(_screenShrinkEnabled),
        @"screenShrinkBottomPct": @(_screenShrinkBottomPct),
        @"screenShrinkTopPct": @(_screenShrinkTopPct),
        @"screenShrinkLeftPct": @(_screenShrinkLeftPct),
        @"screenShrinkRightPct": @(_screenShrinkRightPct),
        @"enabledApps": _enabledApps ?: @[],
        @"paneApps": _paneApps ?: @[@"", @"", @"", @""],
        @"recentSetups": _recentSetups ?: @[]
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:NSJSONWritingPrettyPrinted error:nil];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"{}";
}

- (BOOL)importFromJSONString:(NSString *)jsonString {
    NSData *data = [jsonString dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return NO;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return NO;
    NSDictionary *d = (NSDictionary *)obj;
    if (d[@"layoutMode"]) _layoutMode = (HBLayoutMode)[d[@"layoutMode"] integerValue];
    if (d[@"primaryRatio"]) _primarySplitRatio = MIN(0.80, MAX(0.20, [d[@"primaryRatio"] doubleValue]));
    if (d[@"secondaryRatio"]) _secondarySplitRatio = MIN(0.80, MAX(0.20, [d[@"secondaryRatio"] doubleValue]));
    if (d[@"dockPosition"]) _dockPosition = (HBDockPosition)[d[@"dockPosition"] integerValue];
    if (d[@"themeMode"]) _themeMode = (HBThemeMode)[d[@"themeMode"] integerValue];
    if (d[@"uiScaleSize"]) _uiScaleSize = (HBUiScaleSize)[d[@"uiScaleSize"] integerValue];
    if (d[@"lowRAMSetting"]) _lowRAMSetting = (HBLowRAMSetting)[d[@"lowRAMSetting"] integerValue];
    if (d[@"maxActivePanes"]) _maxActivePanes = MIN(4, MAX(1, [d[@"maxActivePanes"] integerValue]));
    if ([d[@"appLanguage"] isKindOfClass:[NSString class]]) _appLanguage = [d[@"appLanguage"] isEqualToString:@"en"] ? @"en" : @"vi";
    if (d[@"autoHideDock"] != nil) _autoHideDock = [d[@"autoHideDock"] boolValue];
    if (d[@"autoHideDockDelay"] != nil) _autoHideDockDelay = MIN(10, MAX(5, [d[@"autoHideDockDelay"] integerValue]));
    if (d[@"fullScreenSplit"] != nil) _fullScreenSplit = [d[@"fullScreenSplit"] boolValue];
    if (d[@"keepNativeAppLayout"] != nil) _keepNativeAppLayout = [d[@"keepNativeAppLayout"] boolValue];
    if (d[@"screenShrinkEnabled"] != nil) _screenShrinkEnabled = [d[@"screenShrinkEnabled"] boolValue];
    if (d[@"screenShrinkBottomPct"] != nil) _screenShrinkBottomPct = MIN(35, MAX(0, [d[@"screenShrinkBottomPct"] integerValue]));
    if (d[@"screenShrinkTopPct"] != nil) _screenShrinkTopPct = MIN(35, MAX(0, [d[@"screenShrinkTopPct"] integerValue]));
    if (d[@"screenShrinkLeftPct"] != nil) _screenShrinkLeftPct = MIN(35, MAX(0, [d[@"screenShrinkLeftPct"] integerValue]));
    if (d[@"screenShrinkRightPct"] != nil) _screenShrinkRightPct = MIN(35, MAX(0, [d[@"screenShrinkRightPct"] integerValue]));
    if ([d[@"enabledApps"] isKindOfClass:[NSArray class]]) _enabledApps = [d[@"enabledApps"] copy];
    if ([d[@"paneApps"] isKindOfClass:[NSArray class]]) _paneApps = [d[@"paneApps"] copy];
    if ([d[@"recentSetups"] isKindOfClass:[NSArray class]]) _recentSetups = [d[@"recentSetups"] copy];
    [self save];
    return YES;
}

- (CGFloat)paneCornerRadiusValue {
    switch (_paneCornerStyle) {
        case 0: return 14.0;
        case 2: return 24.0;
        default: return 20.0;
    }
}

- (UIEdgeInsets)effectiveScreenShrinkInsetsForSize:(CGSize)fullSize {
    if (!_screenShrinkEnabled || fullSize.width <= 10.0 || fullSize.height <= 10.0) {
        return UIEdgeInsetsZero;
    }
    NSInteger topPct = MIN(35, MAX(0, _screenShrinkTopPct));
    NSInteger bottomPct = MIN(35, MAX(0, _screenShrinkBottomPct));
    if (topPct + bottomPct > 45) {
        bottomPct = MAX(0, 45 - topPct);
    }
    NSInteger leftPct = MIN(35, MAX(0, _screenShrinkLeftPct));
    NSInteger rightPct = MIN(35, MAX(0, _screenShrinkRightPct));
    if (leftPct + rightPct > 40) {
        rightPct = MAX(0, 40 - leftPct);
    }
    return UIEdgeInsetsMake(
        floor(fullSize.height * ((CGFloat)topPct / 100.0)),
        floor(fullSize.width * ((CGFloat)leftPct / 100.0)),
        floor(fullSize.height * ((CGFloat)bottomPct / 100.0)),
        floor(fullSize.width * ((CGFloat)rightPct / 100.0))
    );
}

@end
