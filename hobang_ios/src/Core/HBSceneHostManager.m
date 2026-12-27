#import "HBSceneHostManager.h"
#import "HBPreferences.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

static NSString *const kHBPresenterPrefix = @"com.hobang.presenter.";

static BOOL HBIsSceneValid(id scene) {
    if (!scene) return NO;
    SEL sel = NSSelectorFromString(@"isValid");
    if ([scene respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(scene, sel);
    }
    return YES;
}

static void HBUnblankDisplayServicesIfAvailable(void) {
    static int (*fn)(int) = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        fn = (int (*)(int))dlsym(RTLD_DEFAULT, "BKSDisplayServicesSetScreenBlanked");
    });
    if (fn) {
        fn(0);
    }
}

static BOOL HBIsLegacyFixedBoundsIOS(void) {
    static BOOL isLegacy = NO;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSOperatingSystemVersion ver = [NSProcessInfo processInfo].operatingSystemVersion;
        isLegacy = (ver.majorVersion < 16);
    });
    return isLegacy;
}

static BOOL HBIsModernScenePresentationView(UIView * _Nullable view) {
    if (!view) return NO;
    Class presCls = objc_getClass("_UIScenePresentationView");
    return (presCls != Nil && [view isKindOfClass:presCls]);
}

@interface HBHostedScene ()
@property (nonatomic, copy, nullable) NSString *presenterIdentifier;
@property (nonatomic, strong, nullable) UIView *wrapperView;
@property (nonatomic, assign) CGRect lastVirtualFrame;
@property (nonatomic, assign) UIInterfaceOrientation appliedOrientation;
@property (nonatomic, assign) CGSize lastAlignedContainerSize;
@property (nonatomic, assign) CGSize lastAlignedVirtualSize;
@property (nonatomic, assign) UIInterfaceOrientation lastAlignedOrientation;
@property (nonatomic, assign) BOOL autoLandscapeRequested;
@property (nonatomic, assign) CFTimeInterval autoLandscapeRequestTime;
@property (nonatomic, assign) CFTimeInterval pendingPortraitReturnUntil;
@property (nonatomic, assign) UIInterfaceOrientation lastObservedClientOrientation;
@property (nonatomic, assign) UIInterfaceOrientationMask landscapeRejectedForMask;
@property (nonatomic, assign) BOOL lastAppliedNativeLayout;
@end

@implementation HBHostedScene
@end

@interface HBSceneHostManager ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, HBHostedScene *> *hostedScenes;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *retainedTransactions;
@property (nonatomic, strong, nullable) FBSDisplayConfiguration *carDisplayConfig;
@property (nonatomic, strong, nullable) NSTimer *keepAliveTimer;
@property (nonatomic, assign) NSUInteger presenterSeq;
@property (nonatomic, assign) BOOL scenesPaused;
@property (nonatomic, assign) BOOL isApplyingOwnSettings;
@property (nonatomic, weak, nullable) UIView *keyboardContainerView;
@property (nonatomic, strong, nullable) id<UIScenePresenter> keyboardPresenter;
@property (nonatomic, strong, nullable) UIView *keyboardWrapperView;
@property (nonatomic, strong, nullable) UIView *keyboardHostedView;
@property (nonatomic, weak, nullable) FBScene *keyboardScene;
@property (nonatomic, assign, readwrite) BOOL isKeyboardActive;
@property (nonatomic, assign, readwrite) BOOL isKeyboardManuallyDismissed;
@property (nonatomic, assign) CGSize lastKbContainerSize;
@property (nonatomic, assign) CGSize lastKbSceneSize;
@property (nonatomic, assign) BOOL lastNotifiedKeyboardVisible;
@property (nonatomic, assign) NSUInteger keepAliveTickCount;
@end

@implementation HBSceneHostManager

+ (instancetype)sharedInstance {
    static HBSceneHostManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HBSceneHostManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _hostedScenes = [NSMutableDictionary dictionary];
        _retainedTransactions = [NSMutableDictionary dictionary];
    }
    return self;
}

- (BOOL)isHostingBundleID:(nullable NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    return self.hostedScenes[bundleID] != nil || self.retainedTransactions[bundleID] != nil;
}

- (BOOL)hasAnyHostedScenes {
    return self.hostedScenes.count > 0;
}

- (void)setKeyboardContainerView:(nullable UIView *)containerView {
    if (_keyboardContainerView != containerView) {
        [self cleanupKeyboardPresenter];
    }
    _keyboardContainerView = containerView;
}

- (void)dismissKeyboardOverlay {
    self.isKeyboardManuallyDismissed = YES;
    [self cleanupKeyboardPresenter];
    if (self.lastNotifiedKeyboardVisible) {
        self.lastNotifiedKeyboardVisible = NO;
        if (self.onKeyboardVisibilityChanged) {
            self.onKeyboardVisibilityChanged(NO);
        }
    }
}

- (void)resetKeyboardManualDismiss {
    self.isKeyboardManuallyDismissed = NO;
    [self syncKeyboardOverlayIfNeeded];
}

- (void)updateCarDisplayConfiguration:(nullable FBSDisplayConfiguration *)displayConfig {
    _carDisplayConfig = displayConfig;
}

- (nullable FBSDisplayConfiguration *)mainDisplayConfig {
    @try {
        Class displayMgrClass = objc_getClass("FBDisplayManager");
        if (displayMgrClass && [displayMgrClass respondsToSelector:@selector(sharedInstance)]) {
            FBDisplayManager *mgr = [displayMgrClass sharedInstance];
            if ([mgr respondsToSelector:@selector(mainConfiguration)]) {
                FBSDisplayConfiguration *cfg = [mgr mainConfiguration];
                if (cfg) return cfg;
            }
        }
        UIScreen *mainScreen = [UIScreen mainScreen];
        if ([mainScreen respondsToSelector:@selector(displayConfiguration)]) {
            return [mainScreen displayConfiguration];
        }
    } @catch (NSException *e) {}
    return nil;
}

- (nullable FBScene *)findExistingSceneForBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return nil;
    @try {
        // 1. Ưu tiên kiểm tra qua SBSceneManagerCoordinator -> sceneHandle nếu đang ở SpringBoard
        Class coordCls = objc_getClass("SBSceneManagerCoordinator");
        Class appCtrlCls = objc_getClass("SBApplicationController");
        if (coordCls && appCtrlCls &&
            [coordCls respondsToSelector:NSSelectorFromString(@"mainDisplaySceneManager")] &&
            [appCtrlCls respondsToSelector:NSSelectorFromString(@"sharedInstance")]) {
            id appCtrl = ((id (*)(id, SEL))objc_msgSend)(appCtrlCls, NSSelectorFromString(@"sharedInstance"));
            SEL appSel = NSSelectorFromString(@"applicationWithBundleIdentifier:");
            id sbApp = [appCtrl respondsToSelector:appSel] ? ((id (*)(id, SEL, id))objc_msgSend)(appCtrl, appSel, bundleID) : nil;
            id dsm = ((id (*)(id, SEL))objc_msgSend)(coordCls, NSSelectorFromString(@"mainDisplaySceneManager"));
            SEL idSel = NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:");
            if (sbApp && dsm && [dsm respondsToSelector:idSel]) {
                id sceneId = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(dsm, idSel, sbApp, NO);
                SEL existSel = NSSelectorFromString(@"existingSceneHandleForSceneIdentity:");
                if (sceneId && [dsm respondsToSelector:existSel]) {
                    id handle = ((id (*)(id, SEL, id))objc_msgSend)(dsm, existSel, sceneId);
                    SEL sceneIfSel = NSSelectorFromString(@"sceneIfExists");
                    if (handle && [handle respondsToSelector:sceneIfSel]) {
                        FBScene *sc = ((FBScene *(*)(id, SEL))objc_msgSend)(handle, sceneIfSel);
                        if (HBIsSceneValid(sc)) return sc;
                    }
                }
            }
        }

        // 2. Quét toàn bộ FBSceneManager (hỗ trợ cả iOS 15-18 scenesPassingTest:/enumerateScenesWithBlock: lẫn iOS 13-14 scenes)
        Class sceneMgrClass = objc_getClass("FBSceneManager");
        if (!sceneMgrClass || ![sceneMgrClass respondsToSelector:@selector(sharedInstance)]) return nil;

        FBSceneManager *sceneManager = [sceneMgrClass sharedInstance];
        NSMutableArray<FBScene *> *allScenes = [NSMutableArray array];

        SEL passTestSel = NSSelectorFromString(@"scenesPassingTest:");
        SEL enumSel = NSSelectorFromString(@"enumerateScenesWithBlock:");
        if ([sceneManager respondsToSelector:passTestSel]) {
            NSSet *set = ((NSSet *(*)(id, SEL, BOOL (^)(id)))objc_msgSend)(sceneManager, passTestSel, ^BOOL(id sc) {
                return YES;
            });
            if (set) [allScenes addObjectsFromArray:set.allObjects];
        } else if ([sceneManager respondsToSelector:enumSel]) {
            ((void (*)(id, SEL, void (^)(id, BOOL *)))objc_msgSend)(sceneManager, enumSel, ^(id sc, BOOL *stop) {
                if (sc) [allScenes addObject:sc];
            });
        } else if ([sceneManager respondsToSelector:@selector(scenes)]) {
            NSSet *set = [sceneManager scenes];
            if (set) [allScenes addObjectsFromArray:set.allObjects];
        }

        FBScene *bestMatch = nil;
        for (FBScene *scene in allScenes) {
            if (!HBIsSceneValid(scene)) continue;
            NSString *procBundle = nil;
            if ([scene respondsToSelector:@selector(clientProcess)]) {
                id proc = [scene clientProcess];
                if (proc && [proc respondsToSelector:@selector(bundleIdentifier)]) {
                    procBundle = ((id (*)(id, SEL))objc_msgSend)(proc, @selector(bundleIdentifier));
                }
            }
            if (procBundle.length == 0 && [scene respondsToSelector:NSSelectorFromString(@"clientHandle")]) {
                id ch = ((id (*)(id, SEL))objc_msgSend)(scene, NSSelectorFromString(@"clientHandle"));
                if (ch && [ch respondsToSelector:NSSelectorFromString(@"bundleIdentifier")]) {
                    procBundle = ((id (*)(id, SEL))objc_msgSend)(ch, NSSelectorFromString(@"bundleIdentifier"));
                }
            }
            NSString *sid = [scene respondsToSelector:@selector(identifier)] ? (scene.identifier ?: @"") : @"";
            if ([procBundle isEqualToString:bundleID] || [sid containsString:bundleID]) {
                // Ưu tiên scene chính của ứng dụng (bỏ qua scene phụ của CarPlay / banner / overlay)
                if ([sid containsString:@"CarPlay"] || [sid containsString:@"Banner"]) {
                    if (!bestMatch) bestMatch = scene;
                    continue;
                }
                if ([sid containsString:@"default"] || [sid containsString:@"sceneID:"]) {
                    return scene;
                }
                bestMatch = scene;
            }
        }
        return bestMatch;
    } @catch (NSException *e) {
        NSLog(@"[HoBang] findExistingSceneForBundleID error: %@", e);
    }
    return nil;
}

- (void)triggerSilentSuspendedProcessSpawn:(NSString *)bundleID {
    @try {
        Class sysClass = objc_getClass("FBSSystemService");
        if (sysClass && [sysClass respondsToSelector:@selector(sharedService)]) {
            FBSSystemService *svc = [sysClass sharedService];
            if ([svc respondsToSelector:@selector(openApplication:options:withResult:)]) {
                // LUÔN truyền __ActivateSuspended=@YES để iPhone KHÔNG nhảy mở app lên màn hình điện thoại!
                [svc openApplication:bundleID
                             options:@{ @"__ActivateSuspended": @YES, @"__UnlockDevice": @NO }
                          withResult:nil];
            }
        }
    } @catch (NSException *e) {}
}

- (void)triggerSpringBoardBackgroundLaunch:(NSString *)bundleID targetFrame:(CGRect)targetFrame scale:(CGFloat)scale {
    // Cách 1 (Chuẩn SpringBoard iOS 13-18 — AN TOÀN TUYỆT ĐỐI, KHÔNG bao giờ crash -[SBSceneManager _addScene:]!):
    // Luôn tạo SBDeviceApplicationSceneHandle thông qua SBMainDisplaySceneManager trước khi chạy transaction,
    // đảm bảo khớp 100% specification & displayIdentity của SpringBoard và KHÔNG bật app lên màn hình iPhone!
    @try {
        Class appCtrlCls = objc_getClass("SBApplicationController");
        Class coordCls = objc_getClass("SBSceneManagerCoordinator");
        Class reqCls = objc_getClass("SBApplicationSceneHandleRequest");
        Class entCls = objc_getClass("SBDeviceApplicationSceneEntity");
        Class avcCls = objc_getClass("SBAppViewController");

        if (appCtrlCls && coordCls && reqCls && entCls && avcCls) {
            id appCtrl = ((id (*)(id, SEL))objc_msgSend)(appCtrlCls, NSSelectorFromString(@"sharedInstance"));
            id sbApp = [appCtrl respondsToSelector:NSSelectorFromString(@"applicationWithBundleIdentifier:")]
                ? ((id (*)(id, SEL, id))objc_msgSend)(appCtrl, NSSelectorFromString(@"applicationWithBundleIdentifier:"), bundleID)
                : nil;
            id dsm = [coordCls respondsToSelector:NSSelectorFromString(@"mainDisplaySceneManager")]
                ? ((id (*)(id, SEL))objc_msgSend)(coordCls, NSSelectorFromString(@"mainDisplaySceneManager"))
                : nil;

            if (sbApp && dsm) {
                id mainIdentity = [dsm respondsToSelector:NSSelectorFromString(@"displayIdentity")]
                    ? ((id (*)(id, SEL))objc_msgSend)(dsm, NSSelectorFromString(@"displayIdentity"))
                    : nil;
                id sceneIdentity = [dsm respondsToSelector:NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:")]
                    ? ((id (*)(id, SEL, id, BOOL))objc_msgSend)(dsm, NSSelectorFromString(@"_sceneIdentityForApplication:createPrimaryIfRequired:"), sbApp, YES)
                    : nil;

                if (mainIdentity && sceneIdentity) {
                    id req = ((id (*)(id, SEL, id, id, id))objc_msgSend)(
                        reqCls,
                        NSSelectorFromString(@"defaultRequestForApplication:sceneIdentity:displayIdentity:"),
                        sbApp, sceneIdentity, mainIdentity
                    );
                    id handle = req ? ((id (*)(id, SEL, id))objc_msgSend)(dsm, NSSelectorFromString(@"fetchOrCreateApplicationSceneHandleForRequest:"), req) : nil;
                    if (handle && [handle respondsToSelector:NSSelectorFromString(@"sceneIfExists")]) {
                        id existingSc = ((id (*)(id, SEL))objc_msgSend)(handle, NSSelectorFromString(@"sceneIfExists"));
                        if (existingSc && HBIsSceneValid(existingSc)) return;
                    }
                    id entity = handle ? ((id (*)(id, SEL, id))objc_msgSend)([entCls alloc], NSSelectorFromString(@"initWithApplicationSceneHandle:"), handle) : nil;
                    id avc = entity ? ((id (*)(id, SEL, id, id))objc_msgSend)([avcCls alloc], NSSelectorFromString(@"initWithIdentifier:andApplicationSceneEntity:"), bundleID, entity) : nil;
                    SEL txSel = NSSelectorFromString(@"_createSceneUpdateTransactionForApplicationSceneEntity:deliveringActions:");
                    if (avc && [avc respondsToSelector:txSel]) {
                        id tx = ((id (*)(id, SEL, id, BOOL))objc_msgSend)(avc, txSel, entity, NO);
                        if (tx && [tx respondsToSelector:NSSelectorFromString(@"begin")]) {
                            self.retainedTransactions[bundleID] = tx;
                            __weak typeof(self) weakSelf = self;
                            if ([tx respondsToSelector:NSSelectorFromString(@"setCompletionBlock:")]) {
                                ((void (*)(id, SEL, id))objc_msgSend)(tx, NSSelectorFromString(@"setCompletionBlock:"), ^(BOOL didComplete) {
                                    dispatch_async(dispatch_get_main_queue(), ^{
                                        [weakSelf.retainedTransactions removeObjectForKey:bundleID];
                                    });
                                });
                            }
                            ((void (*)(id, SEL))objc_msgSend)(tx, NSSelectorFromString(@"begin"));
                            return;
                        }
                    }
                }
            }
        }
    } @catch (NSException *e) {
        NSLog(@"[HoBang] SBAppViewController launch tx error: %@", e);
    }

    // Cách 2 (Luôn chạy ngầm tuyệt đối & an toàn 100%): kích tiến trình ở chế độ suspended, KHÔNG mở app lên màn hình iPhone!
    [self triggerSilentSuspendedProcessSpawn:bundleID];
}

- (void)pollForScene:(NSString *)bundleID
            attempts:(NSInteger)remaining
              inView:(UIView *)containerView
               frame:(CGRect)targetFrame
               scale:(CGFloat)scale
          fallbackSent:(BOOL)fallbackSent
          completion:(void (^_Nullable)(BOOL success))completion {
    FBScene *scene = [self findExistingSceneForBundleID:bundleID];
    if (scene) {
        BOOL attached = [self attachScene:scene bundleID:bundleID inView:containerView frame:targetFrame scale:scale];
        if (completion) completion(attached);
        return;
    }

    if (remaining <= 0) {
        if (completion) completion(NO);
        return;
    }

    // Nếu sau ~1.0s vẫn chưa thấy scene -> kích tiến trình ngầm (__ActivateSuspended=@YES) rồi gọi lại SBAppViewController an toàn
    BOOL sentNow = fallbackSent;
    if (!fallbackSent && remaining == 10) {
        sentNow = YES;
        [self triggerSilentSuspendedProcessSpawn:bundleID];
        __weak typeof(self) weakSelf2 = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (![weakSelf2 findExistingSceneForBundleID:bundleID]) {
                [weakSelf2 triggerSpringBoardBackgroundLaunch:bundleID targetFrame:targetFrame scale:scale];
            }
        });
    }

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf pollForScene:bundleID
                      attempts:remaining - 1
                        inView:containerView
                         frame:targetFrame
                         scale:scale
                  fallbackSent:sentNow
                    completion:completion];
    });
}

- (BOOL)usesFixedNativeBoundsForScene:(nullable FBScene *)scene {
    // Tùy chọn trong Cài đặt ("Giữ bố cục gốc iPhone"):
    // - Bật (YES): giữ bố cục gốc màn hình iPhone rồi alignHostedRecord: dùng CGAffineTransformMakeScale(sx, sy) co/giãn khít 100% ô chia.
    // - Tắt (NO): gửi virtualFrame khớp 100% tỉ lệ ô chia để app tự dàn trang lại thật theo kích thước ô, chữ/icon vừa vặn 1:1 không bị giãn méo.
    (void)scene;
    return [HBPreferences sharedInstance].keepNativeAppLayout;
}

- (CGSize)nativeMainScreenPortraitSize {
    FBSDisplayConfiguration *cfg = [self mainDisplayConfig];
    CGRect b = (cfg && cfg.bounds.size.width > 100.0 && cfg.bounds.size.height > 100.0)
        ? cfg.bounds : [UIScreen mainScreen].bounds;
    CGFloat shortSide = MIN(b.size.width, b.size.height);
    CGFloat longSide = MAX(b.size.width, b.size.height);
    if (shortSide < 100.0 || longSide < 100.0) {
        shortSide = 375.0;
        longSide = 667.0;
    }
    return CGSizeMake(floor(shortSide), floor(longSide));
}

- (CGRect)virtualFrameForContainerSize:(CGSize)size
                             userScale:(CGFloat)userScale
                           orientation:(UIInterfaceOrientation)orient
                                 scene:(nullable FBScene *)scene {
    BOOL isLand = UIInterfaceOrientationIsLandscape(orient);
    if ([self usesFixedNativeBoundsForScene:scene]) {
        CGSize nat = [self nativeMainScreenPortraitSize];
        return isLand
            ? CGRectMake(0, 0, nat.height, nat.width)
            : CGRectMake(0, 0, nat.width, nat.height);
    }
    return [self virtualFrameForContainerSize:size userScale:userScale orientation:orient];
}

- (CGRect)virtualFrameForContainerSize:(CGSize)size userScale:(CGFloat)userScale orientation:(UIInterfaceOrientation)orient {
    CGFloat cw = MAX(100.0, size.width);
    CGFloat ch = MAX(100.0, size.height);
    CGFloat u = MIN(1.25, MAX(0.65, userScale));
    BOOL isLand = UIInterfaceOrientationIsLandscape(orient);

    CGFloat minVW, minVH;
    if (isLand) {
        minVW = 640.0;
        minVH = 360.0;
    } else {
        BOOL paneIsWide = (cw >= ch);
        minVW = paneIsWide ? 560.0 : 375.0;
        minVH = paneIsWide ? 420.0 : 600.0;
    }

    // Luôn giữ chuẩn 100% tỉ lệ của ô chia màn hình (vw/vh == cw/ch) để ứng dụng bung full kín ô chia,
    // không cắt hẹp chiều ngang trên màn siêu rộng (Kia Sonet, Mazda...) hay chừa viền đen hai bên!
    CGFloat fitLimit = MIN(1.0, MIN(cw / minVW, ch / minVH));
    CGFloat effScale = MAX(0.28, MIN(1.0, fitLimit * u));
    CGFloat vw = MAX(120.0, round(cw / effScale));
    CGFloat vh = MAX(120.0, round(ch / effScale));

    // Giới hạn trần texture GPU đồng dạng (giữ nguyên tỉ lệ vw/vh) cho các ô siêu dẹt/siêu hẹp
    CGFloat maxDim = MAX(vw, vh);
    if (maxDim > 1800.0) {
        CGFloat shrink = 1800.0 / maxDim;
        vw = MAX(120.0, round(vw * shrink));
        vh = MAX(120.0, round(vh * shrink));
    }

    // Trên iOS 13–15, UIWindow hệ thống bị giới hạn tối đa bằng kích thước vật lý màn hình iPhone
    // (vd 375x667 Portrait hoặc 667x375 Landscape). Nếu virtualFrame vượt quá ngưỡng này (vd >= 560pt Portrait)
    // khi tắt keepNativeAppLayout, phần tràn bên phải sẽ bị vệt đen (~33%).
    // Do đó trên iOS < 16, thu gọn đồng dạng (vw, vh) lọt vào trần phần cứng (maxW, maxH) mà vẫn giữ nguyên 100% tỉ lệ ô chia.
    if (HBIsLegacyFixedBoundsIOS()) {
        CGSize nat = [self nativeMainScreenPortraitSize];
        CGFloat maxW = isLand ? nat.height : nat.width;
        CGFloat maxH = isLand ? nat.width : nat.height;
        if (vw > maxW || vh > maxH) {
            CGFloat capScale = MIN(maxW / vw, maxH / vh);
            vw = MAX(120.0, floor(vw * capScale));
            vh = MAX(120.0, floor(vh * capScale));
        }
    }
    return CGRectMake(0, 0, vw, vh);
}

- (CGFloat)effectiveScaleForContainerSize:(CGSize)size userScale:(CGFloat)userScale {
    CGFloat cw = MAX(120.0, size.width);
    CGFloat ch = MAX(120.0, size.height);
    CGFloat minVW = (cw >= ch) ? 560.0 : 375.0;
    CGFloat minVH = (cw >= ch) ? 420.0 : 600.0;
    CGFloat autoFit = MIN(1.0, MIN(cw / minVW, ch / minVH));
    CGFloat u = MIN(1.25, MAX(0.65, userScale));
    return MAX(0.30, MIN(1.0, autoFit * u));
}

- (UIInterfaceOrientation)desiredOrientationForScene:(FBScene *)scene
                                              record:(nullable HBHostedScene *)rec
                                       containerSize:(CGSize)containerSize {
    if (!scene) return UIInterfaceOrientationPortrait;
    UIInterfaceOrientation clientOrient = UIInterfaceOrientationPortrait;
    UIInterfaceOrientationMask supportedMask = 0;
    BOOL changesDisabled = NO;
    @try {
        id cs = [scene respondsToSelector:NSSelectorFromString(@"clientSettings")]
            ? ((id (*)(id, SEL))objc_msgSend)(scene, NSSelectorFromString(@"clientSettings"))
            : nil;
        if (cs) {
            SEL effSel = NSSelectorFromString(@"sb_effectiveInterfaceOrientation");
            if ([cs respondsToSelector:effSel]) {
                UIInterfaceOrientation eo = ((UIInterfaceOrientation (*)(id, SEL))objc_msgSend)(cs, effSel);
                if (eo >= UIInterfaceOrientationPortrait && eo <= UIInterfaceOrientationLandscapeRight) {
                    clientOrient = eo;
                }
            }
            if ([cs respondsToSelector:@selector(interfaceOrientation)]) {
                UIInterfaceOrientation co = ((UIInterfaceOrientation (*)(id, SEL))objc_msgSend)(cs, @selector(interfaceOrientation));
                if (co >= UIInterfaceOrientationPortrait && co <= UIInterfaceOrientationLandscapeRight) {
                    clientOrient = co;
                }
            }
            SEL supSel = NSSelectorFromString(@"supportedInterfaceOrientations");
            if ([cs respondsToSelector:supSel]) {
                supportedMask = ((UIInterfaceOrientationMask (*)(id, SEL))objc_msgSend)(cs, supSel);
            }
            SEL disSel = NSSelectorFromString(@"interfaceOrientationChangesDisabled");
            if ([cs respondsToSelector:disSel]) {
                changesDisabled = ((BOOL (*)(id, SEL))objc_msgSend)(cs, disSel);
            }
        }
    } @catch (NSException *e) {}

    BOOL fixedBoundsMode = [self usesFixedNativeBoundsForScene:scene];
    BOOL smartAutoRotate = (fixedBoundsMode || HBIsLegacyFixedBoundsIOS());
    BOOL paneIsWide = (containerSize.width >= containerSize.height * 1.04 && containerSize.width >= 240.0);
    BOOL paneIsNarrow = (containerSize.width > 10.0 && containerSize.width < containerSize.height * 0.94);
    CFTimeInterval now = CACurrentMediaTime();
    UIInterfaceOrientation prevClientOrient = rec ? rec.lastObservedClientOrientation : 0;
    if (rec) {
        rec.lastObservedClientOrientation = clientOrient;
    }

    if (UIInterfaceOrientationIsLandscape(clientOrient)) {
        // Nếu ô vừa kéo thu hẹp về dạng dọc sau khi ta tự xoay ngang app trên iOS 13–15 -> xoay app lại dọc cho khít ô hẹp!
        // Giữ cửa sổ chống bật lại (pendingPortraitReturnUntil) trong lúc app đang hoàn tất animation xoay dọc.
        BOOL awaitingPortraitReturn = (rec && (rec.autoLandscapeRequested || now < rec.pendingPortraitReturnUntil));
        if (smartAutoRotate && awaitingPortraitReturn && paneIsNarrow &&
            !changesDisabled && (supportedMask == 0 || (supportedMask & UIInterfaceOrientationMaskPortrait) != 0)) {
            rec.autoLandscapeRequested = NO;
            if (now >= rec.pendingPortraitReturnUntil) {
                rec.pendingPortraitReturnUntil = now + 1.8;
            }
            return UIInterfaceOrientationPortrait;
        }
        if (rec) {
            rec.landscapeRejectedForMask = 0;
            rec.pendingPortraitReturnUntil = 0;
        }
        return clientOrient;
    }

    // App đã ở Portrait: nếu trước đó app đang ở Landscape trên ô không hẹp và ta KHÔNG yêu cầu trả về dọc,
    // nghĩa là người dùng/app chủ động thoát toàn màn hình (vd: bấm nút thoát Fullscreen YouTube) -> tôn trọng, không ép xoay ngang lại!
    if (rec) {
        BOOL wasAwaitingReturn = (now < rec.pendingPortraitReturnUntil);
        rec.pendingPortraitReturnUntil = 0;
        if (smartAutoRotate && !paneIsNarrow && !wasAwaitingReturn &&
            UIInterfaceOrientationIsLandscape(prevClientOrient) && supportedMask != 0) {
            rec.landscapeRejectedForMask = supportedMask;
            rec.autoLandscapeRequested = NO;
        }
    }

    // Trên iOS 13–15 (hoặc app classic): khi ô chia nằm ngang rộng, chỉ xoay ngang nếu màn hình hiện tại của app
    // thực sự khai báo hỗ trợ Landscape qua clientSettings.supportedInterfaceOrientations.
    // Có cơ chế watchdog 1.2s: nếu app từ chối xoay thì lập tức trả về Portrait để KHÔNG BAO GIỜ bị xoay nghiêng 90°!
    if (smartAutoRotate && paneIsWide && !changesDisabled && supportedMask != 0) {
        BOOL supportsLandRight = (supportedMask & UIInterfaceOrientationMaskLandscapeRight) != 0;
        BOOL supportsLandLeft = (supportedMask & UIInterfaceOrientationMaskLandscapeLeft) != 0;
        if (supportsLandRight || supportsLandLeft) {
            if (rec) {
                if (rec.landscapeRejectedForMask == supportedMask) {
                    return UIInterfaceOrientationPortrait;
                }
                if (rec.landscapeRejectedForMask != 0 && rec.landscapeRejectedForMask != supportedMask) {
                    rec.landscapeRejectedForMask = 0;
                }
                if (!rec.autoLandscapeRequested) {
                    rec.autoLandscapeRequested = YES;
                    rec.autoLandscapeRequestTime = now;
                } else if ((now - rec.autoLandscapeRequestTime) > 1.2) {
                    // Sau 1.2s clientSettings vẫn ở Portrait -> app từ chối xoay ngang ở màn hình này -> khóa dọc an toàn!
                    rec.landscapeRejectedForMask = supportedMask;
                    rec.autoLandscapeRequested = NO;
                    return UIInterfaceOrientationPortrait;
                }
            }
            return supportsLandRight ? UIInterfaceOrientationLandscapeRight : UIInterfaceOrientationLandscapeLeft;
        }
    }

    if (rec) {
        rec.autoLandscapeRequested = NO;
    }
    return UIInterfaceOrientationPortrait;
}

- (UIInterfaceOrientation)desiredOrientationForScene:(FBScene *)scene {
    return [self desiredOrientationForScene:scene record:nil containerSize:CGSizeZero];
}

- (void)startKeepAliveTimerIfNeeded {
    // Theo dõi siêu nhẹ (0.60s trên máy RAM yếu LITE / 0.35s máy thường) để giữ đa nhiệm 2-4 ô & phản hồi xoay ngang YouTube
    if (self.keepAliveTimer || self.scenesPaused || self.hostedScenes.count == 0) return;
    NSTimeInterval interval = [HBPreferences sharedInstance].isLowRAMOptimizationActive ? 0.60 : 0.35;
    __weak typeof(self) weakSelf = self;
    self.keepAliveTimer = [NSTimer scheduledTimerWithTimeInterval:interval repeats:YES block:^(NSTimer *timer) {
        [weakSelf enforceAllHostedScenesForegroundAndAligned];
    }];
}

- (void)stopKeepAliveTimerIfIdle {
    if ((self.scenesPaused || self.hostedScenes.count == 0) && self.keepAliveTimer) {
        [self.keepAliveTimer invalidate];
        self.keepAliveTimer = nil;
    }
}

- (void)setAllScenesPaused:(BOOL)paused {
    if (self.scenesPaused == paused) return;
    self.scenesPaused = paused;
    if (paused) {
        [self stopKeepAliveTimerIfIdle];
        FBSDisplayConfiguration *mainCfg = [self mainDisplayConfig];
        CGSize nat = [self nativeMainScreenPortraitSize];
        CGRect natBounds = CGRectMake(0, 0, nat.width, nat.height);
        for (HBHostedScene *rec in [self.hostedScenes.allValues copy]) {
            if (!rec.scene) continue;
            [self applySceneSettings:rec.scene frame:natBounds orientation:UIInterfaceOrientationPortrait displayConfig:mainCfg foreground:NO];
        }
    } else {
        [self enforceAllHostedScenesForegroundAndAligned];
        [self startKeepAliveTimerIfNeeded];
    }
}

- (void)cleanupKeyboardPresenter {
    if (self.keyboardPresenter) {
        @try {
            if ([self.keyboardPresenter respondsToSelector:@selector(deactivate)]) [self.keyboardPresenter deactivate];
            if ([self.keyboardPresenter respondsToSelector:@selector(invalidate)]) [self.keyboardPresenter invalidate];
        } @catch (NSException *e) {}
        self.keyboardPresenter = nil;
    }
    [self.keyboardHostedView removeFromSuperview];
    self.keyboardHostedView = nil;
    [self.keyboardWrapperView removeFromSuperview];
    self.keyboardWrapperView = nil;
    self.keyboardScene = nil;
    self.lastKbContainerSize = CGSizeZero;
    self.lastKbSceneSize = CGSizeZero;
}

- (nullable FBScene *)findActiveInputUIScene {
    if (self.keyboardScene && HBIsSceneValid(self.keyboardScene)) {
        return self.keyboardScene;
    }
    @try {
        Class sceneMgrClass = objc_getClass("FBSceneManager");
        if (!sceneMgrClass || ![sceneMgrClass respondsToSelector:@selector(sharedInstance)]) return nil;
        FBSceneManager *sceneManager = [sceneMgrClass sharedInstance];
        NSMutableArray<FBScene *> *allScenes = [NSMutableArray array];

        SEL passTestSel = NSSelectorFromString(@"scenesPassingTest:");
        SEL enumSel = NSSelectorFromString(@"enumerateScenesWithBlock:");
        if ([sceneManager respondsToSelector:passTestSel]) {
            NSSet *set = ((NSSet *(*)(id, SEL, BOOL (^)(id)))objc_msgSend)(sceneManager, passTestSel, ^BOOL(id sc) { return YES; });
            if (set) [allScenes addObjectsFromArray:set.allObjects];
        } else if ([sceneManager respondsToSelector:enumSel]) {
            ((void (*)(id, SEL, void (^)(id, BOOL *)))objc_msgSend)(sceneManager, enumSel, ^(id sc, BOOL *stop) {
                if (sc) [allScenes addObject:sc];
            });
        } else if ([sceneManager respondsToSelector:@selector(scenes)]) {
            NSSet *set = [sceneManager scenes];
            if (set) [allScenes addObjectsFromArray:set.allObjects];
        }

        for (FBScene *scene in allScenes) {
            if (!HBIsSceneValid(scene)) continue;
            NSString *sid = [scene respondsToSelector:@selector(identifier)] ? (scene.identifier ?: @"") : @"";
            NSString *bid = nil;
            if ([scene respondsToSelector:@selector(clientProcess)]) {
                id proc = [scene clientProcess];
                if (proc && [proc respondsToSelector:@selector(bundleIdentifier)]) {
                    bid = ((id (*)(id, SEL))objc_msgSend)(proc, @selector(bundleIdentifier));
                }
            }
            if ([bid isEqualToString:@"com.apple.InputUI"] || [sid containsString:@"InputUI"]) {
                return scene;
            }
        }
    } @catch (NSException *e) {}
    return nil;
}

- (void)syncKeyboardOverlayIfNeeded {
    UIView *kbContainer = self.keyboardContainerView;
    if (!kbContainer || self.scenesPaused || self.hostedScenes.count == 0) {
        self.isKeyboardActive = NO;
        self.isKeyboardManuallyDismissed = NO;
        if (self.keyboardHostedView) {
            [self cleanupKeyboardPresenter];
        }
        if (self.lastNotifiedKeyboardVisible) {
            self.lastNotifiedKeyboardVisible = NO;
            if (self.onKeyboardVisibilityChanged) self.onKeyboardVisibilityChanged(NO);
        }
        return;
    }

    // Khi bàn phím chưa mở, giảm tần suất quét toàn bộ FBSceneManager xuống 1/2 tick để tiết kiệm CPU cho máy cấu hình thấp
    if (!self.keyboardScene && !self.keyboardHostedView && !self.isKeyboardActive && (self.keepAliveTickCount % 2 != 0)) {
        return;
    }

    FBScene *inputScene = [self findActiveInputUIScene];
    BOOL isActive = NO;
    if (inputScene) {
        FBSSceneSettings *st = inputScene.settings;
        BOOL fg = (st && st.isForeground && !st.isBackgrounded);
        NSUInteger layerCount = 0;
        if ([inputScene respondsToSelector:NSSelectorFromString(@"layerManager")]) {
            id lm = ((id (*)(id, SEL))objc_msgSend)(inputScene, NSSelectorFromString(@"layerManager"));
            if (lm && [lm respondsToSelector:NSSelectorFromString(@"layers")]) {
                id layers = ((id (*)(id, SEL))objc_msgSend)(lm, NSSelectorFromString(@"layers"));
                if ([layers respondsToSelector:@selector(count)]) {
                    layerCount = ((NSUInteger (*)(id, SEL))objc_msgSend)(layers, @selector(count));
                }
            }
        }
        isActive = (fg && layerCount > 0);
    }
    self.isKeyboardActive = isActive;

    if (!isActive || self.isKeyboardManuallyDismissed) {
        if (!isActive) self.isKeyboardManuallyDismissed = NO;
        if (self.keyboardHostedView) [self cleanupKeyboardPresenter];
        if (self.lastNotifiedKeyboardVisible) {
            self.lastNotifiedKeyboardVisible = NO;
            if (self.onKeyboardVisibilityChanged) self.onKeyboardVisibilityChanged(NO);
        }
        return;
    }

    if (self.keyboardScene != inputScene || !self.keyboardHostedView) {
        [self cleanupKeyboardPresenter];
        if ([inputScene respondsToSelector:@selector(uiPresentationManager)]) {
            @try {
                UIScenePresentationManager *pm = [inputScene uiPresentationManager];
                self.presenterSeq += 1;
                NSString *reqID = [NSString stringWithFormat:@"%@InputUI.%lu", kHBPresenterPrefix, (unsigned long)self.presenterSeq];
                id<UIScenePresenter> p = [pm respondsToSelector:@selector(createPresenterWithIdentifier:priority:)]
                    ? [pm createPresenterWithIdentifier:reqID priority:120]
                    : [pm createPresenterWithIdentifier:reqID];
                if (p) {
                    if ([p respondsToSelector:@selector(modifyPresentationContext:)]) {
                        [p modifyPresentationContext:^(UIMutableScenePresentationContext *ctx) {
                            if ([ctx respondsToSelector:@selector(setAppearanceStyle:)]) ctx.appearanceStyle = 2;
                            SEL layerTypesSel = NSSelectorFromString(@"setPresentedLayerTypes:");
                            if ([ctx respondsToSelector:layerTypesSel]) {
                                ((void (*)(id, SEL, NSUInteger))objc_msgSend)(ctx, layerTypesSel, NSUIntegerMax);
                            }
                            if ([ctx respondsToSelector:@selector(setClippingDisabled:)]) ctx.clippingDisabled = NO;
                            if ([ctx respondsToSelector:@selector(setBackgroundColorWhileHosting:)]) ctx.backgroundColorWhileHosting = [UIColor clearColor];
                        }];
                    }
                    [p activate];
                    UIView *pv = p.presentationView;
                    if (pv) {
                        UIView *kbWrap = [[UIView alloc] initWithFrame:CGRectZero];
                        kbWrap.backgroundColor = [UIColor clearColor];
                        kbWrap.clipsToBounds = YES;
                        kbWrap.userInteractionEnabled = YES;
                        pv.userInteractionEnabled = YES;
                        [kbWrap addSubview:pv];
                        [kbContainer addSubview:kbWrap];
                        self.keyboardPresenter = p;
                        self.keyboardWrapperView = kbWrap;
                        self.keyboardHostedView = pv;
                        self.keyboardScene = inputScene;
                        self.lastKbContainerSize = CGSizeZero;
                        self.lastKbSceneSize = CGSizeZero;
                    }
                }
            } @catch (NSException *e) {}
        }
    }

    if (self.keyboardWrapperView && self.keyboardHostedView && inputScene.settings) {
        CGSize kbBox = kbContainer.bounds.size;
        CGSize rawSz = inputScene.settings.frame.size;
        UIInterfaceOrientation kbOrient = inputScene.settings.interfaceOrientation;
        CGSize sceneSz = UIInterfaceOrientationIsLandscape(kbOrient)
            ? CGSizeMake(rawSz.height, rawSz.width) : rawSz;
        BOOL sizeChanged = fabs(self.lastKbContainerSize.width - kbBox.width) > 1.0 ||
            fabs(self.lastKbContainerSize.height - kbBox.height) > 1.0 ||
            fabs(self.lastKbSceneSize.width - sceneSz.width) > 1.0 ||
            fabs(self.lastKbSceneSize.height - sceneSz.height) > 1.0;
        if (sizeChanged && sceneSz.width > 50.0 && sceneSz.height > 50.0 && kbBox.width > 50.0 && kbBox.height > 50.0) {
            // Bọc presentationView bàn phím trong keyboardWrapperView để _UIScenePresentationView._updateFrameAndTransform
            // không bao giờ xóa transform scale/center khi bàn phím đổi trạng thái!
            CGFloat estKbH = (sceneSz.width > sceneSz.height) ? (sceneSz.height * 0.56) : (sceneSz.height * 0.38);
            CGFloat scW = kbBox.width / sceneSz.width;
            CGFloat scH = kbBox.height / MAX(200.0, estKbH);
            CGFloat sc = MIN(scW, scH);
            UIView *wrap = self.keyboardWrapperView;
            wrap.transform = CGAffineTransformIdentity;
            wrap.layer.anchorPoint = CGPointMake(0.5, 0.5);
            wrap.bounds = CGRectMake(0, 0, sceneSz.width, sceneSz.height);
            CGFloat scaledH = sceneSz.height * sc;
            wrap.center = CGPointMake(kbBox.width * 0.5, kbBox.height - scaledH * 0.5);
            wrap.transform = CGAffineTransformMakeScale(sc, sc);
            if (!HBIsModernScenePresentationView(self.keyboardHostedView)) {
                self.keyboardHostedView.frame = wrap.bounds;
            }
            self.lastKbContainerSize = kbBox;
            self.lastKbSceneSize = sceneSz;
        }
        if (!self.lastNotifiedKeyboardVisible) {
            self.lastNotifiedKeyboardVisible = YES;
            if (self.onKeyboardVisibilityChanged) self.onKeyboardVisibilityChanged(YES);
        }
    }
}

- (void)enforceAllHostedScenesForegroundAndAligned {
    if (self.scenesPaused || self.hostedScenes.count == 0) {
        [self stopKeepAliveTimerIfIdle];
        return;
    }
    self.keepAliveTickCount += 1;
    HBUnblankDisplayServicesIfAvailable();
    FBSDisplayConfiguration *mainCfg = [self mainDisplayConfig];
    for (HBHostedScene *rec in [self.hostedScenes.allValues copy]) {
        if (!rec.scene) continue;
        if (!HBIsSceneValid(rec.scene)) {
            [self detachAppWithBundleID:rec.bundleIdentifier suspendProcess:NO];
            continue;
        }
        @try {
            FBSSceneSettings *cur = rec.scene.settings;
            UIView *layoutContainer = rec.wrapperView ? rec.wrapperView.superview : rec.hostedView.superview;
            CGSize containerSz = (layoutContainer && layoutContainer.bounds.size.width > 10.0 && layoutContainer.bounds.size.height > 10.0)
                ? layoutContainer.bounds.size
                : rec.lastAppliedFrame.size;

            BOOL curNative = [self usesFixedNativeBoundsForScene:rec.scene];
            BOOL modeChanged = (rec.lastAppliedNativeLayout != curNative);
            if (modeChanged) {
                rec.lastAppliedNativeLayout = curNative;
                rec.autoLandscapeRequested = NO;
                rec.landscapeRejectedForMask = 0;
                rec.pendingPortraitReturnUntil = 0;
            }

            UIInterfaceOrientation desiredOrient = [self desiredOrientationForScene:rec.scene record:rec containerSize:containerSz];
            BOOL nowLandscape = UIInterfaceOrientationIsLandscape(desiredOrient);

            CGRect targetVF = [self virtualFrameForContainerSize:containerSz userScale:rec.lastAppliedScale orientation:desiredOrient scene:rec.scene];
            if (targetVF.size.width < 100.0 || targetVF.size.height < 100.0) targetVF = rec.lastVirtualFrame;

            CGFloat expW = nowLandscape ? targetVF.size.height : targetVF.size.width;
            CGFloat expH = nowLandscape ? targetVF.size.width : targetVF.size.height;

            BOOL needsUpdate = modeChanged;
            if (!cur.isForeground || cur.isBackgrounded) needsUpdate = YES;
            if (cur.interfaceOrientation != desiredOrient) needsUpdate = YES;
            if (fabs(cur.frame.origin.x) > 1.0 || fabs(cur.frame.origin.y) > 1.0 ||
                fabs(cur.frame.size.width - expW) > 4.0 || fabs(cur.frame.size.height - expH) > 4.0) {
                needsUpdate = YES;
            }
            if (needsUpdate) {
                rec.lastVirtualFrame = targetVF;
                rec.appliedOrientation = desiredOrient;
                [self applySceneSettings:rec.scene frame:targetVF orientation:desiredOrient displayConfig:mainCfg foreground:YES];
            }
            if (rec.wrapperView && layoutContainer) {
                if (rec.hostedView && rec.hostedView.superview != rec.wrapperView) {
                    [rec.wrapperView addSubview:rec.hostedView];
                }
                CGSize effSceneSz = [self effectivePresentedSizeForRecord:rec fallbackVirtualFrame:targetVF orientation:desiredOrient];
                BOOL alignChanged = modeChanged ||
                    fabs(rec.lastAlignedContainerSize.width - containerSz.width) > 1.0 ||
                    fabs(rec.lastAlignedContainerSize.height - containerSz.height) > 1.0 ||
                    fabs(rec.lastAlignedVirtualSize.width - effSceneSz.width) > 1.0 ||
                    fabs(rec.lastAlignedVirtualSize.height - effSceneSz.height) > 1.0 ||
                    rec.lastAlignedOrientation != desiredOrient;
                if (alignChanged) {
                    [self alignHostedRecord:rec virtualFrame:CGRectMake(0, 0, effSceneSz.width, effSceneSz.height) orientation:desiredOrient containerSize:containerSz];
                    rec.lastAlignedContainerSize = containerSz;
                    rec.lastAlignedVirtualSize = effSceneSz;
                    rec.lastAlignedOrientation = desiredOrient;
                }
            }
        } @catch (NSException *e) {}
    }
    [self syncKeyboardOverlayIfNeeded];
}

- (CGSize)effectivePresentedSizeForRecord:(HBHostedScene *)rec
                     fallbackVirtualFrame:(CGRect)vf
                              orientation:(UIInterfaceOrientation)orientation {
    if (rec && rec.scene && rec.scene.settings) {
        CGRect sf = rec.scene.settings.frame;
        if (sf.size.width > 50.0 && sf.size.height > 50.0) {
            UIInterfaceOrientation so = rec.scene.settings.interfaceOrientation;
            if (so < UIInterfaceOrientationPortrait || so > UIInterfaceOrientationLandscapeRight) {
                so = orientation;
            }
            return UIInterfaceOrientationIsLandscape(so)
                ? CGSizeMake(sf.size.height, sf.size.width)
                : sf.size;
        }
    }
    return vf.size;
}

- (void)alignHostedRecord:(HBHostedScene *)rec
             virtualFrame:(CGRect)vf
              orientation:(UIInterfaceOrientation)orientation
            containerSize:(CGSize)cSize {
    UIView *targetView = rec.wrapperView ?: rec.hostedView;
    if (!targetView || cSize.width < 10.0 || cSize.height < 10.0 || vf.size.width < 10.0 || vf.size.height < 10.0) return;
    // Đặt transform trên wrapperView (KHÔNG đặt trực tiếp lên _UIScenePresentationView!)
    // để _UIScenePresentationView._updateFrameAndTransform trên mọi đời iOS 13–18 KHÔNG thể ghi đè transform!
    // - Khi BẬT "Giữ bố cục gốc iPhone" (keepNativeAppLayout == YES):
    //   dùng CGAffineTransformMakeScale(sx, sy) co/giãn vừa khít 100% khung ô chia màn hình.
    // - Khi TẮT (keepNativeAppLayout == NO):
    //   app dàn trang lại thật theo đúng tỉ lệ ô chia (vw/vh == cw/ch), scale 1:1 không giãn méo!
    CGFloat sx = cSize.width / vf.size.width;
    CGFloat sy = cSize.height / vf.size.height;
    BOOL keepNative = [self usesFixedNativeBoundsForScene:rec.scene];
    targetView.transform = CGAffineTransformIdentity;
    targetView.layer.anchorPoint = CGPointMake(0.5, 0.5);
    targetView.bounds = CGRectMake(0, 0, vf.size.width, vf.size.height);
    targetView.center = CGPointMake(cSize.width * 0.5, cSize.height * 0.5);
    if (keepNative) {
        targetView.transform = CGAffineTransformMakeScale(sx, sy);
    } else if (fabs(sx - sy) > 0.03) {
        CGFloat fitScale = MIN(sx, sy);
        targetView.transform = CGAffineTransformMakeScale(fitScale, fitScale);
    } else {
        targetView.transform = CGAffineTransformMakeScale(sx, sy);
    }
    targetView.backgroundColor = [UIColor blackColor];
    targetView.userInteractionEnabled = YES;

    if (rec.hostedView && rec.hostedView != targetView && !HBIsModernScenePresentationView(rec.hostedView)) {
        rec.hostedView.frame = targetView.bounds;
    }
}

- (id)protectedSettingsForScene:(FBScene *)scene incomingSettings:(id)incomingSettings {
    if (![NSThread isMainThread] || !scene || !incomingSettings || self.isApplyingOwnSettings ||
        self.scenesPaused || self.hostedScenes.count == 0) {
        return incomingSettings;
    }
    HBHostedScene *matched = nil;
    for (HBHostedScene *rec in self.hostedScenes.allValues) {
        if (rec.scene == scene) {
            matched = rec;
            break;
        }
    }
    if (!matched || matched.lastVirtualFrame.size.width < 100.0 || matched.lastVirtualFrame.size.height < 100.0) {
        return incomingSettings;
    }
    if (![incomingSettings respondsToSelector:@selector(mutableCopy)]) {
        return incomingSettings;
    }
    @try {
        FBSMutableSceneSettings *copy = [incomingSettings mutableCopy];
        if (!copy) return incomingSettings;

        UIInterfaceOrientation safeOrient = (matched.appliedOrientation == UIInterfaceOrientationLandscapeLeft ||
                                             matched.appliedOrientation == UIInterfaceOrientationLandscapeRight)
            ? matched.appliedOrientation : UIInterfaceOrientationPortrait;
        BOOL isLand = UIInterfaceOrientationIsLandscape(safeOrient);
        CGRect vf = matched.lastVirtualFrame;
        CGRect norm = isLand
            ? CGRectMake(0, 0, MAX(120.0, floor(vf.size.height)), MAX(120.0, floor(vf.size.width)))
            : CGRectMake(0, 0, MAX(120.0, floor(vf.size.width)), MAX(120.0, floor(vf.size.height)));

        if ([copy respondsToSelector:@selector(setForeground:)]) copy.foreground = YES;
        if ([copy respondsToSelector:@selector(setBackgrounded:)]) copy.backgrounded = NO;
        if ([copy respondsToSelector:@selector(setFrame:)]) copy.frame = norm;
        if ([copy respondsToSelector:@selector(setInterfaceOrientation:)]) copy.interfaceOrientation = safeOrient;
        FBSDisplayConfiguration *mainCfg = [self mainDisplayConfig];
        if (mainCfg && [copy respondsToSelector:@selector(setDisplayConfiguration:)]) {
            copy.displayConfiguration = mainCfg;
        }

        Class appSettingsCls = objc_getClass("UIMutableApplicationSceneSettings");
        if (appSettingsCls && [copy isKindOfClass:appSettingsCls]) {
            UIMutableApplicationSceneSettings *appS = (UIMutableApplicationSceneSettings *)copy;
            if ([appS respondsToSelector:@selector(setDeactivationReasons:)]) appS.deactivationReasons = 0;
            if ([appS respondsToSelector:@selector(setStatusBarDisabled:)]) appS.statusBarDisabled = YES;
            if ([appS respondsToSelector:@selector(setIdleModeEnabled:)]) appS.idleModeEnabled = NO;
            if ([appS respondsToSelector:@selector(setSafeAreaInsetsPortrait:)]) appS.safeAreaInsetsPortrait = UIEdgeInsetsZero;
            if ([appS respondsToSelector:@selector(setSafeAreaInsetsLandscapeLeft:)]) appS.safeAreaInsetsLandscapeLeft = UIEdgeInsetsZero;
            if ([appS respondsToSelector:@selector(setSafeAreaInsetsLandscapeRight:)]) appS.safeAreaInsetsLandscapeRight = UIEdgeInsetsZero;
            SEL upDownSel = NSSelectorFromString(@"setSafeAreaInsetsPortraitUpsideDown:");
            if ([appS respondsToSelector:upDownSel]) {
                ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(appS, upDownSel, UIEdgeInsetsZero);
            }
            SEL periphSel = NSSelectorFromString(@"setPeripheryInsets:");
            if ([appS respondsToSelector:periphSel]) {
                ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(appS, periphSel, UIEdgeInsetsZero);
            }
            SEL sbAvoidSel = NSSelectorFromString(@"setStatusBarAvoidanceFrame:");
            if ([appS respondsToSelector:sbAvoidSel]) {
                ((void (*)(id, SEL, CGRect))objc_msgSend)(appS, sbAvoidSel, CGRectZero);
            }
            SEL occSel = NSSelectorFromString(@"setOccluded:");
            if ([appS respondsToSelector:occSel]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(appS, occSel, NO);
            }
            SEL devEvtSel = NSSelectorFromString(@"setDeviceOrientationEventsEnabled:");
            if ([appS respondsToSelector:devEvtSel]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(appS, devEvtSel, YES);
            }
            SEL devOrientSel = NSSelectorFromString(@"setDeviceOrientation:");
            if ([appS respondsToSelector:devOrientSel]) {
                NSInteger devOrient = isLand
                    ? ((safeOrient == UIInterfaceOrientationLandscapeRight) ? UIDeviceOrientationLandscapeLeft : UIDeviceOrientationLandscapeRight)
                    : UIDeviceOrientationPortrait;
                ((void (*)(id, SEL, NSInteger))objc_msgSend)(appS, devOrientSel, devOrient);
            }
        }
        Class mutSettingsCls = objc_getClass("FBSMutableSceneSettings");
        BOOL incomingWasMutable = (mutSettingsCls != Nil && [incomingSettings isKindOfClass:mutSettingsCls]);
        if (!incomingWasMutable && [copy respondsToSelector:@selector(copy)]) {
            return [copy copy];
        }
        return copy;
    } @catch (NSException *e) {}
    return incomingSettings;
}

- (void)applySceneSettings:(FBScene *)scene
                     frame:(CGRect)frame
               orientation:(UIInterfaceOrientation)orientation
             displayConfig:(nullable FBSDisplayConfiguration *)displayConfig
                foreground:(BOOL)foreground {
    if (!scene) return;
    UIInterfaceOrientation safeOrient = (orientation == UIInterfaceOrientationLandscapeLeft || orientation == UIInterfaceOrientationLandscapeRight)
        ? orientation : UIInterfaceOrientationPortrait;
    BOOL isLand = UIInterfaceOrientationIsLandscape(safeOrient);
    // Trong FrontBoard, settings.frame LUÔN dùng tọa độ dọc (width/height đảo nhau khi xoay ngang Landscape!)
    CGRect norm = isLand
        ? CGRectMake(0, 0, MAX(120.0, floor(frame.size.height)), MAX(120.0, floor(frame.size.width)))
        : CGRectMake(0, 0, MAX(120.0, floor(frame.size.width)), MAX(120.0, floor(frame.size.height)));

    void (^mutate)(FBSMutableSceneSettings *) = ^(FBSMutableSceneSettings *settings) {
        if (!settings) return;
        @try {
            if ([settings respondsToSelector:@selector(setFrame:)]) settings.frame = norm;
            if ([settings respondsToSelector:@selector(setInterfaceOrientation:)]) settings.interfaceOrientation = safeOrient;
            if ([settings respondsToSelector:@selector(setForeground:)]) settings.foreground = foreground;
            if ([settings respondsToSelector:@selector(setBackgrounded:)]) settings.backgrounded = !foreground;
            if (displayConfig && [settings respondsToSelector:@selector(setDisplayConfiguration:)]) {
                settings.displayConfiguration = displayConfig;
            }
            Class appSettingsCls = objc_getClass("UIMutableApplicationSceneSettings");
            if (appSettingsCls && [settings isKindOfClass:appSettingsCls]) {
                UIMutableApplicationSceneSettings *appS = (UIMutableApplicationSceneSettings *)settings;
                if ([appS respondsToSelector:@selector(setSafeAreaInsetsPortrait:)]) appS.safeAreaInsetsPortrait = UIEdgeInsetsZero;
                if ([appS respondsToSelector:@selector(setSafeAreaInsetsLandscapeLeft:)]) appS.safeAreaInsetsLandscapeLeft = UIEdgeInsetsZero;
                if ([appS respondsToSelector:@selector(setSafeAreaInsetsLandscapeRight:)]) appS.safeAreaInsetsLandscapeRight = UIEdgeInsetsZero;
                SEL upDownSel = NSSelectorFromString(@"setSafeAreaInsetsPortraitUpsideDown:");
                if ([appS respondsToSelector:upDownSel]) {
                    ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(appS, upDownSel, UIEdgeInsetsZero);
                }
                SEL periphSel = NSSelectorFromString(@"setPeripheryInsets:");
                if ([appS respondsToSelector:periphSel]) {
                    ((void (*)(id, SEL, UIEdgeInsets))objc_msgSend)(appS, periphSel, UIEdgeInsetsZero);
                }
                SEL sbAvoidSel = NSSelectorFromString(@"setStatusBarAvoidanceFrame:");
                if ([appS respondsToSelector:sbAvoidSel]) {
                    ((void (*)(id, SEL, CGRect))objc_msgSend)(appS, sbAvoidSel, CGRectZero);
                }
                if ([appS respondsToSelector:@selector(setStatusBarDisabled:)]) appS.statusBarDisabled = YES;
                if ([appS respondsToSelector:@selector(setDeactivationReasons:)]) appS.deactivationReasons = 0;
                if ([appS respondsToSelector:@selector(setIdleModeEnabled:)]) appS.idleModeEnabled = NO;
                SEL occSel = NSSelectorFromString(@"setOccluded:");
                if ([appS respondsToSelector:occSel]) {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(appS, occSel, NO);
                }
                SEL alertSel = NSSelectorFromString(@"setCanShowAlerts:");
                if ([appS respondsToSelector:alertSel]) {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(appS, alertSel, YES);
                }
                SEL devEvtSel = NSSelectorFromString(@"setDeviceOrientationEventsEnabled:");
                if ([appS respondsToSelector:devEvtSel]) {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(appS, devEvtSel, YES);
                }
                SEL devOrientSel = NSSelectorFromString(@"setDeviceOrientation:");
                if ([appS respondsToSelector:devOrientSel]) {
                    NSInteger devOrient = isLand
                        ? ((safeOrient == UIInterfaceOrientationLandscapeRight) ? UIDeviceOrientationLandscapeLeft : UIDeviceOrientationLandscapeRight)
                        : UIDeviceOrientationPortrait;
                    ((void (*)(id, SEL, NSInteger))objc_msgSend)(appS, devOrientSel, devOrient);
                }
            }
        } @catch (NSException *e) {
            NSLog(@"[HoBang] applySceneSettings mutate error: %@", e);
        }
    };

    BOOL prevApplying = self.isApplyingOwnSettings;
    self.isApplyingOwnSettings = YES;
    @try {
        // Trên iOS 13–15, truyền UIApplicationSceneTransitionContext thật giúp _UIWindowSceneGeometrySettingsDiffAction
        // xử lý xoay & bố cục window tức thì không bị kẹt frame cũ.
        id transitionCtx = nil;
        if (foreground) {
            FBSSceneSettings *curSt = scene.settings;
            BOOL geomChanged = (!curSt ||
                                curSt.interfaceOrientation != safeOrient ||
                                fabs(curSt.frame.origin.x) > 1.0 ||
                                fabs(curSt.frame.origin.y) > 1.0 ||
                                fabs(curSt.frame.size.width - norm.size.width) > 2.0 ||
                                fabs(curSt.frame.size.height - norm.size.height) > 2.0);
            if (geomChanged) {
                Class ctxCls = objc_getClass("UIApplicationSceneTransitionContext");
                if (ctxCls) transitionCtx = [[ctxCls alloc] init];
            }
        }

        FBSMutableSceneSettings *copy = (scene.settings && [scene.settings respondsToSelector:@selector(mutableCopy)])
            ? [scene.settings mutableCopy] : nil;
        if (copy && [scene respondsToSelector:@selector(updateSettings:withTransitionContext:completion:)]) {
            mutate(copy);
            [scene updateSettings:copy withTransitionContext:transitionCtx completion:nil];
        } else if (copy && [scene respondsToSelector:@selector(updateSettings:withTransitionContext:)]) {
            mutate(copy);
            [scene updateSettings:copy withTransitionContext:transitionCtx];
        } else if ([scene respondsToSelector:@selector(performUpdate:)]) {
            [scene performUpdate:^(FBSMutableSceneSettings *settings, id ctx) { mutate(settings); }];
        } else if ([scene respondsToSelector:@selector(updateSettingsWithBlock:)]) {
            [scene updateSettingsWithBlock:mutate];
        }
    } @catch (NSException *e) {
        NSLog(@"[HoBang] applySceneSettings error: %@", e);
    } @finally {
        self.isApplyingOwnSettings = prevApplying;
    }
}

- (void)hostAppWithBundleID:(NSString *)bundleID
                     inView:(UIView *)containerView
                      frame:(CGRect)targetFrame
                      scale:(CGFloat)scale
                 completion:(void (^_Nullable)(BOOL success))completion {
    if (bundleID.length == 0 || !containerView) {
        if (completion) completion(NO);
        return;
    }

    HBUnblankDisplayServicesIfAvailable();

    CGFloat clampedScale = MIN(1.25, MAX(0.65, scale));
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSInteger maxLive = prefs.effectiveMaxActivePanes;
    if (!self.hostedScenes[bundleID] && (NSInteger)self.hostedScenes.count >= maxLive) {
        NSString *primaryBid = [prefs bundleIDForPaneIndex:0];
        NSString *victim = nil;
        for (NSString *k in self.hostedScenes.allKeys) {
            if (![k isEqualToString:bundleID] && (!primaryBid || ![k isEqualToString:primaryBid])) {
                victim = k;
                break;
            }
        }
        if (!victim) victim = self.hostedScenes.allKeys.firstObject;
        if (victim && ![victim isEqualToString:bundleID]) {
            [self detachAppWithBundleID:victim suspendProcess:YES];
        }
    }

    FBScene *existing = [self findExistingSceneForBundleID:bundleID];
    if (existing) {
        BOOL ok = [self attachScene:existing bundleID:bundleID inView:containerView frame:targetFrame scale:clampedScale];
        if (completion) completion(ok);
        return;
    }

    [self triggerSpringBoardBackgroundLaunch:bundleID targetFrame:targetFrame scale:clampedScale];
    [self pollForScene:bundleID
              attempts:16
                inView:containerView
                 frame:targetFrame
                 scale:clampedScale
          fallbackSent:NO
            completion:completion];
}

- (BOOL)attachScene:(FBScene *)scene
           bundleID:(NSString *)bundleID
             inView:(UIView *)containerView
              frame:(CGRect)targetFrame
              scale:(CGFloat)scale {
    if (!scene || !containerView) return NO;

    HBUnblankDisplayServicesIfAvailable();

    HBHostedScene *existing = self.hostedScenes[bundleID];
    if (existing) {
        [self.hostedScenes removeObjectForKey:bundleID];
        [self cleanupHostedRecord:existing suspend:NO];
    }

    CGFloat cw = containerView.bounds.size.width > 1.0 ? containerView.bounds.size.width : targetFrame.size.width;
    CGFloat ch = containerView.bounds.size.height > 1.0 ? containerView.bounds.size.height : targetFrame.size.height;
    CGSize containerSz = CGSizeMake(cw, ch);

    HBHostedScene *rec = [[HBHostedScene alloc] init];
    rec.bundleIdentifier = bundleID;
    rec.sceneIdentifier = scene.identifier;
    rec.scene = scene;

    UIInterfaceOrientation orient = [self desiredOrientationForScene:scene record:rec containerSize:containerSz];
    CGRect virtualFrame = [self virtualFrameForContainerSize:containerSz userScale:scale orientation:orient scene:scene];

    // QUAN TRỌNG: Giữ displayConfiguration ở mainConfiguration để mọi app iPhone (YouTube, Maps, Zalo, EQEverywhere...)
    // render trực tiếp 60 FPS vào UIWindowScene rồi tự căn khít vào ô trên màn hình CarPlay!
    FBSDisplayConfiguration *mainCfg = [self mainDisplayConfig];
    [self applySceneSettings:scene frame:virtualFrame orientation:orient displayConfig:mainCfg foreground:YES];

    UIView *presView = nil;
    id<UIScenePresenter> presenter = nil;
    self.presenterSeq += 1;
    NSString *reqID = [NSString stringWithFormat:@"%@%@.%lu", kHBPresenterPrefix, bundleID, (unsigned long)self.presenterSeq];

    @try {
        if ([scene respondsToSelector:@selector(uiPresentationManager)]) {
            UIScenePresentationManager *pm = [scene uiPresentationManager];
            if ([pm respondsToSelector:@selector(createPresenterWithIdentifier:priority:)]) {
                presenter = [pm createPresenterWithIdentifier:reqID priority:100];
            } else if ([pm respondsToSelector:@selector(createPresenterWithIdentifier:)]) {
                presenter = [pm createPresenterWithIdentifier:reqID];
            }
            if (presenter) {
                if ([presenter respondsToSelector:@selector(modifyPresentationContext:)]) {
                    [presenter modifyPresentationContext:^(UIMutableScenePresentationContext *ctx) {
                        if ([ctx respondsToSelector:@selector(setAppearanceStyle:)]) ctx.appearanceStyle = 2;
                        if ([ctx respondsToSelector:@selector(setClippingDisabled:)]) ctx.clippingDisabled = NO;
                        if ([ctx respondsToSelector:@selector(setBackgroundColorWhileHosting:)]) ctx.backgroundColorWhileHosting = [UIColor blackColor];
                        SEL layerTypesSel = NSSelectorFromString(@"setPresentedLayerTypes:");
                        if ([ctx respondsToSelector:layerTypesSel]) {
                            ((void (*)(id, SEL, NSUInteger))objc_msgSend)(ctx, layerTypesSel, NSUIntegerMax);
                        }
                        SEL kbSel = NSSelectorFromString(@"setShouldPresentKeyboard:");
                        if ([ctx respondsToSelector:kbSel]) {
                            ((void (*)(id, SEL, BOOL))objc_msgSend)(ctx, kbSel, YES);
                        }
                    }];
                }
                [presenter activate];
                presView = presenter.presentationView;
            }
        }
    } @catch (NSException *e) {
        NSLog(@"[HoBang] uiPresentationManager error: %@", e);
    }

    if (!presView && [scene respondsToSelector:@selector(hostManager)]) {
        @try {
            FBSceneHostManager *hm = [scene hostManager];
            if ([hm respondsToSelector:@selector(hostViewForRequester:enableAndOrderFront:)]) {
                presView = [hm hostViewForRequester:reqID enableAndOrderFront:YES];
            }
        } @catch (NSException *e) {}
    }
    if (!presView) return NO;

    for (UIView *sub in containerView.subviews) [sub removeFromSuperview];
    containerView.backgroundColor = [UIColor blackColor];
    containerView.clipsToBounds = YES;

    // Bọc _UIScenePresentationView bên trong wrapperView độc lập để mọi lần _updateFrameAndTransform
    // nội bộ của UIKit KHÔNG thể reset transform scale hoặc đẩy lệch khung app!
    UIView *wrapperView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, virtualFrame.size.width, virtualFrame.size.height)];
    wrapperView.backgroundColor = [UIColor blackColor];
    wrapperView.clipsToBounds = YES;
    wrapperView.userInteractionEnabled = YES;
    presView.userInteractionEnabled = YES;
    if (!HBIsModernScenePresentationView(presView)) {
        presView.frame = wrapperView.bounds;
        presView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    }
    [wrapperView addSubview:presView];
    [containerView addSubview:wrapperView];

    rec.presenterIdentifier = reqID;
    rec.presenter = presenter;
    rec.wrapperView = wrapperView;
    rec.hostedView = presView;
    rec.lastAppliedFrame = CGRectMake(0, 0, cw, ch);
    rec.lastAppliedScale = scale;
    rec.lastVirtualFrame = virtualFrame;
    rec.appliedOrientation = orient;
    rec.lastAppliedNativeLayout = [self usesFixedNativeBoundsForScene:scene];

    CGSize effSceneSz = [self effectivePresentedSizeForRecord:rec fallbackVirtualFrame:virtualFrame orientation:orient];
    [self alignHostedRecord:rec virtualFrame:CGRectMake(0, 0, effSceneSz.width, effSceneSz.height) orientation:orient containerSize:containerSz];
    rec.lastAlignedContainerSize = containerSz;
    rec.lastAlignedVirtualSize = effSceneSz;
    rec.lastAlignedOrientation = orient;
    self.hostedScenes[bundleID] = rec;

    [self startKeepAliveTimerIfNeeded];

    // Nhắc lại frame sau 0.35s và giữ các ô khác vẫn foreground
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf enforceAllHostedScenesForegroundAndAligned];
    });

    return YES;
}

- (void)updateFrame:(CGRect)targetFrame scale:(CGFloat)scale forBundleID:(NSString *)bundleID {
    HBHostedScene *rec = self.hostedScenes[bundleID];
    if (!rec || !rec.scene) return;
    CGFloat clampedUser = MIN(1.25, MAX(0.65, scale));
    BOOL curNative = [self usesFixedNativeBoundsForScene:rec.scene];
    BOOL modeChanged = (rec.lastAppliedNativeLayout != curNative);
    if (!modeChanged &&
        fabs(rec.lastAppliedFrame.size.width - targetFrame.size.width) < 2.0 &&
        fabs(rec.lastAppliedFrame.size.height - targetFrame.size.height) < 2.0 &&
        fabs(rec.lastAppliedScale - clampedUser) < 0.01) return;

    if (modeChanged) {
        rec.lastAppliedNativeLayout = curNative;
        rec.autoLandscapeRequested = NO;
        rec.landscapeRejectedForMask = 0;
        rec.pendingPortraitReturnUntil = 0;
    }

    BOOL wasWide = (rec.lastAppliedFrame.size.width >= rec.lastAppliedFrame.size.height * 1.04 &&
                    rec.lastAppliedFrame.size.width >= 240.0);
    BOOL nowWide = (targetFrame.size.width >= targetFrame.size.height * 1.04 &&
                    targetFrame.size.width >= 240.0);
    if (!wasWide && nowWide) {
        rec.landscapeRejectedForMask = 0;
        rec.pendingPortraitReturnUntil = 0;
    }

    rec.lastAppliedFrame = targetFrame;
    rec.lastAppliedScale = clampedUser;
    UIInterfaceOrientation orient = [self desiredOrientationForScene:rec.scene record:rec containerSize:targetFrame.size];
    CGRect vf = [self virtualFrameForContainerSize:targetFrame.size userScale:clampedUser orientation:orient scene:rec.scene];
    rec.lastVirtualFrame = vf;
    rec.appliedOrientation = orient;
    [self applySceneSettings:rec.scene frame:vf orientation:orient displayConfig:[self mainDisplayConfig] foreground:YES];
    if (rec.wrapperView || rec.hostedView) {
        CGSize effSceneSz = [self effectivePresentedSizeForRecord:rec fallbackVirtualFrame:vf orientation:orient];
        [self alignHostedRecord:rec virtualFrame:CGRectMake(0, 0, effSceneSz.width, effSceneSz.height) orientation:orient containerSize:targetFrame.size];
        rec.lastAlignedContainerSize = targetFrame.size;
        rec.lastAlignedVirtualSize = effSceneSz;
        rec.lastAlignedOrientation = orient;
    }
}

- (void)cleanupHostedRecord:(HBHostedScene *)rec suspend:(BOOL)suspend {
    if (!rec) return;
    if (rec.presenter) {
        if ([rec.presenter respondsToSelector:@selector(deactivate)]) [rec.presenter deactivate];
        if ([rec.presenter respondsToSelector:@selector(invalidate)]) [rec.presenter invalidate];
        rec.presenter = nil;
    } else if (rec.scene && [rec.scene respondsToSelector:@selector(hostManager)]) {
        NSString *reqID = rec.presenterIdentifier.length > 0
            ? rec.presenterIdentifier
            : [kHBPresenterPrefix stringByAppendingString:rec.bundleIdentifier ?: @""];
        [[rec.scene hostManager] disableHostingForRequester:reqID];
    }
    [rec.hostedView removeFromSuperview];
    rec.hostedView = nil;
    [rec.wrapperView removeFromSuperview];
    rec.wrapperView = nil;

    if (suspend && rec.scene) {
        FBSDisplayConfiguration *mainCfg = [self mainDisplayConfig];
        CGSize nat = [self nativeMainScreenPortraitSize];
        CGRect natBounds = CGRectMake(0, 0, nat.width, nat.height);
        [self applySceneSettings:rec.scene frame:natBounds orientation:UIInterfaceOrientationPortrait displayConfig:mainCfg foreground:NO];
    }
}

- (void)detachAppWithBundleID:(NSString *)bundleID suspendProcess:(BOOL)suspend {
    HBHostedScene *rec = self.hostedScenes[bundleID];
    if (!rec) return;
    [self.hostedScenes removeObjectForKey:bundleID];
    [self cleanupHostedRecord:rec suspend:suspend];
    [self stopKeepAliveTimerIfIdle];
}

- (void)handleLowMemoryKeepPrimaryBundleID:(nullable NSString *)primaryBundleID {
    for (NSString *bid in [self.hostedScenes.allKeys copy]) {
        if (primaryBundleID && [bid isEqualToString:primaryBundleID]) continue;
        [self detachAppWithBundleID:bid suspendProcess:YES];
    }
}

- (void)detachAllApps {
    for (NSString *bid in [self.hostedScenes.allKeys copy]) {
        [self detachAppWithBundleID:bid suspendProcess:YES];
    }
    [self cleanupKeyboardPresenter];
    self.isKeyboardActive = NO;
    self.isKeyboardManuallyDismissed = NO;
    self.lastNotifiedKeyboardVisible = NO;
    [self.hostedScenes removeAllObjects];
    [self.retainedTransactions removeAllObjects];
    [self stopKeepAliveTimerIfIdle];
}

@end
