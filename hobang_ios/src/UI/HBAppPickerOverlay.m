#import "HBAppPickerOverlay.h"
#import "HBTypes.h"
#import "Core/HBPreferences.h"
#import "HoBangPrivateHeaders.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>

@implementation HBAppEntry
@end

@interface HBAppCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *nameLabel;
@end

@implementation HBAppCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
        HBApplyContinuousCorners(self.contentView.layer, 14.0);
        self.contentView.layer.borderWidth = 0.5;
        self.contentView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.10].CGColor;

        _iconView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        HBApplyContinuousCorners(_iconView.layer, 11.0);
        _iconView.clipsToBounds = YES;
        [self.contentView addSubview:_iconView];

        _nameLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _nameLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
        _nameLabel.textColor = [UIColor whiteColor];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self.contentView addSubview:_nameLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    CGFloat iconSize = MIN(44.0, w - 24.0);
    _iconView.frame = CGRectMake((w - iconSize) * 0.5, 8.0, iconSize, iconSize);
    _nameLabel.frame = CGRectMake(4.0, CGRectGetMaxY(_iconView.frame) + 4.0, w - 8.0, 18.0);
}

@end

@interface HBAppPickerOverlay () <UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *panelView;
@property (nonatomic, strong, nullable) UIVisualEffectView *panelBlurView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UISegmentedControl *paneSegment;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) UIPanGestureRecognizer *closePan;
@property (nonatomic, strong) NSArray<HBAppEntry *> *apps;
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *iconCache;
@property (nonatomic, assign) BOOL drawerStyle;
@property (nonatomic, assign) BOOL interactiveTracking;
@property (nonatomic, assign) NSInteger visiblePaneCount;
@end

static NSArray<HBAppEntry *> *sHBCachedAllApps = nil;
static NSTimeInterval sHBCachedAppsTimestamp = 0.0;

@implementation HBAppPickerOverlay

+ (void)clearAppCache {
    sHBCachedAllApps = nil;
    sHBCachedAppsTimestamp = 0.0;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        _visiblePaneCount = 1;

        _iconCache = [[NSCache alloc] init];
        _iconCache.countLimit = [HBPreferences sharedInstance].isLowRAMOptimizationActive ? 48 : 160;

        _backdropView = [[UIView alloc] initWithFrame:self.bounds];
        _backdropView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _backdropView.backgroundColor = [UIColor colorWithRed:0.02 green:0.03 blue:0.07 alpha:0.56];
        [_backdropView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onCloseTapped)]];
        [self addSubview:_backdropView];

        _panelView = [[UIView alloc] initWithFrame:CGRectZero];
        _panelView.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.15 alpha:0.74];
        _panelView.clipsToBounds = YES;
        HBApplyContinuousCorners(_panelView.layer, 22.0);
        _panelView.layer.borderWidth = 0.75;
        _panelView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;
        [self addSubview:_panelView];

        if (![HBPreferences sharedInstance].isLowRAMOptimizationActive) {
            _panelBlurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
            _panelBlurView.userInteractionEnabled = NO;
            [_panelView addSubview:_panelBlurView];
        }

        // Vuốt từ trái sang phải (→) trên ngăn kéo để đóng mượt theo tay (KHÔNG chặn cuộn dọc danh sách app!)
        _closePan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDrawerDismissPan:)];
        _closePan.delegate = self;
        [_panelView addGestureRecognizer:_closePan];

        UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onCloseTapped)];
        swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
        swipeRight.delegate = self;
        [self addGestureRecognizer:swipeRight];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.text = HBStr(@"Tất cả ứng dụng", @"All Apps");
        _titleLabel.font = [UIFont boldSystemFontOfSize:14.0];
        _titleLabel.textColor = [UIColor whiteColor];
        [_panelView addSubview:_titleLabel];

        _paneSegment = [[UISegmentedControl alloc] initWithItems:@[HBStr(@"Ô 1", @"Pane 1"), HBStr(@"Ô 2", @"Pane 2")]];
        _paneSegment.selectedSegmentIndex = 0;
        _paneSegment.hidden = YES;
        if (@available(iOS 13.0, *)) {
            _paneSegment.selectedSegmentTintColor = [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0];
        }
        [_paneSegment setTitleTextAttributes:@{ NSForegroundColorAttributeName: [UIColor colorWithWhite:0.78 alpha:1.0], NSFontAttributeName: [UIFont boldSystemFontOfSize:11.0] } forState:UIControlStateNormal];
        [_paneSegment setTitleTextAttributes:@{ NSForegroundColorAttributeName: [UIColor whiteColor], NSFontAttributeName: [UIFont boldSystemFontOfSize:11.0] } forState:UIControlStateSelected];
        [_paneSegment addTarget:self action:@selector(onPaneSegmentChanged:) forControlEvents:UIControlEventValueChanged];
        [_panelView addSubview:_paneSegment];

        _closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_closeButton setTitle:@"✕" forState:UIControlStateNormal];
        [_closeButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _closeButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
        _closeButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
        _closeButton.layer.cornerRadius = 14.0;
        [_closeButton addTarget:self action:@selector(onCloseTapped) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_closeButton];

        UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
        layout.itemSize = CGSizeMake(86.0, 78.0);
        layout.minimumInteritemSpacing = 10.0;
        layout.minimumLineSpacing = 10.0;
        layout.sectionInset = UIEdgeInsetsMake(10.0, 10.0, 10.0, 10.0);

        _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
        _collectionView.backgroundColor = [UIColor clearColor];
        _collectionView.showsVerticalScrollIndicator = YES;
        _collectionView.indicatorStyle = UIScrollViewIndicatorStyleWhite;
        _collectionView.alwaysBounceVertical = YES;
        _collectionView.dataSource = self;
        _collectionView.delegate = self;
        [_collectionView registerClass:[HBAppCell class] forCellWithReuseIdentifier:@"HBAppCell"];
        [_panelView addSubview:_collectionView];
    }
    return self;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    if (g == self.closePan) {
        if (!self.drawerStyle) return NO;
        CGPoint v = [self.closePan velocityInView:self.panelView];
        // Chỉ nhận kéo ngang sang phải (>40pt/s, ngang > 1.5x dọc) để cuộn dọc xem hết ứng dụng luôn mượt 100%!
        return (v.x > 40.0 && fabs(v.x) > fabs(v.y) * 1.5);
    }
    return YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _backdropView.frame = self.bounds;

    if (self.drawerStyle) {
        if (!self.interactiveTracking) {
            CGFloat panelW = MIN(self.bounds.size.width - 28.0, MAX(340.0, self.bounds.size.width * 0.86));
            _panelView.frame = CGRectMake(self.bounds.size.width - panelW - 10.0, 10.0, panelW, self.bounds.size.height - 20.0);
        }
    } else {
        CGFloat mx = MAX(18.0, self.bounds.size.width * 0.06);
        CGFloat my = MAX(14.0, self.bounds.size.height * 0.06);
        _panelView.frame = CGRectMake(mx, my, self.bounds.size.width - mx * 2.0, self.bounds.size.height - my * 2.0);
    }

    CGFloat pw = _panelView.bounds.size.width;
    CGFloat ph = _panelView.bounds.size.height;
    if (_panelBlurView) {
        _panelBlurView.frame = _panelView.bounds;
        [_panelView sendSubviewToBack:_panelBlurView];
    }
    _closeButton.frame = CGRectMake(pw - 38.0, 10.0, 28.0, 28.0);

    CGFloat topContentY = 44.0;
    if (!_paneSegment.hidden) {
        if (pw < 400.0) {
            _titleLabel.frame = CGRectMake(14.0, 10.0, MAX(60.0, pw - 54.0), 26.0);
            _paneSegment.frame = CGRectMake(12.0, 40.0, MAX(120.0, pw - 24.0), 26.0);
            topContentY = 72.0;
        } else {
            CGFloat segW = MIN(220.0, MAX(110.0, self.visiblePaneCount * 52.0));
            _paneSegment.frame = CGRectMake(pw - 46.0 - segW, 11.0, segW, 26.0);
            _titleLabel.frame = CGRectMake(14.0, 10.0, MAX(60.0, _paneSegment.frame.origin.x - 20.0), 28.0);
        }
    } else {
        _titleLabel.frame = CGRectMake(14.0, 10.0, pw - 54.0, 28.0);
    }

    _collectionView.frame = CGRectMake(4.0, topContentY, pw - 8.0, MAX(40.0, ph - topContentY - 4.0));
    UICollectionViewFlowLayout *fl = (UICollectionViewFlowLayout *)_collectionView.collectionViewLayout;
    if ([fl isKindOfClass:[UICollectionViewFlowLayout class]] && _collectionView.bounds.size.width > 80.0) {
        CGFloat cvW = _collectionView.bounds.size.width - 20.0;
        NSInteger cols = MAX(3, MIN(7, (NSInteger)floor((cvW + 10.0) / 96.0)));
        CGFloat itemW = floor((cvW - (cols - 1) * 10.0) / (CGFloat)cols);
        fl.itemSize = CGSizeMake(MAX(68.0, itemW), 78.0);
    }
}

static BOOL HBShouldExcludeInternalBundleID(NSString *bid) {
    if (bid.length == 0) return YES;
    if ([bid hasPrefix:@"com.apple.springboard"] ||
        [bid hasPrefix:@"com.apple.CarPlay"] ||
        [bid hasPrefix:@"com.apple.internal"] ||
        [bid hasPrefix:@"com.apple.Diagnostics"] ||
        [bid hasPrefix:@"com.apple.Setup"] ||
        [bid hasPrefix:@"com.apple.PurpleBuddy"] ||
        [bid hasPrefix:@"com.apple.SharingViewService"] ||
        [bid hasPrefix:@"com.apple.InCallService"] ||
        [bid hasPrefix:@"com.apple.Siri"] ||
        [bid hasPrefix:@"com.apple.Spotlight"] ||
        [bid hasPrefix:@"com.apple.WebSheet"] ||
        [bid hasPrefix:@"com.apple.CoreAuthUI"] ||
        [bid hasPrefix:@"com.apple.PosterBoard"] ||
        [bid hasPrefix:@"com.apple.chronod"] ||
        [bid hasPrefix:@"com.apple.ScreenTimeUnlock"] ||
        [bid hasPrefix:@"com.apple.DDActionsService"] ||
        [bid hasPrefix:@"com.apple.CheckerBoard"] ||
        [bid hasPrefix:@"com.apple.HeadBoard"] ||
        [bid hasPrefix:@"com.apple.DemoApp"] ||
        [bid hasPrefix:@"com.apple.fieldtest"] ||
        [bid hasPrefix:@"com.apple.MobileReplayer"] ||
        [bid hasPrefix:@"com.apple.MediaRemoteUI"] ||
        [bid hasPrefix:@"com.apple.ScreenshotServicesService"] ||
        [bid hasPrefix:@"com.apple.SleepLockScreen"] ||
        [bid hasPrefix:@"com.apple.CTCarrierSpaceAuth"] ||
        [bid hasPrefix:@"com.apple.AccountAuthenticationDialog"] ||
        [bid hasPrefix:@"com.apple.ContinuityCapture"] ||
        [bid hasPrefix:@"com.apple.FMPasscode"] ||
        [bid hasPrefix:@"com.apple.PrintKit"] ||
        [bid hasPrefix:@"com.apple.MailCompositionService"] ||
        [bid hasPrefix:@"com.apple.AssetViewer"] ||
        [bid hasPrefix:@"com.apple.CloudKit"] ||
        [bid hasPrefix:@"com.apple.HashtagImages"] ||
        [bid hasPrefix:@"com.apple.CredentialSharingUI"] ||
        [bid hasPrefix:@"com.apple.RemoteiCloudQuotaUI"] ||
        [bid hasPrefix:@"com.apple.GameCenterUI"]) {
        return YES;
    }
    if ([bid hasPrefix:@"com.apple."] &&
        ([bid hasSuffix:@"ViewService"] || [bid hasSuffix:@"UIService"] || [bid hasSuffix:@"Service"])) {
        return YES;
    }
    return NO;
}

- (void)loadAppsShowingAll:(BOOL)showAll {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSArray<HBAppEntry *> *rawAll = nil;
    NSTimeInterval now = CACurrentMediaTime();

    // Dùng bộ nhớ đệm 45 giây để mở ngăn kéo ứng dụng tức thì 60fps trên máy yếu (iPhone 6s/7/SE 2GB RAM)
    if (sHBCachedAllApps.count > 0 && (now - sHBCachedAppsTimestamp) < 45.0) {
        rawAll = sHBCachedAllApps;
    } else {
        NSMutableDictionary<NSString *, HBAppEntry *> *byBundleID = [NSMutableDictionary dictionary];

        // 1. Nguồn 1 (Chính xác nhất trong SpringBoard): SBApplicationController.sharedInstance.allApplications
        //    Lấy ĐẦY ĐỦ 100% ứng dụng hiển thị trên Màn hình chính iPhone (App Store, TrollStore, Sileo, Jailbreak, Apple!)
        @try {
            Class sbCtrlCls = objc_getClass("SBApplicationController");
            SEL sharedSel = NSSelectorFromString(@"sharedInstance");
            SEL allAppsSel = NSSelectorFromString(@"allApplications");
            if (sbCtrlCls && [sbCtrlCls respondsToSelector:sharedSel]) {
                id ctrl = ((id (*)(id, SEL))objc_msgSend)(sbCtrlCls, sharedSel);
                if (ctrl && [ctrl respondsToSelector:allAppsSel]) {
                    NSArray *sbApps = ((id (*)(id, SEL))objc_msgSend)(ctrl, allAppsSel);
                    for (id sbApp in sbApps) {
                        @try {
                            NSString *bid = [sbApp respondsToSelector:@selector(bundleIdentifier)]
                                ? ((id (*)(id, SEL))objc_msgSend)(sbApp, @selector(bundleIdentifier))
                                : nil;
                            if (![bid isKindOfClass:[NSString class]] || HBShouldExcludeInternalBundleID(bid)) continue;

                            if ([sbApp respondsToSelector:NSSelectorFromString(@"isHidden")]) {
                                BOOL hidden = ((BOOL (*)(id, SEL))objc_msgSend)(sbApp, NSSelectorFromString(@"isHidden"));
                                if (hidden) continue;
                            }
                            if ([sbApp respondsToSelector:NSSelectorFromString(@"info")]) {
                                id info = ((id (*)(id, SEL))objc_msgSend)(sbApp, NSSelectorFromString(@"info"));
                                if (info && [info respondsToSelector:NSSelectorFromString(@"tags")]) {
                                    NSArray *tags = ((id (*)(id, SEL))objc_msgSend)(info, NSSelectorFromString(@"tags"));
                                    if ([tags isKindOfClass:[NSArray class]] && ([tags containsObject:@"hidden"] || [tags containsObject:@"SBInternalAppTag"])) continue;
                                }
                            }

                            NSString *name = nil;
                            if ([sbApp respondsToSelector:NSSelectorFromString(@"displayName")]) {
                                name = ((id (*)(id, SEL))objc_msgSend)(sbApp, NSSelectorFromString(@"displayName"));
                            }
                            if (![name isKindOfClass:[NSString class]] || name.length == 0) name = bid;

                            HBAppEntry *e = [[HBAppEntry alloc] init];
                            e.bundleIdentifier = bid;
                            e.displayName = name;
                            byBundleID[bid] = e;
                        } @catch (NSException *inner) {}
                    }
                }
            }
        } @catch (NSException *e) {
            NSLog(@"[HoBang] SBApplicationController scan error: %@", e);
        }

        // 2. Nguồn 2 (Gộp thêm từ LaunchServices): allApplications + allInstalledApplications
        //    Đảm bảo KHÔNG sót bất kỳ app User, TrollStore, ESign, Sileo hay app hệ thống có thể mở nào!
        @try {
            Class lsClass = objc_getClass("LSApplicationWorkspace");
            if (lsClass && [lsClass respondsToSelector:@selector(defaultWorkspace)]) {
                LSApplicationWorkspace *ws = [lsClass defaultWorkspace];
                NSMutableArray *allProxies = [NSMutableArray array];
                if ([ws respondsToSelector:@selector(allApplications)]) {
                    NSArray *a = [ws allApplications];
                    if (a.count > 0) [allProxies addObjectsFromArray:a];
                }
                if ([ws respondsToSelector:@selector(allInstalledApplications)]) {
                    NSArray *b = [ws allInstalledApplications];
                    if (b.count > 0) [allProxies addObjectsFromArray:b];
                }

                for (LSApplicationProxy *p in allProxies) {
                    @try {
                        NSString *bid = nil;
                        if ([p respondsToSelector:@selector(applicationIdentifier)]) bid = p.applicationIdentifier;
                        else if ([p respondsToSelector:@selector(bundleIdentifier)]) bid = p.bundleIdentifier;
                        if (![bid isKindOfClass:[NSString class]] || HBShouldExcludeInternalBundleID(bid)) continue;
                        if (byBundleID[bid] != nil) continue;

                        NSArray *tags = [p respondsToSelector:@selector(appTags)] ? p.appTags : nil;
                        if ([tags isKindOfClass:[NSArray class]] && ([tags containsObject:@"hidden"] || [tags containsObject:@"SBInternalAppTag"])) continue;

                        if ([p respondsToSelector:NSSelectorFromString(@"isLaunchProhibited")]) {
                            BOOL prohibited = ((BOOL (*)(id, SEL))objc_msgSend)(p, NSSelectorFromString(@"isLaunchProhibited"));
                            if (prohibited) continue;
                        }
                        if ([p respondsToSelector:NSSelectorFromString(@"isPlaceholder")]) {
                            BOOL placeholder = ((BOOL (*)(id, SEL))objc_msgSend)(p, NSSelectorFromString(@"isPlaceholder"));
                            if (placeholder) continue;
                        }

                        NSString *name = nil;
                        if ([p respondsToSelector:@selector(localizedName)]) name = p.localizedName;
                        if ((![name isKindOfClass:[NSString class]] || name.length == 0) &&
                            [p respondsToSelector:NSSelectorFromString(@"itemName")]) {
                            name = ((id (*)(id, SEL))objc_msgSend)(p, NSSelectorFromString(@"itemName"));
                        }
                        if (![name isKindOfClass:[NSString class]] || name.length == 0) name = bid;

                        HBAppEntry *e = [[HBAppEntry alloc] init];
                        e.bundleIdentifier = bid;
                        e.displayName = name;
                        byBundleID[bid] = e;
                    } @catch (NSException *inner) {}
                }
            }
        } @catch (NSException *e) {
            NSLog(@"[HoBang] LSApplicationWorkspace scan error: %@", e);
        }

        rawAll = [byBundleID allValues];
        if (rawAll.count > 0) {
            sHBCachedAllApps = rawAll;
            sHBCachedAppsTimestamp = now;
        }
    }

    NSMutableArray<HBAppEntry *> *list = [NSMutableArray arrayWithCapacity:rawAll.count];
    for (HBAppEntry *entry in rawAll) {
        if (!showAll && ![prefs isAppEnabledForCarPlay:entry.bundleIdentifier]) continue;
        [list addObject:entry];
    }
    NSSet<NSString *> *prioritySet = [NSSet setWithArray:(prefs.enabledApps ?: @[])];
    [list sortUsingComparator:^NSComparisonResult(HBAppEntry *a, HBAppEntry *b) {
        BOOL pa = [prioritySet containsObject:a.bundleIdentifier];
        BOOL pb = [prioritySet containsObject:b.bundleIdentifier];
        if (pa != pb) return pa ? NSOrderedAscending : NSOrderedDescending;
        return [a.displayName localizedCaseInsensitiveCompare:b.displayName];
    }];

    HBAppEntry *clockWidgetEntry = [[HBAppEntry alloc] init];
    clockWidgetEntry.bundleIdentifier = kHBClockWidgetBundleID;
    clockWidgetEntry.displayName = HBStr(@"Đồng hồ Chrono", @"Chronograph Clock");
    [list insertObject:clockWidgetEntry atIndex:0];

    HBAppEntry *mediaWidgetEntry = [[HBAppEntry alloc] init];
    mediaWidgetEntry.bundleIdentifier = kHBMediaWidgetBundleID;
    mediaWidgetEntry.displayName = HBStr(@"Thẻ Nhạc Media", @"Media Widget");
    [list insertObject:mediaWidgetEntry atIndex:0];

    self.apps = [list copy];
    if (self.drawerStyle) {
        _titleLabel.text = [NSString stringWithFormat:HBStr(@"Tất cả ứng dụng (%lu) • Vuốt → đóng", @"All Apps (%lu) • Swipe → close"), (unsigned long)self.apps.count];
    } else {
        _titleLabel.text = [NSString stringWithFormat:HBStr(@"Chọn app Ô %ld (%lu ứng dụng)", @"Pick Pane %ld (%lu apps)"), (long)(self.targetPaneIndex + 1), (unsigned long)self.apps.count];
    }
    [self.collectionView reloadData];
}

- (void)reloadAppsForPaneIndex:(NSInteger)paneIndex {
    self.drawerStyle = NO;
    self.targetPaneIndex = paneIndex;
    self.visiblePaneCount = 1;
    self.paneSegment.hidden = YES;
    _titleLabel.text = [NSString stringWithFormat:HBStr(@"Chọn ứng dụng cho Ô %ld", @"Choose App for Pane %ld"), (long)(paneIndex + 1)];
    [self loadAppsShowingAll:YES];
    [self setNeedsLayout];
}

- (void)reloadAllInstalledAppsForPaneIndex:(NSInteger)paneIndex visiblePaneCount:(NSInteger)paneCount {
    self.drawerStyle = YES;
    self.visiblePaneCount = MAX(1, MIN(4, paneCount));
    self.targetPaneIndex = MAX(0, MIN(self.visiblePaneCount - 1, paneIndex));
    _titleLabel.text = HBStr(@"Tất cả ứng dụng (Vuốt → để đóng)", @"All Apps (Swipe → to close)");

    [self.paneSegment removeAllSegments];
    for (NSInteger i = 0; i < self.visiblePaneCount; i++) {
        [self.paneSegment insertSegmentWithTitle:[NSString stringWithFormat:HBStr(@"Ô %ld", @"Pane %ld"), (long)(i + 1)] atIndex:i animated:NO];
    }
    self.paneSegment.selectedSegmentIndex = self.targetPaneIndex;
    self.paneSegment.hidden = (self.visiblePaneCount <= 1);

    [self loadAppsShowingAll:YES];
    [self setNeedsLayout];
}

- (CGRect)openDrawerPanelFrame {
    CGFloat panelW = MIN(self.bounds.size.width - 28.0, MAX(340.0, self.bounds.size.width * 0.86));
    return CGRectMake(self.bounds.size.width - panelW - 10.0, 10.0, panelW, self.bounds.size.height - 20.0);
}

- (void)beginInteractiveRevealFromRight {
    [self layoutIfNeeded];
    self.interactiveTracking = YES;
    CGRect openF = [self openDrawerPanelFrame];
    CGRect closedF = openF;
    closedF.origin.x = self.bounds.size.width + 16.0;
    self.panelView.frame = closedF;
    self.backdropView.alpha = 0.0;
}

- (void)updateInteractiveRevealProgress:(CGFloat)progress {
    CGFloat p = MIN(1.0, MAX(0.0, progress));
    CGRect openF = [self openDrawerPanelFrame];
    CGFloat closedX = self.bounds.size.width + 16.0;
    CGRect cur = openF;
    cur.origin.x = closedX + (openF.origin.x - closedX) * p;
    self.panelView.frame = cur;
    self.backdropView.alpha = p;
}

- (void)finishInteractiveRevealOpen:(BOOL)shouldOpen velocity:(CGFloat)velocityX completion:(void (^_Nullable)(BOOL opened))completion {
    CGRect openF = [self openDrawerPanelFrame];
    CGRect target = openF;
    if (!shouldOpen) {
        target.origin.x = self.bounds.size.width + 20.0;
    }
    BOOL reduce = [HBPreferences sharedInstance].effectiveReduceMotion;
    if (reduce) {
        self.panelView.frame = target;
        self.backdropView.alpha = shouldOpen ? 1.0 : 0.0;
        self.interactiveTracking = NO;
        if (completion) completion(shouldOpen);
        return;
    }
    CGFloat normVel = MIN(2.0, fabs(velocityX) / MAX(200.0, openF.size.width));
    [UIView animateWithDuration:(shouldOpen ? 0.32 : 0.22)
                          delay:0
         usingSpringWithDamping:(shouldOpen ? 0.84 : 0.94)
          initialSpringVelocity:MAX(0.4, normVel)
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.panelView.frame = target;
        self.backdropView.alpha = shouldOpen ? 1.0 : 0.0;
    } completion:^(BOOL finished) {
        self.interactiveTracking = NO;
        if (completion) completion(shouldOpen);
    }];
}

- (void)onDrawerDismissPan:(UIPanGestureRecognizer *)g {
    if (!self.drawerStyle) return;
    CGPoint tr = [g translationInView:self];
    CGPoint vel = [g velocityInView:self];
    CGRect openF = [self openDrawerPanelFrame];
    if (g.state == UIGestureRecognizerStateBegan) {
        if (fabs(tr.y) > fabs(tr.x) * 1.2) return;
        self.interactiveTracking = YES;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        if (!self.interactiveTracking) return;
        CGFloat dx = MAX(0.0, tr.x);
        CGFloat progress = 1.0 - (dx / MAX(120.0, openF.size.width));
        [self updateInteractiveRevealProgress:progress];
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        if (!self.interactiveTracking) return;
        BOOL shouldClose = (tr.x > openF.size.width * 0.25) || (vel.x > 420.0);
        __weak typeof(self) weakSelf = self;
        [self finishInteractiveRevealOpen:!shouldClose velocity:vel.x completion:^(BOOL opened) {
            if (!opened && weakSelf.onCancel) {
                weakSelf.onCancel();
            }
        }];
    }
}

- (void)presentAnimatedFromLeft:(BOOL)fromLeft {
    [self presentAnimatedFromRight:fromLeft];
}

- (void)presentAnimatedFromRight:(BOOL)fromRight {
    [self layoutIfNeeded];
    BOOL reduce = [HBPreferences sharedInstance].effectiveReduceMotion;
    if (!fromRight || reduce) {
        self.panelView.frame = self.drawerStyle ? [self openDrawerPanelFrame] : self.panelView.frame;
        self.backdropView.alpha = 1.0;
        return;
    }

    if (self.drawerStyle) {
        [self beginInteractiveRevealFromRight];
        [self finishInteractiveRevealOpen:YES velocity:520.0 completion:nil];
    } else {
        self.panelView.transform = CGAffineTransformMakeScale(0.94, 0.94);
        self.panelView.alpha = 0.0;
        self.backdropView.alpha = 0.0;
        [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.panelView.transform = CGAffineTransformIdentity;
            self.panelView.alpha = 1.0;
            self.backdropView.alpha = 1.0;
        } completion:nil];
    }
}

- (void)dismissAnimatedWithCompletion:(void (^_Nullable)(void))completion {
    if (!self.drawerStyle || [HBPreferences sharedInstance].effectiveReduceMotion) {
        if (completion) completion();
        return;
    }
    [self finishInteractiveRevealOpen:NO velocity:480.0 completion:^(BOOL opened) {
        if (completion) completion();
    }];
}

- (void)onPaneSegmentChanged:(UISegmentedControl *)seg {
    self.targetPaneIndex = seg.selectedSegmentIndex;
}

- (UIImage *)iconForBundleID:(NSString *)bid {
    if ([bid isEqualToString:kHBMediaWidgetBundleID]) {
        return [HBThemePalette mediaWidgetIconImage];
    }
    if ([bid isEqualToString:kHBClockWidgetBundleID]) {
        return [HBThemePalette clockWidgetIconImage];
    }
    UIImage *cached = [self.iconCache objectForKey:bid];
    if (cached) return cached;
    UIImage *img = nil;
    @try {
        if ([UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) {
            img = [UIImage _applicationIconImageForBundleIdentifier:bid format:2 scale:2.0];
        }
    } @catch (NSException *e) {}
    if (img) [self.iconCache setObject:img forKey:bid];
    return img;
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section { return self.apps.count; }

- (__kindof UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    HBAppCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"HBAppCell" forIndexPath:ip];
    HBAppEntry *e = self.apps[ip.item];
    cell.nameLabel.text = e.displayName;
    cell.iconView.image = [self iconForBundleID:e.bundleIdentifier];
    return cell;
}

- (void)collectionView:(UICollectionView *)cv didHighlightItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *cell = [cv cellForItemAtIndexPath:ip];
    if (!cell || [HBPreferences sharedInstance].effectiveReduceMotion) return;
    [UIView animateWithDuration:0.10 animations:^{
        cell.transform = CGAffineTransformMakeScale(0.92, 0.92);
    }];
}

- (void)collectionView:(UICollectionView *)cv didUnhighlightItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *cell = [cv cellForItemAtIndexPath:ip];
    if (!cell || [HBPreferences sharedInstance].effectiveReduceMotion) return;
    [UIView animateWithDuration:0.20 delay:0 usingSpringWithDamping:0.65 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        cell.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    HBAppEntry *e = self.apps[ip.item];
    if (self.onSelectAppForPane) {
        self.onSelectAppForPane(e.bundleIdentifier, e.displayName, self.targetPaneIndex);
    } else if (self.onSelectApp) {
        self.onSelectApp(e.bundleIdentifier, e.displayName);
    }
}

- (void)onCloseTapped {
    if (self.onCancel) self.onCancel();
}

@end
