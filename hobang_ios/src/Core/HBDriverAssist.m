#import "HBDriverAssist.h"
#import "HBTypes.h"
#import "HoBangPrivateHeaders.h"
#import <CoreFoundation/CoreFoundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <objc/runtime.h>
#import <objc/message.h>

typedef Boolean (*MRMediaRemoteSendCommandFn)(uint32_t command, CFDictionaryRef options);
typedef void (*MRMediaRemoteGetNowPlayingInfoFn)(dispatch_queue_t queue, void (^completion)(CFDictionaryRef info));

@interface HBDriverAssist ()
@property (nonatomic, strong, nullable) id locationManager;
@property (nonatomic, strong, nullable) id locationInUseAssertion;
@property (nonatomic, copy, nullable) NSArray<NSDictionary *> *locationCandidates;
@property (nonatomic, assign) NSInteger locationCandidateIndex;
@property (nonatomic, assign) NSUInteger locationAttemptGen;
@property (nonatomic, assign) BOOL continuousMonitoringActive;
@property (nonatomic, assign) BOOL receivedLiveFixForCurrentCandidate;
@property (nonatomic, assign) BOOL receivedSpeedForCurrentCandidate;
@property (nonatomic, assign) BOOL allCandidatesDenied;
@property (nonatomic, assign) CFTimeInterval lastLocationFixMediaTime;
@property (nonatomic, assign) CFTimeInterval lastSpeedEventMediaTime;
@property (nonatomic, assign) NSUInteger stalenessGen;
@property (nonatomic, assign) BOOL oneShotPinPending;
@property (nonatomic, assign) NSUInteger oneShotPinGen;
@property (nonatomic, strong, nullable) NSMutableArray<void (^)(BOOL, double, double, NSString * _Nullable)> *oneShotPinCompletions;
@property (nonatomic, strong, nullable) id lastLocationObj;
@property (nonatomic, copy, nullable) void (^speedCallback)(NSInteger speedKmh);
@property (nonatomic, assign, readwrite) BOOL hasLocationFix;
@property (nonatomic, assign, readwrite) double lastLatitude;
@property (nonatomic, assign, readwrite) double lastLongitude;
@property (nonatomic, assign, readwrite) double lastHorizontalAccuracy;
@property (nonatomic, copy, readwrite, nullable) NSString *activeLocationSourceLabel;
@property (nonatomic, strong, nullable) UIView *hiddenVolumeView;
@property (nonatomic, assign) CGFloat savedBrightness;
@property (nonatomic, assign) BOOL inDeepSleep;
- (void)ensureLocationPipelineStarted;
- (void)completeOneShotParkingPinSuccess:(BOOL)success lat:(double)lat lon:(double)lon errorCode:(nullable NSString *)errorCode;
- (void)recordCachedLocationForParkingOnly:(id)loc;
- (void)processLiveLocationObject:(id)loc;
@end

@implementation HBDriverAssist

+ (instancetype)sharedInstance {
    static HBDriverAssist *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HBDriverAssist alloc] init];
    });
    return instance;
}

- (void *)mediaRemoteHandle {
    static void *handle = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
    });
    return handle;
}

- (void)ensureCoreLocationLoaded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/Frameworks/CoreLocation.framework/CoreLocation", RTLD_LAZY);
    });
}

- (void)ensureMediaPlayerLoaded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/Frameworks/MediaPlayer.framework/MediaPlayer", RTLD_LAZY);
    });
}

- (void)ensureAVFoundationLoaded {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dlopen("/System/Library/Frameworks/AVFoundation.framework/AVFoundation", RTLD_LAZY);
    });
}

- (void)sendMediaCommand:(HBMediaCommand)command {
    @try {
        void *h = [self mediaRemoteHandle];
        if (!h) return;
        MRMediaRemoteSendCommandFn fn = (MRMediaRemoteSendCommandFn)dlsym(h, "MRMediaRemoteSendCommand");
        if (fn) fn((uint32_t)command, NULL);
    } @catch (NSException *e) {}
}

- (void)fetchNowPlayingTitle:(void (^)(NSString * _Nullable displayText))completion {
    if (!completion) return;
    @try {
        void *h = [self mediaRemoteHandle];
        if (!h) { completion(nil); return; }
        MRMediaRemoteGetNowPlayingInfoFn fn = (MRMediaRemoteGetNowPlayingInfoFn)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
        if (!fn) { completion(nil); return; }

        fn(dispatch_get_main_queue(), ^(CFDictionaryRef infoRef) {
            NSDictionary *info = (__bridge NSDictionary *)infoRef;
            NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
            NSString *artist = info[@"kMRMediaRemoteNowPlayingInfoArtist"];
            if (title.length > 0) {
                NSString *text = (artist.length > 0)
                    ? [NSString stringWithFormat:@"♪ %@ • %@", title, artist]
                    : [NSString stringWithFormat:@"♪ %@", title];
                completion(text);
            } else {
                completion(nil);
            }
        });
    } @catch (NSException *e) {
        completion(nil);
    }
}

- (void)fetchNowPlayingMetadata:(void (^)(NSDictionary * _Nullable metadata))completion {
    if (!completion) return;
    @try {
        void *h = [self mediaRemoteHandle];
        if (!h) { completion(nil); return; }
        MRMediaRemoteGetNowPlayingInfoFn fn = (MRMediaRemoteGetNowPlayingInfoFn)dlsym(h, "MRMediaRemoteGetNowPlayingInfo");
        if (!fn) { completion(nil); return; }

        fn(dispatch_get_main_queue(), ^(CFDictionaryRef infoRef) {
            NSDictionary *info = (__bridge NSDictionary *)infoRef;
            if (![info isKindOfClass:[NSDictionary class]] || info.count == 0) {
                completion(nil);
                return;
            }
            NSMutableDictionary *meta = [NSMutableDictionary dictionary];
            NSString *title = info[@"kMRMediaRemoteNowPlayingInfoTitle"];
            NSString *artist = info[@"kMRMediaRemoteNowPlayingInfoArtist"];
            NSString *album = info[@"kMRMediaRemoteNowPlayingInfoAlbum"];
            NSData *artData = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
            NSNumber *rate = info[@"kMRMediaRemoteNowPlayingInfoPlaybackRate"];
            NSNumber *elapsed = info[@"kMRMediaRemoteNowPlayingInfoElapsedTime"];
            NSDate *timestamp = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
            NSNumber *duration = info[@"kMRMediaRemoteNowPlayingInfoDuration"];

            if ([elapsed isKindOfClass:[NSNumber class]] && [rate isKindOfClass:[NSNumber class]] &&
                [rate doubleValue] > 0.05 && [timestamp isKindOfClass:[NSDate class]]) {
                NSTimeInterval delta = [[NSDate date] timeIntervalSinceDate:timestamp];
                if (delta > 0.0 && delta < 3600.0) {
                    elapsed = @(MAX(0.0, [elapsed doubleValue] + delta * [rate doubleValue]));
                }
            }

            if ([title isKindOfClass:[NSString class]] && title.length > 0) meta[@"title"] = title;
            if ([artist isKindOfClass:[NSString class]] && artist.length > 0) meta[@"artist"] = artist;
            if ([album isKindOfClass:[NSString class]] && album.length > 0) meta[@"album"] = album;
            if ([artData isKindOfClass:[NSData class]] && artData.length > 0) meta[@"artworkData"] = artData;
            if ([rate isKindOfClass:[NSNumber class]]) meta[@"playbackRate"] = rate;
            if ([elapsed isKindOfClass:[NSNumber class]]) meta[@"elapsed"] = elapsed;
            if ([duration isKindOfClass:[NSNumber class]]) meta[@"duration"] = duration;

            completion(meta.count > 0 ? meta : nil);
        });
    } @catch (NSException *e) {
        completion(nil);
    }
}

- (void)activateVoiceAssistant {
    @try {
        Class siriClass = objc_getClass("SBAssistantController");
        if (siriClass && [siriClass respondsToSelector:@selector(sharedInstanceIfExists)]) {
            SBAssistantController *ctrl = [siriClass sharedInstanceIfExists];
            if (ctrl && [ctrl respondsToSelector:@selector(activateIgnoringTouches)]) {
                [ctrl activateIgnoringTouches];
            }
        }
    } @catch (NSException *e) {}
}

- (CGFloat)currentScreenBrightness {
    return [UIScreen mainScreen].brightness;
}

- (void)setScreenBrightness:(CGFloat)brightness {
    CGFloat clamped = MIN(1.0, MAX(0.05, brightness));
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIScreen mainScreen].brightness = clamped;
    });
}

- (float)currentSystemVolume {
    @try {
        [self ensureAVFoundationLoaded];
        Class avCls = objc_getClass("AVAudioSession");
        SEL sharedSel = NSSelectorFromString(@"sharedInstance");
        SEL volSel = NSSelectorFromString(@"outputVolume");
        if (avCls && [avCls respondsToSelector:sharedSel]) {
            id session = ((id (*)(id, SEL))objc_msgSend)(avCls, sharedSel);
            if (session && [session respondsToSelector:volSel]) {
                return ((float (*)(id, SEL))objc_msgSend)(session, volSel);
            }
        }
    } @catch (NSException *e) {}
    return 0.5f;
}

- (void)setSystemVolume:(float)volume {
    float clamped = MIN(1.0f, MAX(0.0f, volume));
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            [self ensureMediaPlayerLoaded];
            if (!self.hiddenVolumeView) {
                Class mpCls = objc_getClass("MPVolumeView");
                if (mpCls) {
                    self.hiddenVolumeView = [[mpCls alloc] initWithFrame:CGRectMake(-1000, -1000, 1, 1)];
                }
            }
            for (UIView *sub in self.hiddenVolumeView.subviews) {
                if ([sub isKindOfClass:[UISlider class]]) {
                    ((UISlider *)sub).value = clamped;
                    break;
                }
            }
        } @catch (NSException *e) {}
    });
}

- (NSString *)prefsFilePath {
    return @"/var/mobile/Library/Preferences/com.hobang.carplay.prefs.plist";
}

- (BOOL)isGlobalLocationServicesEnabledWithClass:(Class)clCls {
    if (!clCls) return NO;
    SEL enabledSel = NSSelectorFromString(@"locationServicesEnabled");
    if ([clCls respondsToSelector:enabledSel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(clCls, enabledSel);
    }
    return YES;
}

- (int)syncAuthStatusForKind:(NSString *)kind value:(NSString *)value class:(Class)clCls {
    if (!clCls) return 0;
    @try {
        if ([kind isEqualToString:@"path"] && value.length > 0) {
            SEL pathSel = NSSelectorFromString(@"authorizationStatusForBundlePath:");
            if ([clCls respondsToSelector:pathSel]) {
                return ((int (*)(id, SEL, id))objc_msgSend)(clCls, pathSel, value);
            }
            SEL bundleSel = NSSelectorFromString(@"authorizationStatusForBundle:");
            NSBundle *b = [NSBundle bundleWithPath:value];
            if (b && [clCls respondsToSelector:bundleSel]) {
                return ((int (*)(id, SEL, id))objc_msgSend)(clCls, bundleSel, b);
            }
        } else if ([kind isEqualToString:@"bid"] && value.length > 0) {
            SEL bidSel = NSSelectorFromString(@"authorizationStatusForBundleIdentifier:");
            if ([clCls respondsToSelector:bidSel]) {
                return ((int (*)(id, SEL, id))objc_msgSend)(clCls, bidSel, value);
            }
        } else {
            SEL clsAuthSel = NSSelectorFromString(@"authorizationStatus");
            if ([clCls respondsToSelector:clsAuthSel]) {
                return ((int (*)(id, SEL))objc_msgSend)(clCls, clsAuthSel);
            }
        }
    } @catch (NSException *e) {}
    return 0;
}

- (NSString *)labelForLocationKind:(NSString *)kind value:(NSString *)value {
    if ([kind isEqualToString:@"bid"]) {
        if ([value isEqualToString:@"com.apple.Maps"]) return @"Apple Maps";
        if ([value isEqualToString:@"com.google.Maps"]) return @"Google Maps";
        if ([value isEqualToString:@"vn.vietmap.live"] || [value isEqualToString:@"com.vietmap.live"] || [value isEqualToString:@"com.vietmap.s2"]) return @"Vietmap";
        if ([value isEqualToString:@"com.waze.iphone"]) return @"Waze";
        if ([value isEqualToString:@"com.apple.weather"]) return @"Weather";
        if ([value isEqualToString:@"com.apple.springboard"]) return @"SpringBoard";
        return value;
    }
    if ([kind isEqualToString:@"path"] && value.length > 0) {
        return [[value lastPathComponent] stringByDeletingPathExtension] ?: value;
    }
    return @"System GPS";
}

- (NSArray<NSDictionary *> *)buildRankedLocationCandidatesWithClass:(Class)clCls {
    // Ưu tiên cao nhất: các ứng dụng bản đồ / dẫn đường / thời tiết đã cấp quyền GPS liên tục (Always hoặc WhenInUse + CLInUseAssertion)
    NSMutableArray<NSDictionary *> *alwaysApps = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *whenInUseApps = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *alwaysPrimarySys = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *whenInUsePrimarySys = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *defaultEntries = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *undeterminedApps = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *secondarySys = [NSMutableArray array];

    NSArray<NSString *> *bids = @[
        @"com.apple.Maps",
        @"com.google.Maps",
        @"vn.vietmap.live",
        @"com.vietmap.live",
        @"com.vietmap.s2",
        @"com.waze.iphone",
        @"com.apple.weather",
        @"com.apple.springboard"
    ];
    for (NSString *bid in bids) {
        int st = [self syncAuthStatusForKind:@"bid" value:bid class:clCls];
        if (st == 1 || st == 2) continue; // Bỏ qua app bị từ chối quyền vị trí
        NSDictionary *entry = @{ @"kind": @"bid", @"value": bid, @"auth": @(st), @"label": [self labelForLocationKind:@"bid" value:bid] };
        if (st == 3) {
            [alwaysApps addObject:entry];
        } else if (st == 4) {
            [whenInUseApps addObject:entry];
        } else if (st == 0) {
            [undeterminedApps addObject:entry];
        }
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *primarySysPaths = @[
        @"/System/Library/LocationBundles/Traffic.bundle",
        @"/System/Library/LocationBundles/FindMyDevice.bundle",
        @"/System/Library/LocationBundles/EmergencyCall.bundle",
        @"/System/Library/LocationBundles/Weather.bundle",
        @"/System/Library/LocationBundles/Siri.bundle"
    ];
    NSMutableSet<NSString *> *seenPaths = [NSMutableSet set];
    for (NSString *p in primarySysPaths) {
        if (![fm fileExistsAtPath:p] || [seenPaths containsObject:p]) continue;
        [seenPaths addObject:p];
        int st = [self syncAuthStatusForKind:@"path" value:p class:clCls];
        if (st == 1 || st == 2) continue;
        NSDictionary *entry = @{ @"kind": @"path", @"value": p, @"auth": @(st), @"label": [self labelForLocationKind:@"path" value:p] };
        if (st == 3) {
            [alwaysPrimarySys addObject:entry];
        } else if (st == 4) {
            [whenInUsePrimarySys addObject:entry];
        } else if (st == 0 && [p hasSuffix:@"Traffic.bundle"]) {
            [undeterminedApps addObject:entry];
        }
    }

    int defAuth = [self syncAuthStatusForKind:@"default" value:@"" class:clCls];
    if (defAuth != 1 && defAuth != 2) {
        [defaultEntries addObject:@{ @"kind": @"default", @"value": @"", @"auth": @(defAuth), @"label": @"SpringBoard" }];
    }

    // Các LocationBundle phụ còn lại (TimeZone, CompassCalibration, Routine...) chỉ dùng làm phương án dự phòng cuối cùng
    NSArray<NSString *> *dirItems = [fm contentsOfDirectoryAtPath:@"/System/Library/LocationBundles" error:nil];
    for (NSString *item in dirItems) {
        if (![item hasSuffix:@".bundle"]) continue;
        NSString *full = [@"/System/Library/LocationBundles" stringByAppendingPathComponent:item];
        if ([seenPaths containsObject:full]) continue;
        [seenPaths addObject:full];
        int st = [self syncAuthStatusForKind:@"path" value:full class:clCls];
        if (st == 3 || st == 4) {
            [secondarySys addObject:@{ @"kind": @"path", @"value": full, @"auth": @(st), @"label": [self labelForLocationKind:@"path" value:full] }];
        }
    }

    NSMutableArray<NSDictionary *> *ranked = [NSMutableArray array];
    [ranked addObjectsFromArray:alwaysApps];
    [ranked addObjectsFromArray:whenInUseApps];
    [ranked addObjectsFromArray:alwaysPrimarySys];
    [ranked addObjectsFromArray:whenInUsePrimarySys];
    if (defAuth >= 3) {
        [ranked addObjectsFromArray:defaultEntries];
    }
    [ranked addObjectsFromArray:undeterminedApps];
    if (defAuth < 3) {
        [ranked addObjectsFromArray:defaultEntries];
    }
    [ranked addObjectsFromArray:secondarySys];

    if (ranked.count > 20) {
        return [ranked subarrayWithRange:NSMakeRange(0, 20)];
    }
    return [ranked copy];
}

- (void)teardownCurrentLocationManager {
    @try {
        if (self.locationManager) {
            if ([self.locationManager respondsToSelector:NSSelectorFromString(@"stopUpdatingLocation")]) {
                ((void (*)(id, SEL))objc_msgSend)(self.locationManager, NSSelectorFromString(@"stopUpdatingLocation"));
            }
            if ([self.locationManager respondsToSelector:NSSelectorFromString(@"setDelegate:")]) {
                ((void (*)(id, SEL, id))objc_msgSend)(self.locationManager, NSSelectorFromString(@"setDelegate:"), nil);
            }
            self.locationManager = nil;
        }
    } @catch (NSException *e) {
        self.locationManager = nil;
    }

    @try {
        if (self.locationInUseAssertion) {
            SEL invSel = NSSelectorFromString(@"invalidate");
            if ([self.locationInUseAssertion respondsToSelector:invSel]) {
                ((void (*)(id, SEL))objc_msgSend)(self.locationInUseAssertion, invSel);
            }
            self.locationInUseAssertion = nil;
        }
    } @catch (NSException *e) {
        self.locationInUseAssertion = nil;
    }
}

- (void)acquireInUseAssertionForKind:(NSString *)kind value:(NSString *)value {
    Class assertionCls = objc_getClass("CLInUseAssertion");
    if (!assertionCls || value.length == 0) return;
    @try {
        SEL newBidSel = NSSelectorFromString(@"newAssertionForBundleIdentifier:withReason:");
        SEL newBundleSel = NSSelectorFromString(@"newAssertionForBundle:withReason:");
        if ([kind isEqualToString:@"bid"] && [assertionCls respondsToSelector:newBidSel]) {
            self.locationInUseAssertion = CFBridgingRelease(
                ((CFTypeRef (*)(id, SEL, id, id))objc_msgSend)(assertionCls, newBidSel, value, @"HoBang")
            );
        } else if ([kind isEqualToString:@"path"]) {
            NSBundle *bundle = [NSBundle bundleWithPath:value];
            if (bundle && [assertionCls respondsToSelector:newBundleSel]) {
                self.locationInUseAssertion = CFBridgingRelease(
                    ((CFTypeRef (*)(id, SEL, id, id))objc_msgSend)(assertionCls, newBundleSel, bundle, @"HoBang")
                );
            } else if (bundle.bundleIdentifier.length > 0 && [assertionCls respondsToSelector:newBidSel]) {
                self.locationInUseAssertion = CFBridgingRelease(
                    ((CFTypeRef (*)(id, SEL, id, id))objc_msgSend)(assertionCls, newBidSel, bundle.bundleIdentifier, @"HoBang")
                );
            }
        }
    } @catch (NSException *e) {
        self.locationInUseAssertion = nil;
    }
}

- (id)instantiateLocationManagerWithClass:(Class)clCls kind:(NSString *)kind value:(NSString *)value usedDelegateInit:(BOOL *)outUsedDelegateInit {
    if (outUsedDelegateInit) *outUsedDelegateInit = NO;
    if (!clCls) return nil;
    id mgr = nil;
    @try {
        SEL initPathDelQ = NSSelectorFromString(@"initWithEffectiveBundlePath:delegate:onQueue:");
        SEL initBundleDelQ = NSSelectorFromString(@"initWithEffectiveBundle:delegate:onQueue:");
        SEL initPath = NSSelectorFromString(@"initWithEffectiveBundlePath:");
        SEL initBidDelQ = NSSelectorFromString(@"initWithEffectiveBundleIdentifier:delegate:onQueue:");
        SEL initBid = NSSelectorFromString(@"initWithEffectiveBundleIdentifier:");

        if ([kind isEqualToString:@"path"] && value.length > 0) {
            if ([clCls instancesRespondToSelector:initPathDelQ]) {
                mgr = ((id (*)(id, SEL, id, id, dispatch_queue_t))objc_msgSend)([clCls alloc], initPathDelQ, value, self, dispatch_get_main_queue());
                if (mgr && outUsedDelegateInit) *outUsedDelegateInit = YES;
            } else if ([clCls instancesRespondToSelector:initBundleDelQ]) {
                NSBundle *b = [NSBundle bundleWithPath:value];
                if (b) {
                    mgr = ((id (*)(id, SEL, id, id, dispatch_queue_t))objc_msgSend)([clCls alloc], initBundleDelQ, b, self, dispatch_get_main_queue());
                    if (mgr && outUsedDelegateInit) *outUsedDelegateInit = YES;
                }
            } else if ([clCls instancesRespondToSelector:initPath]) {
                mgr = ((id (*)(id, SEL, id))objc_msgSend)([clCls alloc], initPath, value);
            }
        } else if ([kind isEqualToString:@"bid"] && value.length > 0) {
            if ([clCls instancesRespondToSelector:initBidDelQ]) {
                mgr = ((id (*)(id, SEL, id, id, dispatch_queue_t))objc_msgSend)([clCls alloc], initBidDelQ, value, self, dispatch_get_main_queue());
                if (mgr && outUsedDelegateInit) *outUsedDelegateInit = YES;
            } else if ([clCls instancesRespondToSelector:initBid]) {
                mgr = ((id (*)(id, SEL, id))objc_msgSend)([clCls alloc], initBid, value);
            }
        } else {
            mgr = [[clCls alloc] init];
        }
    } @catch (NSException *e) {
        mgr = nil;
    }
    return mgr;
}

- (void)activateLocationCandidateAtIndex:(NSInteger)index {
    [self teardownCurrentLocationManager];

    if (index < 0 || index >= (NSInteger)self.locationCandidates.count) {
        if (self.oneShotPinPending) {
            if (self.hasLocationFix) {
                [self completeOneShotParkingPinSuccess:YES lat:self.lastLatitude lon:self.lastLongitude errorCode:nil];
            } else {
                [self completeOneShotParkingPinSuccess:NO lat:0 lon:0 errorCode:(self.allCandidatesDenied ? @"denied" : @"timeout")];
            }
        }
        // Nếu xe đang ở hầm xe/trong nhà khiến tất cả candidate tạm thời chưa bắt được vệ tinh,
        // tự thử lại sau 15 giây khi chế độ theo dõi tốc độ/đỗ xe vẫn đang bật.
        if (self.continuousMonitoringActive) {
            self.activeLocationSourceLabel = nil;
            NSUInteger retryGen = ++self.locationAttemptGen;
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!weakSelf || weakSelf.locationAttemptGen != retryGen || !weakSelf.continuousMonitoringActive) return;
                weakSelf.locationCandidates = nil;
                [weakSelf ensureLocationPipelineStarted];
            });
        }
        return;
    }

    [self ensureCoreLocationLoaded];
    Class clCls = objc_getClass("CLLocationManager");
    if (!clCls) return;

    self.locationCandidateIndex = index;
    self.receivedLiveFixForCurrentCandidate = NO;
    self.receivedSpeedForCurrentCandidate = NO;
    NSUInteger gen = ++self.locationAttemptGen;

    NSDictionary *cand = self.locationCandidates[index];
    NSString *kind = cand[@"kind"] ?: @"default";
    NSString *val = cand[@"value"] ?: @"";
    NSString *label = cand[@"label"] ?: [self labelForLocationKind:kind value:val];

    // Giữ CLInUseAssertion để locationd cho phép SpringBoard nhận GPS kể cả với bundle chỉ có quyền WhenInUse (4)
    [self acquireInUseAssertionForKind:kind value:val];

    BOOL usedDelegateInit = NO;
    id mgr = [self instantiateLocationManagerWithClass:clCls kind:kind value:val usedDelegateInit:&usedDelegateInit];
    if (!mgr) {
        [self activateLocationCandidateAtIndex:index + 1];
        return;
    }

    @try {
        if (!usedDelegateInit && [mgr respondsToSelector:NSSelectorFromString(@"setDelegate:")]) {
            ((void (*)(id, SEL, id))objc_msgSend)(mgr, NSSelectorFromString(@"setDelegate:"), self);
        }
        if ([mgr respondsToSelector:NSSelectorFromString(@"setDesiredAccuracy:")]) {
            ((void (*)(id, SEL, double))objc_msgSend)(mgr, NSSelectorFromString(@"setDesiredAccuracy:"), -2.0); // kCLLocationAccuracyBestForNavigation
        }
        if ([mgr respondsToSelector:NSSelectorFromString(@"setDistanceFilter:")]) {
            ((void (*)(id, SEL, double))objc_msgSend)(mgr, NSSelectorFromString(@"setDistanceFilter:"), -1.0); // kCLDistanceFilterNone
        }
        if ([mgr respondsToSelector:NSSelectorFromString(@"setPausesLocationUpdatesAutomatically:")]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(mgr, NSSelectorFromString(@"setPausesLocationUpdatesAutomatically:"), NO);
        }
        @try {
            if ([mgr respondsToSelector:NSSelectorFromString(@"setActivityType:")]) {
                ((void (*)(id, SEL, NSInteger))objc_msgSend)(mgr, NSSelectorFromString(@"setActivityType:"), (NSInteger)2); // CLActivityTypeAutomotiveNavigation
            }
        } @catch (NSException *e) {}
        @try {
            if ([mgr respondsToSelector:NSSelectorFromString(@"setAllowsBackgroundLocationUpdates:")]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(mgr, NSSelectorFromString(@"setAllowsBackgroundLocationUpdates:"), YES);
            }
        } @catch (NSException *e) {}
    } @catch (NSException *e) {}

    self.locationManager = mgr;
    self.activeLocationSourceLabel = label;

    @try {
        if ([mgr respondsToSelector:NSSelectorFromString(@"startUpdatingLocation")]) {
            ((void (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"startUpdatingLocation"));
        }
        // Chỉ lưu tọa độ cached làm dự phòng đỗ xe, TUYỆT ĐỐI không khóa candidate bằng cached location!
        if ([mgr respondsToSelector:NSSelectorFromString(@"location")]) {
            id cachedLoc = ((id (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"location"));
            if (cachedLoc) {
                [self recordCachedLocationForParkingOnly:cachedLoc];
            }
        }
    } @catch (NSException *e) {}

    __weak typeof(self) weakSelf = self;
    // Pha 1 (4.0s): chưa nhận bất kỳ callback live nào -> chuyển ngay sang nguồn GPS tiếp theo
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || weakSelf.locationAttemptGen != gen) return;
        if (!weakSelf.continuousMonitoringActive && !weakSelf.oneShotPinPending) return;
        if (!weakSelf.receivedLiveFixForCurrentCandidate) {
            [weakSelf activateLocationCandidateAtIndex:index + 1];
        }
    });

    // Pha 2 (7.5s): chỉ nhận 1 vị trí thô nhưng không ra tốc độ -> thử tiếp nguồn GNSS khác nếu còn ứng viên
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || weakSelf.locationAttemptGen != gen) return;
        if (!weakSelf.continuousMonitoringActive) return;
        if (!weakSelf.receivedSpeedForCurrentCandidate && (index + 1 < (NSInteger)weakSelf.locationCandidates.count)) {
            [weakSelf activateLocationCandidateAtIndex:index + 1];
        }
    });
}

- (void)ensureLocationPipelineStarted {
    [self ensureCoreLocationLoaded];
    Class clCls = objc_getClass("CLLocationManager");
    if (!clCls) return;
    if (![self isGlobalLocationServicesEnabledWithClass:clCls]) return;

    // Nếu pipeline đang chạy sẵn (đã khóa hoặc đang dò) -> giữ nguyên nhịp, không reset về candidate 0
    if (self.locationManager && self.locationCandidates.count > 0) {
        @try {
            if ([self.locationManager respondsToSelector:NSSelectorFromString(@"startUpdatingLocation")]) {
                ((void (*)(id, SEL))objc_msgSend)(self.locationManager, NSSelectorFromString(@"startUpdatingLocation"));
            }
        } @catch (NSException *e) {}
        return;
    }

    self.allCandidatesDenied = NO;
    self.locationCandidates = [self buildRankedLocationCandidatesWithClass:clCls];
    [self activateLocationCandidateAtIndex:0];
}

- (void)startSpeedMonitoringWithUpdate:(void (^)(NSInteger speedKmh))onSpeedUpdate {
    self.speedCallback = onSpeedUpdate;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            self.continuousMonitoringActive = YES;
            [self ensureLocationPipelineStarted];
        } @catch (NSException *e) {}
    });
}

- (void)stopSpeedMonitoring {
    [self stopSpeedMonitoringWithAutoParkingPin:NO];
}

- (void)stopSpeedMonitoringWithAutoParkingPin:(BOOL)shouldPin {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            self.continuousMonitoringActive = NO;
            self.speedCallback = nil;
            self.stalenessGen++;

            if (!shouldPin) {
                if (!self.oneShotPinPending) {
                    [self teardownCurrentLocationManager];
                    self.locationCandidates = nil;
                }
                return;
            }

            [self ensureCoreLocationLoaded];
            Class clCls = objc_getClass("CLLocationManager");
            if (!clCls || ![self isGlobalLocationServicesEnabledWithClass:clCls]) {
                if (!self.oneShotPinPending) {
                    [self teardownCurrentLocationManager];
                    self.locationCandidates = nil;
                }
                return;
            }

            // 1) Nếu đã có tọa độ GPS mới trong vòng 120s -> lưu ngay lập tức rồi mới tắt GPS!
            CFTimeInterval now = CACurrentMediaTime();
            if (self.hasLocationFix && self.lastLocationFixMediaTime > 0 &&
                (now - self.lastLocationFixMediaTime) <= 120.0) {
                [self writeParkingPinResultSuccess:YES lat:self.lastLatitude lon:self.lastLongitude status:@"ok"];
                if (!self.oneShotPinPending) {
                    [self teardownCurrentLocationManager];
                    self.locationCandidates = nil;
                }
                return;
            }

            // 2) Chưa có tọa độ tươi -> giữ nguyên CLLocationManager đang mở (không teardown trước!) để chốt tọa độ trong tối đa 14s
            BOOL hadTripFallback = self.hasLocationFix;
            double fallbackLat = self.lastLatitude;
            double fallbackLon = self.lastLongitude;

            self.oneShotPinPending = YES;
            NSUInteger pinGen = ++self.oneShotPinGen;
            [self ensureLocationPipelineStarted];

            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(14.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!weakSelf || !weakSelf.oneShotPinPending || weakSelf.oneShotPinGen != pinGen) return;
                double lat = 0, lon = 0;
                if ([weakSelf fetchCurrentCoordinatesLat:&lat lon:&lon]) {
                    [weakSelf completeOneShotParkingPinSuccess:YES lat:lat lon:lon errorCode:nil];
                } else if (hadTripFallback && (fabs(fallbackLat) > 0.0001 || fabs(fallbackLon) > 0.0001)) {
                    [weakSelf completeOneShotParkingPinSuccess:YES lat:fallbackLat lon:fallbackLon errorCode:nil];
                } else {
                    [weakSelf completeOneShotParkingPinSuccess:NO lat:0 lon:0 errorCode:(weakSelf.allCandidatesDenied ? @"denied" : @"timeout")];
                }
            });
        } @catch (NSException *e) {}
    });
}

- (void)writeParkingPinResultSuccess:(BOOL)success lat:(double)lat lon:(double)lon status:(NSString *)status {
    @try {
        NSString *path = [self prefsFilePath];
        NSString *dir = [path stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfFile:path] ?: [NSMutableDictionary dictionary];
        double now = [[NSDate date] timeIntervalSince1970];
        if (success) {
            dict[kHBPrefParkLat] = @(lat);
            dict[kHBPrefParkLon] = @(lon);
            dict[kHBPrefParkTime] = @(now);
            dict[kHBPrefParkStatus] = @"ok";
        } else {
            dict[kHBPrefParkStatus] = status ?: @"timeout";
        }
        dict[kHBPrefParkStatusTime] = @(now);
        [dict writeToFile:path atomically:YES];
        CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)kHBPinParkingDoneNotification,
            NULL,
            NULL,
            YES
        );
    } @catch (NSException *e) {}
}

- (void)completeOneShotParkingPinSuccess:(BOOL)success lat:(double)lat lon:(double)lon errorCode:(nullable NSString *)errorCode {
    self.oneShotPinPending = NO;
    self.oneShotPinGen++;

    [self writeParkingPinResultSuccess:success lat:lat lon:lon status:(success ? @"ok" : (errorCode ?: @"timeout"))];

    NSArray *callbacks = [self.oneShotPinCompletions copy];
    [self.oneShotPinCompletions removeAllObjects];
    for (void (^cb)(BOOL, double, double, NSString * _Nullable) in callbacks) {
        cb(success, lat, lon, errorCode);
    }

    if (!self.continuousMonitoringActive) {
        [self teardownCurrentLocationManager];
        self.locationCandidates = nil;
    }
}

- (void)requestOneShotParkingPinWithCompletion:(void (^ _Nullable)(BOOL success, double lat, double lon, NSString * _Nullable errorCode))completion {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            if (!self.oneShotPinCompletions) {
                self.oneShotPinCompletions = [NSMutableArray array];
            }
            if (completion) {
                [self.oneShotPinCompletions addObject:[completion copy]];
            }

            [self ensureCoreLocationLoaded];
            Class clCls = objc_getClass("CLLocationManager");
            if (!clCls || ![self isGlobalLocationServicesEnabledWithClass:clCls]) {
                [self completeOneShotParkingPinSuccess:NO lat:0 lon:0 errorCode:@"disabled"];
                return;
            }

            // Nếu đã có tọa độ mới trong vòng 45 giây -> lưu & trả kết quả ngay lập tức!
            if (self.hasLocationFix && self.lastLocationFixMediaTime > 0 &&
                (CACurrentMediaTime() - self.lastLocationFixMediaTime) < 45.0) {
                [self completeOneShotParkingPinSuccess:YES lat:self.lastLatitude lon:self.lastLongitude errorCode:nil];
                return;
            }

            self.oneShotPinPending = YES;
            NSUInteger pinGen = ++self.oneShotPinGen;
            [self ensureLocationPipelineStarted];

            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!weakSelf || !weakSelf.oneShotPinPending || weakSelf.oneShotPinGen != pinGen) return;
                double lat = 0, lon = 0;
                if ([weakSelf fetchCurrentCoordinatesLat:&lat lon:&lon]) {
                    [weakSelf completeOneShotParkingPinSuccess:YES lat:lat lon:lon errorCode:nil];
                } else {
                    [weakSelf completeOneShotParkingPinSuccess:NO lat:0 lon:0 errorCode:(weakSelf.allCandidatesDenied ? @"denied" : @"timeout")];
                }
            });
        } @catch (NSException *e) {
            [self completeOneShotParkingPinSuccess:NO lat:0 lon:0 errorCode:@"timeout"];
        }
    });
}

- (BOOL)fetchCurrentCoordinatesLat:(double *)outLat lon:(double *)outLon {
    if (self.hasLocationFix) {
        if (outLat) *outLat = self.lastLatitude;
        if (outLon) *outLon = self.lastLongitude;
        return YES;
    }
    @try {
        if (self.locationManager && [self.locationManager respondsToSelector:NSSelectorFromString(@"location")]) {
            id loc = ((id (*)(id, SEL))objc_msgSend)(self.locationManager, NSSelectorFromString(@"location"));
            if (loc) [self recordCachedLocationForParkingOnly:loc];
        }
    } @catch (NSException *e) {}
    if (self.hasLocationFix) {
        if (outLat) *outLat = self.lastLatitude;
        if (outLon) *outLon = self.lastLongitude;
        return YES;
    }
    return NO;
}

- (void)handleAuthStatusChange:(int)status forManager:(id)manager {
    if (manager != self.locationManager) return;
    if (status == 1 || status == 2) {
        self.allCandidatesDenied = YES;
        NSInteger nextIdx = self.locationCandidateIndex + 1;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (manager == self.locationManager && (self.continuousMonitoringActive || self.oneShotPinPending)) {
                [self activateLocationCandidateAtIndex:nextIdx];
            }
        });
    } else if (status >= 3) {
        @try {
            if ([manager respondsToSelector:NSSelectorFromString(@"startUpdatingLocation")]) {
                ((void (*)(id, SEL))objc_msgSend)(manager, NSSelectorFromString(@"startUpdatingLocation"));
            }
        } @catch (NSException *e) {}
    }
}

- (void)locationManagerDidChangeAuthorization:(id)manager {
    if (manager != self.locationManager) return;
    int st = 0;
    @try {
        SEL authSel = NSSelectorFromString(@"authorizationStatus");
        if ([manager respondsToSelector:authSel]) {
            st = ((int (*)(id, SEL))objc_msgSend)(manager, authSel);
        }
    } @catch (NSException *e) {}
    [self handleAuthStatusChange:st forManager:manager];
}

- (void)locationManager:(id)manager didChangeAuthorizationStatus:(int)status {
    [self handleAuthStatusChange:status forManager:manager];
}

- (void)locationManager:(id)manager didFailWithError:(NSError *)error {
    if (manager != self.locationManager) return;
    // kCLErrorLocationUnknown = 0 là trạng thái đang dò vệ tinh tạm thời -> không bỏ qua
    if (!error || error.code == 0) return;

    // kCLErrorDenied = 1 hoặc kCLErrorPromptDeclined = 18 -> chuyển ngay sang bundle khác
    if (error.code == 1 || error.code == 18) {
        self.allCandidatesDenied = YES;
    }
    if (error.code == 1 || error.code == 18 || !self.receivedLiveFixForCurrentCandidate) {
        NSInteger nextIdx = self.locationCandidateIndex + 1;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (manager == self.locationManager && (self.continuousMonitoringActive || self.oneShotPinPending)) {
                [self activateLocationCandidateAtIndex:nextIdx];
            }
        });
    }
}

- (void)recordCachedLocationForParkingOnly:(id)loc {
    if (!loc) return;
    typedef struct { double latitude; double longitude; } HBCoord2D;
    SEL coordSel = NSSelectorFromString(@"coordinate");
    SEL hAccSel = NSSelectorFromString(@"horizontalAccuracy");
    SEL tsSel = NSSelectorFromString(@"timestamp");

    double hAcc = 999.0;
    if ([loc respondsToSelector:hAccSel]) {
        hAcc = ((double (*)(id, SEL))objc_msgSend)(loc, hAccSel);
    }
    if (hAcc < 0) return;

    NSTimeInterval age = 0;
    if ([loc respondsToSelector:tsSel]) {
        NSDate *ts = ((id (*)(id, SEL))objc_msgSend)(loc, tsSel);
        if (ts) {
            age = fabs([ts timeIntervalSinceNow]);
            if (age > 300.0) return;
        }
    }

    if ([loc respondsToSelector:coordSel]) {
        HBCoord2D c = ((HBCoord2D (*)(id, SEL))objc_msgSend)(loc, coordSel);
        if (fabs(c.latitude) > 0.0001 || fabs(c.longitude) > 0.0001) {
            self.hasLocationFix = YES;
            self.lastLatitude = c.latitude;
            self.lastLongitude = c.longitude;
            self.lastHorizontalAccuracy = hAcc;
            self.lastLocationFixMediaTime = CACurrentMediaTime() - age;
            if (!self.lastLocationObj && hAcc > 0 && hAcc <= 80.0) {
                self.lastLocationObj = loc;
            }
            if (self.oneShotPinPending && age <= 30.0 && hAcc <= 100.0) {
                [self completeOneShotParkingPinSuccess:YES lat:c.latitude lon:c.longitude errorCode:nil];
            }
        }
    }
}

- (void)processLiveLocationObject:(id)loc {
    if (!loc) return;
    typedef struct { double latitude; double longitude; } HBCoord2D;
    SEL coordSel = NSSelectorFromString(@"coordinate");
    SEL speedSel = NSSelectorFromString(@"speed");
    SEL hAccSel = NSSelectorFromString(@"horizontalAccuracy");
    SEL tsSel = NSSelectorFromString(@"timestamp");

    if ([loc respondsToSelector:tsSel]) {
        NSDate *ts = ((id (*)(id, SEL))objc_msgSend)(loc, tsSel);
        if (ts && fabs([ts timeIntervalSinceNow]) > 30.0) {
            return; // Bỏ qua điểm cache cũ do hệ thống gửi kèm ngay khi mới startUpdatingLocation
        }
    }

    double hAcc = 999.0;
    if ([loc respondsToSelector:hAccSel]) {
        hAcc = ((double (*)(id, SEL))objc_msgSend)(loc, hAccSel);
    }

    if ([loc respondsToSelector:coordSel]) {
        HBCoord2D c = ((HBCoord2D (*)(id, SEL))objc_msgSend)(loc, coordSel);
        if (hAcc >= 0 && (fabs(c.latitude) > 0.0001 || fabs(c.longitude) > 0.0001)) {
            self.hasLocationFix = YES;
            self.lastLatitude = c.latitude;
            self.lastLongitude = c.longitude;
            self.lastHorizontalAccuracy = hAcc;
            self.lastLocationFixMediaTime = CACurrentMediaTime();
            self.receivedLiveFixForCurrentCandidate = YES;
            self.allCandidatesDenied = NO;
            if (self.oneShotPinPending) {
                [self completeOneShotParkingPinSuccess:YES lat:c.latitude lon:c.longitude errorCode:nil];
            }
        }
    }

    NSInteger kmh = -1;
    if ([loc respondsToSelector:speedSel]) {
        double spd = ((double (*)(id, SEL))objc_msgSend)(loc, speedSel);
        if (spd >= 0) {
            double rawKmh = spd * 3.6;
            kmh = (rawKmh < 1.5) ? 0 : (NSInteger)llround(MIN(260.0, rawKmh));
        }
    }

    NSTimeInterval dtSinceLast = -1.0;
    if (self.lastLocationObj && [loc respondsToSelector:tsSel] && [self.lastLocationObj respondsToSelector:tsSel]) {
        NSDate *tsNew = ((id (*)(id, SEL))objc_msgSend)(loc, tsSel);
        NSDate *tsOld = ((id (*)(id, SEL))objc_msgSend)(self.lastLocationObj, tsSel);
        if (tsNew && tsOld) {
            dtSinceLast = [tsNew timeIntervalSinceDate:tsOld];
        }
    }

    // Fallback tính tốc độ theo quãng đường / thời gian nếu iOS chưa trả Doppler speed (spd < 0)
    if (kmh < 0 && self.lastLocationObj && hAcc > 0 && hAcc <= 80.0) {
        SEL distSel = NSSelectorFromString(@"distanceFromLocation:");
        if ([loc respondsToSelector:distSel] && dtSinceLast >= 0.4 && dtSinceLast <= 15.0) {
            double dist = ((double (*)(id, SEL, id))objc_msgSend)(loc, distSel, self.lastLocationObj);
            if (dist >= 0 && dist < 1000.0) {
                double calc = (dist / dtSinceLast) * 3.6;
                kmh = (calc < 2.0) ? 0 : (NSInteger)llround(MIN(240.0, calc));
            }
        }
    }

    // Chỉ cập nhật mốc tọa độ trước khi dt >= 0.4s (tránh burst liên tiếp làm mất cửa sổ tính quãng đường/thời gian)
    if (hAcc > 0 && hAcc <= 80.0 && (!self.lastLocationObj || dtSinceLast >= 0.4 || dtSinceLast < 0 || dtSinceLast > 15.0)) {
        self.lastLocationObj = loc;
    }

    if (kmh >= 0) {
        NSInteger outKmh = MAX(0, kmh);
        self.receivedSpeedForCurrentCandidate = YES;
        self.lastSpeedEventMediaTime = CACurrentMediaTime();

        NSUInteger sGen = ++self.stalenessGen;
        if (outKmh > 0) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (!weakSelf || weakSelf.stalenessGen != sGen || !weakSelf.continuousMonitoringActive) return;
                if (weakSelf.speedCallback) weakSelf.speedCallback(0);
            });
        }

        if (self.speedCallback) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.speedCallback) self.speedCallback(outKmh);
            });
        }
    }
}

- (void)locationManager:(id)manager didUpdateLocations:(NSArray *)locations {
    if (manager != self.locationManager || locations.count == 0) return;
    @try {
        if (locations.count >= 2 && !self.lastLocationObj) {
            [self processLiveLocationObject:locations[locations.count - 2]];
        }
        [self processLiveLocationObject:locations.lastObject];
    } @catch (NSException *e) {}
}

- (BOOL)isGoogleMapsInstalled {
    @try {
        Class wsCls = objc_getClass("LSApplicationWorkspace");
        SEL defSel = NSSelectorFromString(@"defaultWorkspace");
        SEL instSel = NSSelectorFromString(@"applicationIsInstalled:");
        if (wsCls && [wsCls respondsToSelector:defSel]) {
            id ws = ((id (*)(id, SEL))objc_msgSend)(wsCls, defSel);
            if (ws && [ws respondsToSelector:instSel]) {
                if (((BOOL (*)(id, SEL, id))objc_msgSend)(ws, instSel, @"com.google.Maps")) return YES;
            }
        }
        Class proxyCls = objc_getClass("LSApplicationProxy");
        SEL forIdSel = NSSelectorFromString(@"applicationProxyForIdentifier:");
        SEL isInstSel = NSSelectorFromString(@"isInstalled");
        if (proxyCls && [proxyCls respondsToSelector:forIdSel]) {
            id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyCls, forIdSel, @"com.google.Maps");
            if (proxy && [proxy respondsToSelector:isInstSel]) {
                if (((BOOL (*)(id, SEL))objc_msgSend)(proxy, isInstSel)) return YES;
            }
        }
    } @catch (NSException *e) {}
    NSURL *probe = [NSURL URLWithString:@"comgooglemaps://"];
    return probe ? [[UIApplication sharedApplication] canOpenURL:probe] : NO;
}

- (void)openParkingDirectionsForLat:(double)lat lon:(double)lon {
    NSURL *googleURL = [NSURL URLWithString:[NSString stringWithFormat:@"comgooglemaps://?daddr=%.6f,%.6f&directionsmode=walking", lat, lon]];
    NSURL *appleURL = [NSURL URLWithString:[NSString stringWithFormat:@"http://maps.apple.com/?daddr=%.6f,%.6f&dirflg=w", lat, lon]];
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIApplication *app = [UIApplication sharedApplication];
            if (googleURL && [self isGoogleMapsInstalled]) {
                [app openURL:googleURL options:@{} completionHandler:^(BOOL success) {
                    if (!success && appleURL) {
                        [app openURL:appleURL options:@{} completionHandler:nil];
                    }
                }];
            } else if (appleURL) {
                [app openURL:appleURL options:@{} completionHandler:nil];
            }
        } @catch (NSException *e) {}
    });
}

- (NSUInteger)availableMemoryMB {
    mach_port_t hostPort = mach_host_self();
    vm_size_t pageSize = 0;
    host_page_size(hostPort, &pageSize);
    vm_statistics64_data_t vmStats;
    mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
    if (host_statistics64(hostPort, HOST_VM_INFO64, (host_info64_t)&vmStats, &count) == KERN_SUCCESS) {
        uint64_t freeBytes = (uint64_t)(vmStats.free_count + vmStats.inactive_count) * (uint64_t)pageSize;
        return (NSUInteger)(freeBytes / (1024ULL * 1024ULL));
    }
    return 512;
}

- (BOOL)isDeviceOverheating {
    NSProcessInfoThermalState st = [NSProcessInfo processInfo].thermalState;
    return (st == NSProcessInfoThermalStateSerious || st == NSProcessInfoThermalStateCritical);
}

- (void)enterDeepSleep {
    if (self.inDeepSleep) return;
    self.inDeepSleep = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.savedBrightness = [UIScreen mainScreen].brightness;
        [UIScreen mainScreen].brightness = 0.01;
    });
}

- (void)exitDeepSleep {
    if (!self.inDeepSleep) return;
    self.inDeepSleep = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.savedBrightness > 0.05) {
            [UIScreen mainScreen].brightness = self.savedBrightness;
        }
    });
}

@end
