#import "HBDashboardController.h"
#import "HBPaneView.h"
#import "HBDockBar.h"
#import "HBAppPickerOverlay.h"
#import "Core/HBPreferences.h"
#import "Core/HBLayoutEngine.h"
#import "Core/HBSceneHostManager.h"
#import "Core/HBDriverAssist.h"
#import "HoBangPrivateHeaders.h"
#import "HBLogoData.h"
#import "HBIconData.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>

static const CGFloat kHBPaneSpacing = 9.0;

@interface HBDashboardWindow : UIWindow
@property (nonatomic, assign) BOOL minimizedMode;
@property (nonatomic, weak) UIButton *restorePillButton;
@property (nonatomic, assign) CGRect activeHitBounds;
@end

@implementation HBDashboardWindow

- (BOOL)canBecomeKeyWindow {
    return !self.minimizedMode;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.minimizedMode && self.restorePillButton && !self.restorePillButton.hidden) {
        CGPoint pillPt = [self convertPoint:point toView:self.restorePillButton];
        if ([self.restorePillButton pointInside:pillPt withEvent:event]) {
            return self.restorePillButton;
        }
        return nil;
    }
    if (!self.minimizedMode && self.activeHitBounds.size.width > 1.0 && self.activeHitBounds.size.height > 1.0) {
        if (!CGRectContainsPoint(self.activeHitBounds, point)) {
            return nil;
        }
    }
    return [super hitTest:point withEvent:event];
}

@end

@interface HBDashboardController () <HBPaneViewDelegate, HBDockBarDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong, nullable) UIWindow *overlayWindow;
@property (nonatomic, strong, nullable) FBSDisplayConfiguration *carDisplayConfig;
@property (nonatomic, weak, nullable) UIScreen *carScreen;
@property (nonatomic, assign) CGRect fullCarBounds;

@property (nonatomic, strong, nullable) CAGradientLayer *ambientGradientLayer;
@property (nonatomic, strong) UIImageView *wallpaperImageView;
@property (nonatomic, strong) UIView *wallpaperDimView;
@property (nonatomic, strong) UIView *workspaceView;
@property (nonatomic, strong) HBDockBar *dockBar;
@property (nonatomic, strong) UIView *dockRevealHandle;
@property (nonatomic, assign) BOOL dockRevealed;
@property (nonatomic, strong) NSMutableArray<HBPaneView *> *paneViews;
@property (nonatomic, strong) NSMutableArray<NSString *> *recentAppBundleIDs;
@property (nonatomic, strong) UIView *dividerHandle;
@property (nonatomic, strong) UIView *dividerPreviewLine;
@property (nonatomic, strong) UIView *secondaryDividerHandle;
@property (nonatomic, strong) UIView *secondaryDividerPreviewLine;
@property (nonatomic, strong) UIView *pipControlsPill;
@property (nonatomic, strong, nullable) UIVisualEffectView *pipControlsBlurView;
@property (nonatomic, strong, nullable) UIButton *pipSizeButton;
@property (nonatomic, assign) NSInteger pipCorner; // 0=Dưới phải, 1=Trên phải, 2=Trên trái, 3=Dưới trái
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *pipPanGesture;
@property (nonatomic, assign) BOOL isDraggingPip;
@property (nonatomic, assign) CGPoint pipDragStartCenter;
@property (nonatomic, strong) UIView *edgeLeftZone;
@property (nonatomic, strong) UIView *edgeRightZone;
@property (nonatomic, strong) UIButton *nowPlayingPill;
@property (nonatomic, strong) UILabel *hudPill;
@property (nonatomic, strong) UIButton *restorePillButton;
@property (nonatomic, strong) UIView *keyboardOverlayContainer;
@property (nonatomic, strong) UIView *keyboardHostContentView;
@property (nonatomic, strong) UIButton *keyboardDismissButton;
@property (nonatomic, strong) UIButton *keyboardRestoreButton;
@property (nonatomic, strong, nullable) UIView *splashOverlay;

@property (nonatomic, strong, nullable) HBAppPickerOverlay *appPickerOverlay;
@property (nonatomic, strong, nullable) UIView *modalOverlay;

@property (nonatomic, strong, nullable) NSTimer *periodicTimer;
@property (nonatomic, strong) NSDateFormatter *clockFormatter;
@property (nonatomic, assign) CFTimeInterval tripStartTime;
@property (nonatomic, assign) NSInteger currentSpeedKmh;
@property (nonatomic, assign) NSInteger pickingForPaneIndex;
@property (nonatomic, assign) BOOL isCarPlayAttached;
@property (nonatomic, assign) BOOL isMinimized;
@property (nonatomic, assign) BOOL isPrimaryDividerVertical;
@property (nonatomic, assign) BOOL isSecondaryDividerVertical;
@property (nonatomic, assign) CFTimeInterval lastDividerUpdateTime;
@property (nonatomic, assign) CGFloat pendingDividerRatio;
@property (nonatomic, assign) CGFloat pendingSecondaryRatio;
@property (nonatomic, assign) HBLayoutMode previousLayoutBeforeExpand;
@property (nonatomic, assign) NSInteger expandedPaneIndex;
@property (nonatomic, assign) CGFloat edgeStartVal;
@property (nonatomic, assign) BOOL rightEdgeModeDecided;
@property (nonatomic, assign) BOOL rightEdgeInteractiveDrawer;
@property (nonatomic, assign) CGPoint restorePanStartOrigin;
@property (nonatomic, assign) NSInteger shrinkSelectedEdge; // 0=Bottom, 1=Top, 2=Left, 3=Right
@property (nonatomic, weak, nullable) UILabel *shrinkTitleLabel;
@property (nonatomic, weak, nullable) UIButton *shrinkToggleBtn;
@property (nonatomic, weak, nullable) UIButton *shrinkCloseBtn;
@property (nonatomic, weak, nullable) UIScrollView *shrinkBodyScroll;
@property (nonatomic, copy, nullable) NSArray<UIButton *> *shrinkEdgeButtons;
@property (nonatomic, weak, nullable) UISlider *shrinkSlider;
@property (nonatomic, weak, nullable) UIButton *shrinkMinusBtn;
@property (nonatomic, weak, nullable) UIButton *shrinkPlusBtn;
@property (nonatomic, weak, nullable) UILabel *shrinkValueLabel;
@property (nonatomic, weak, nullable) UILabel *shrinkSummaryLabel;
@property (nonatomic, weak, nullable) UIButton *shrinkResetBtn;
@property (nonatomic, weak, nullable) UIButton *shrinkDoneBtn;
@end

@implementation HBDashboardController

+ (instancetype)sharedInstance {
    static HBDashboardController *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[HBDashboardController alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _paneViews = [NSMutableArray arrayWithCapacity:4];
        _recentAppBundleIDs = [NSMutableArray array];
        _pickingForPaneIndex = -1;
        _expandedPaneIndex = -1;
        _previousLayoutBeforeExpand = HBLayoutModeTripleTopMain;
        _tripStartTime = CACurrentMediaTime();

        _clockFormatter = [[NSDateFormatter alloc] init];
        _clockFormatter.dateFormat = @"HH:mm";

        [UIDevice currentDevice].batteryMonitoringEnabled = YES;

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onPreferencesChanged)
                                                     name:HBPreferencesDidChangeNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onSystemMemoryWarning)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(refreshClusterDisplay)
                                                     name:UIDeviceBatteryLevelDidChangeNotification
                                                   object:nil];

        // Giữ nguyên bố cục chia màn hình hiện tại khi YouTube / app video bấm phóng to:
        // video sẽ phóng to gọn ngay bên trong chính ô chia đó (không che mất ô Bản đồ bên cạnh).
        // Nếu người dùng đang chọn bố cục [1] Toàn màn hình thì video tự phóng kín 100% màn hình xe!
        [HBSceneHostManager sharedInstance].onAppRequestedLandscapeFullscreen = nil;
    }
    return self;
}

- (void)handleAppBundleID:(NSString *)bundleID requestedLandscapeFullscreen:(BOOL)wantsFullscreen {
    if (self.isMinimized || bundleID.length == 0) return;
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (wantsFullscreen) {
        if (prefs.layoutMode != HBLayoutModeSingleFull) {
            NSInteger targetIdx = -1;
            for (NSInteger i = 0; i < 4; i++) {
                if ([self.paneViews[i].currentBundleID isEqualToString:bundleID]) {
                    targetIdx = i;
                    break;
                }
            }
            if (targetIdx >= 0) {
                self.previousLayoutBeforeExpand = prefs.layoutMode;
                self.expandedPaneIndex = targetIdx;
                if (targetIdx != 0) [prefs swapPane:0 withPane:targetIdx];
                [self applyLayoutMode:HBLayoutModeSingleFull resetRatio:NO];
            }
        } else {
            // Đã ở chế độ 1 ô -> cập nhật lại frame ngay để full ngang 100%
            [self layoutWorkspaceOnly];
        }
    } else {
        if (prefs.layoutMode == HBLayoutModeSingleFull && self.expandedPaneIndex >= 0) {
            if (self.expandedPaneIndex != 0) [prefs swapPane:0 withPane:self.expandedPaneIndex];
            self.expandedPaneIndex = -1;
            [self applyLayoutMode:self.previousLayoutBeforeExpand resetRatio:NO];
        } else {
            [self layoutWorkspaceOnly];
        }
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_periodicTimer invalidate];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.clipsToBounds = YES;

    _ambientGradientLayer = [CAGradientLayer layer];
    _ambientGradientLayer.startPoint = CGPointMake(0.08, 0.05);
    _ambientGradientLayer.endPoint = CGPointMake(0.92, 0.95);
    [self.view.layer insertSublayer:_ambientGradientLayer atIndex:0];

    // Lớp ảnh nền cá nhân (từ Thư viện ảnh iPhone trong Cài đặt → HoBang)
    _wallpaperImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
    _wallpaperImageView.contentMode = UIViewContentModeScaleAspectFill;
    _wallpaperImageView.clipsToBounds = YES;
    _wallpaperImageView.hidden = YES;
    [self.view addSubview:_wallpaperImageView];

    _wallpaperDimView = [[UIView alloc] initWithFrame:CGRectZero];
    _wallpaperDimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    _wallpaperDimView.userInteractionEnabled = NO;
    _wallpaperDimView.hidden = YES;
    [self.view addSubview:_wallpaperDimView];

    _workspaceView = [[UIView alloc] initWithFrame:CGRectZero];
    [self.view addSubview:_workspaceView];

    for (NSInteger i = 0; i < 4; i++) {
        HBPaneView *pane = [[HBPaneView alloc] initWithPaneIndex:i];
        pane.delegate = self;
        pane.hidden = YES;
        [_workspaceView addSubview:pane];
        [_paneViews addObject:pane];
    }

    _pipPanGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPipPanePan:)];
    _pipPanGesture.delegate = self;
    _pipPanGesture.enabled = NO;
    [_paneViews[1] addGestureRecognizer:_pipPanGesture];

    // Thanh kéo chỉnh tỷ lệ + Chạm đúp để đảo nhanh vị trí 2 ô (Trái <-> Phải)
    _dividerHandle = [[UIView alloc] initWithFrame:CGRectZero];
    _dividerHandle.backgroundColor = [UIColor clearColor];
    _dividerHandle.hidden = YES;
    [_dividerHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDividerPan:)]];
    UITapGestureRecognizer *divDblTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onDividerDoubleTap:)];
    divDblTap.numberOfTapsRequired = 2;
    [_dividerHandle addGestureRecognizer:divDblTap];
    UIView *grip = [[UIView alloc] initWithFrame:CGRectZero];
    grip.tag = 901;
    grip.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.26];
    HBApplyContinuousCorners(grip.layer, 2.25);
    [_dividerHandle addSubview:grip];
    [_workspaceView addSubview:_dividerHandle];

    // Thanh kéo chỉnh tỷ lệ phụ cho bố cục 3 ô & 4 ô + Chạm đúp đảo 2 ô phụ
    _secondaryDividerHandle = [[UIView alloc] initWithFrame:CGRectZero];
    _secondaryDividerHandle.backgroundColor = [UIColor clearColor];
    _secondaryDividerHandle.hidden = YES;
    [_secondaryDividerHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onSecondaryDividerPan:)]];
    UITapGestureRecognizer *secDblTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onSecondaryDividerDoubleTap:)];
    secDblTap.numberOfTapsRequired = 2;
    [_secondaryDividerHandle addGestureRecognizer:secDblTap];
    UIView *secGrip = [[UIView alloc] initWithFrame:CGRectZero];
    secGrip.tag = 902;
    secGrip.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.26];
    HBApplyContinuousCorners(secGrip.layer, 2.25);
    [_secondaryDividerHandle addSubview:secGrip];
    [_workspaceView addSubview:_secondaryDividerHandle];

    _secondaryDividerPreviewLine = [[UIView alloc] initWithFrame:CGRectZero];
    _secondaryDividerPreviewLine.backgroundColor = [UIColor colorWithRed:0.22 green:0.56 blue:0.98 alpha:0.75];
    HBApplyContinuousCorners(_secondaryDividerPreviewLine.layer, 1.5);
    _secondaryDividerPreviewLine.userInteractionEnabled = NO;
    _secondaryDividerPreviewLine.hidden = YES;
    [_workspaceView addSubview:_secondaryDividerPreviewLine];

    // Thanh điều khiển nổi dạng viên thuốc kính mờ cho chế độ PiP (đặt gọn ở mép dưới giữa PiP: Đổi ↔ Cỡ S/M/L ↔ Góc)
    _pipControlsPill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 108.0, 26.0)];
    _pipControlsPill.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.15 alpha:0.66];
    _pipControlsPill.clipsToBounds = YES;
    HBApplyContinuousCorners(_pipControlsPill.layer, 13.0);
    _pipControlsPill.layer.borderWidth = 0.75;
    _pipControlsPill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    _pipControlsPill.hidden = YES;

    _pipControlsBlurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    _pipControlsBlurView.frame = _pipControlsPill.bounds;
    _pipControlsBlurView.userInteractionEnabled = NO;
    [_pipControlsPill addSubview:_pipControlsBlurView];

    UIButton *pipSwapBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    pipSwapBtn.frame = CGRectMake(4.0, 2.0, 32.0, 22.0);
    [pipSwapBtn setTitle:@"⇄" forState:UIControlStateNormal];
    [pipSwapBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    pipSwapBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
    HBApplyContinuousCorners(pipSwapBtn.layer, 11.0);
    pipSwapBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [pipSwapBtn addTarget:self action:@selector(onPipSwapTapped) forControlEvents:UIControlEventTouchUpInside];
    [_pipControlsPill addSubview:pipSwapBtn];

    _pipSizeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _pipSizeButton.frame = CGRectMake(38.0, 2.0, 32.0, 22.0);
    [_pipSizeButton setTitle:@"M" forState:UIControlStateNormal];
    [_pipSizeButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _pipSizeButton.titleLabel.font = [UIFont boldSystemFontOfSize:11.0];
    HBApplyContinuousCorners(_pipSizeButton.layer, 11.0);
    _pipSizeButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [_pipSizeButton addTarget:self action:@selector(onPipSizeTapped) forControlEvents:UIControlEventTouchUpInside];
    [_pipControlsPill addSubview:_pipSizeButton];

    UIButton *pipCornerBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    pipCornerBtn.frame = CGRectMake(72.0, 2.0, 32.0, 22.0);
    [pipCornerBtn setTitle:@"✥" forState:UIControlStateNormal];
    [pipCornerBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    pipCornerBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12.0];
    HBApplyContinuousCorners(pipCornerBtn.layer, 11.0);
    pipCornerBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.10];
    [pipCornerBtn addTarget:self action:@selector(onPipCornerCycleTapped) forControlEvents:UIControlEventTouchUpInside];
    [_pipControlsPill addSubview:pipCornerBtn];
    [_workspaceView addSubview:_pipControlsPill];

    // Thanh preview nhẹ 60fps khi kéo vách ngăn 2 pha (không làm giật app bên trong)
    _dividerPreviewLine = [[UIView alloc] initWithFrame:CGRectZero];
    _dividerPreviewLine.backgroundColor = [UIColor colorWithRed:0.22 green:0.56 blue:0.98 alpha:0.75];
    HBApplyContinuousCorners(_dividerPreviewLine.layer, 1.5);
    _dividerPreviewLine.userInteractionEnabled = NO;
    _dividerPreviewLine.hidden = YES;
    [_workspaceView addSubview:_dividerPreviewLine];

    // Vùng cử chỉ không cần nhìn: mép trái (Độ sáng) & mép phải (Âm lượng)
    _edgeLeftZone = [[UIView alloc] initWithFrame:CGRectZero];
    _edgeLeftZone.backgroundColor = [UIColor clearColor];
    [_edgeLeftZone addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onEdgeLeftPan:)]];
    [_workspaceView addSubview:_edgeLeftZone];

    _edgeRightZone = [[UIView alloc] initWithFrame:CGRectZero];
    _edgeRightZone.backgroundColor = [UIColor clearColor];
    [_edgeRightZone addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onEdgeRightPan:)]];
    [_workspaceView addSubview:_edgeRightZone];

    // Thanh Now Playing Mini gọn ở mép dưới
    _nowPlayingPill = [UIButton buttonWithType:UIButtonTypeCustom];
    _nowPlayingPill.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.15 alpha:0.82];
    [_nowPlayingPill setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _nowPlayingPill.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    _nowPlayingPill.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _nowPlayingPill.contentEdgeInsets = UIEdgeInsetsMake(4, 12, 4, 12);
    HBApplyContinuousCorners(_nowPlayingPill.layer, 13.0);
    _nowPlayingPill.layer.borderWidth = 0.75;
    _nowPlayingPill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.14].CGColor;
    _nowPlayingPill.hidden = YES;
    [_nowPlayingPill addTarget:self action:@selector(onNowPlayingTapped) forControlEvents:UIControlEventTouchUpInside];
    [_workspaceView addSubview:_nowPlayingPill];

    // HUD Pill nổi giữa màn hình (tỷ lệ chia %, độ sáng, âm lượng)
    _hudPill = [[UILabel alloc] initWithFrame:CGRectZero];
    _hudPill.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.88];
    _hudPill.textColor = [UIColor whiteColor];
    _hudPill.font = [UIFont boldSystemFontOfSize:12.5];
    _hudPill.textAlignment = NSTextAlignmentCenter;
    HBApplyContinuousCorners(_hudPill.layer, 16.0);
    _hudPill.layer.borderWidth = 0.75;
    _hudPill.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    _hudPill.clipsToBounds = YES;
    _hudPill.hidden = YES;
    [_workspaceView addSubview:_hudPill];

    // Thanh Dock + Cử chỉ vuốt từ PHẢI sang TRÁI (←) để hiện tất cả ứng dụng!
    _dockBar = [[HBDockBar alloc] initWithFrame:CGRectZero];
    _dockBar.delegate = self;
    UISwipeGestureRecognizer *dockSwipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipeLeftForAllApps:)];
    dockSwipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    [_dockBar addGestureRecognizer:dockSwipeLeft];
    [self.view addSubview:_dockBar];

    // Tay nắm cạnh mở thanh Dock khi bật chế độ Tự ẩn Dock (chạm hoặc vuốt vào để trượt Dock ra 5-10s)
    _dockRevealHandle = [[UIView alloc] initWithFrame:CGRectZero];
    _dockRevealHandle.backgroundColor = [UIColor clearColor];
    _dockRevealHandle.hidden = YES;
    UIView *handlePill = [[UIView alloc] initWithFrame:CGRectZero];
    handlePill.tag = 903;
    handlePill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.42];
    HBApplyContinuousCorners(handlePill.layer, 2.5);
    [_dockRevealHandle addSubview:handlePill];
    [_dockRevealHandle addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onDockRevealTriggered)]];
    [_dockRevealHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onDockRevealPan:)]];
    [self.view addSubview:_dockRevealHandle];

    // Khung chứa Bàn phím iOS (com.apple.InputUI) cho iOS 16-18 khi gõ chữ trên CarPlay
    _keyboardOverlayContainer = [[UIView alloc] initWithFrame:CGRectZero];
    _keyboardOverlayContainer.backgroundColor = [UIColor clearColor];
    _keyboardOverlayContainer.clipsToBounds = YES;
    _keyboardOverlayContainer.hidden = YES;
    _keyboardHostContentView = [[UIView alloc] initWithFrame:CGRectZero];
    _keyboardHostContentView.backgroundColor = [UIColor clearColor];
    _keyboardHostContentView.clipsToBounds = YES;
    [_keyboardOverlayContainer addSubview:_keyboardHostContentView];

    _keyboardDismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_keyboardDismissButton setTitle:@"⌨ ✕" forState:UIControlStateNormal];
    [_keyboardDismissButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _keyboardDismissButton.titleLabel.font = [UIFont boldSystemFontOfSize:11.0];
    _keyboardDismissButton.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.16 alpha:0.88];
    _keyboardDismissButton.layer.cornerRadius = 11.0;
    _keyboardDismissButton.layer.borderWidth = 0.8;
    _keyboardDismissButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.28].CGColor;
    [_keyboardDismissButton addTarget:self action:@selector(onDismissKeyboardOverlay) forControlEvents:UIControlEventTouchUpInside];
    [_keyboardOverlayContainer addSubview:_keyboardDismissButton];
    [self.view addSubview:_keyboardOverlayContainer];

    _keyboardRestoreButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_keyboardRestoreButton setTitle:@"⌨" forState:UIControlStateNormal];
    [_keyboardRestoreButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _keyboardRestoreButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
    _keyboardRestoreButton.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.16 alpha:0.86];
    _keyboardRestoreButton.layer.cornerRadius = 13.0;
    _keyboardRestoreButton.layer.borderWidth = 0.8;
    _keyboardRestoreButton.layer.borderColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.75].CGColor;
    _keyboardRestoreButton.hidden = YES;
    [_keyboardRestoreButton addTarget:self action:@selector(onRestoreKeyboardOverlay) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_keyboardRestoreButton];

    [[HBSceneHostManager sharedInstance] setKeyboardContainerView:_keyboardHostContentView];
    __weak typeof(self) weakSelfKb = self;
    [HBSceneHostManager sharedInstance].onKeyboardVisibilityChanged = ^(BOOL visible) {
        [weakSelfKb updateKeyboardOverlayVisibility:visible];
    };

    UISwipeGestureRecognizer *viewSwipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(onSwipeLeftForAllApps:)];
    viewSwipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    [self.view addGestureRecognizer:viewSwipeLeft];

    // Nút tròn nổi mang logo riêng Louhoang288 khi thu nhỏ về CarPlay gốc
    _restorePillButton = [UIButton buttonWithType:UIButtonTypeCustom];
    NSData *pillIconData = [NSData dataWithBytesNoCopy:(void *)kHBIconPNGBytes length:kHBIconPNGSize freeWhenDone:NO];
    UIImage *pillImg = [[UIImage imageWithData:pillIconData] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    if (pillImg) {
        [_restorePillButton setImage:pillImg forState:UIControlStateNormal];
        _restorePillButton.imageView.contentMode = UIViewContentModeScaleAspectFit;
        _restorePillButton.contentEdgeInsets = UIEdgeInsetsMake(2.0, 2.0, 2.0, 2.0);
    } else {
        [_restorePillButton setTitle:@"LH" forState:UIControlStateNormal];
        [_restorePillButton setTitleColor:[UIColor colorWithRed:0.40 green:0.84 blue:1.00 alpha:1.0] forState:UIControlStateNormal];
        _restorePillButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
    }
    _restorePillButton.backgroundColor = [UIColor colorWithRed:0.03 green:0.06 blue:0.12 alpha:0.96];
    _restorePillButton.layer.cornerRadius = 14.0;
    _restorePillButton.layer.borderWidth = 1.2;
    _restorePillButton.layer.borderColor = [UIColor colorWithRed:0.35 green:0.78 blue:1.00 alpha:0.75].CGColor;
    _restorePillButton.clipsToBounds = YES;
    _restorePillButton.hidden = YES;
    [_restorePillButton addTarget:self action:@selector(onRestorePillTapped) forControlEvents:UIControlEventTouchUpInside];
    [_restorePillButton addTarget:self action:@selector(onRestorePillTouchDown) forControlEvents:UIControlEventTouchDown];
    [_restorePillButton addTarget:self action:@selector(onRestorePillTouchUp) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [_restorePillButton addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onRestorePillPan:)]];
    [self.view addSubview:_restorePillButton];
}

#pragma mark - CarPlay Splash Screen (Bắt buộc 6 giây • Logo thương hiệu + hiệu ứng tải vào ứng dụng)

- (void)showSplashOverlay {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (self.splashOverlay) [self.splashOverlay removeFromSuperview];

    UIView *splash = [[UIView alloc] initWithFrame:self.view.bounds];
    splash.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    splash.backgroundColor = [UIColor colorWithRed:0.02 green:0.04 blue:0.09 alpha:1.0];
    splash.userInteractionEnabled = YES;

    CGFloat w = splash.bounds.size.width;
    CGFloat h = splash.bounds.size.height;
    CGFloat cx = w * 0.5;
    CGFloat cy = h * 0.5;

    NSData *logoData = [NSData dataWithBytesNoCopy:(void *)kHBLogoPNGBytes length:kHBLogoPNGSize freeWhenDone:NO];
    UIImage *logoImg = [UIImage imageWithData:logoData];
    CGFloat logoSide = MIN(MIN(w * 0.42, h * 0.36), 156.0);

    UIImageView *logoIV = nil;
    if (logoImg) {
        logoIV = [[UIImageView alloc] initWithImage:logoImg];
        logoIV.contentMode = UIViewContentModeScaleAspectFit;
        logoIV.frame = CGRectMake(cx - logoSide * 0.5, cy - logoSide * 0.5 - 42.0, logoSide, logoSide);
        [splash addSubview:logoIV];
    }

    // Thương hiệu cá nhân hóa & lời chào riêng của Louhoang288
    CGFloat titleY = cy + logoSide * 0.5 - 28.0;
    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(20.0, titleY, w - 40.0, 28.0)];
    sub.textAlignment = NSTextAlignmentCenter;
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:@"LUX A2.0 • LOUHOANG288"];
    [attr addAttribute:NSKernAttributeName value:@(4.2) range:NSMakeRange(0, attr.length)];
    [attr addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:19.0 weight:UIFontWeightBold] range:NSMakeRange(0, attr.length)];
    [attr addAttribute:NSForegroundColorAttributeName value:[UIColor colorWithRed:0.78 green:0.93 blue:1.00 alpha:1.0] range:NSMakeRange(0, attr.length)];
    sub.attributedText = attr;
    [splash addSubview:sub];

    // Thanh tiến trình cyan-violet hợp tông logo
    CGFloat barW = MIN(260.0, w * 0.44);
    CGFloat barH = 5.0;
    CGFloat barY = titleY + 36.0;
    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(cx - barW * 0.5, barY, barW, barH)];
    track.backgroundColor = [UIColor colorWithRed:0.20 green:0.55 blue:0.98 alpha:0.22];
    track.layer.cornerRadius = barH * 0.5;
    track.layer.borderWidth = 0.5;
    track.layer.borderColor = [UIColor colorWithRed:0.42 green:0.78 blue:1.00 alpha:0.42].CGColor;
    track.clipsToBounds = YES;
    [splash addSubview:track];

    UIView *fill = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 8.0, barH)];
    fill.backgroundColor = [UIColor colorWithRed:0.22 green:0.74 blue:0.98 alpha:1.0];
    fill.layer.cornerRadius = barH * 0.5;
    fill.clipsToBounds = YES;
    [track addSubview:fill];

    UILabel *loadLabel = [[UILabel alloc] initWithFrame:CGRectMake(20.0, barY + 11.0, w - 40.0, 20.0)];
    loadLabel.textAlignment = NSTextAlignmentCenter;
    loadLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    loadLabel.textColor = [UIColor colorWithRed:0.72 green:0.86 blue:0.98 alpha:0.95];
    loadLabel.text = HBStr(@"Xin chào Louhoang288 • Chúc bạn lái xe an toàn", @"Welcome Louhoang288 • Drive Safe");
    [splash addSubview:loadLabel];

    if (!prefs.effectiveReduceMotion) {
        if (logoIV) {
            logoIV.alpha = 0.0;
            logoIV.transform = CGAffineTransformMakeScale(0.92, 0.92);
        }
        sub.alpha = 0.0;
        [UIView animateWithDuration:0.52 delay:0.05 usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
            if (logoIV) {
                logoIV.alpha = 1.0;
                logoIV.transform = CGAffineTransformIdentity;
            }
            sub.alpha = 1.0;
        } completion:nil];

        CAGradientLayer *shimmer = [CAGradientLayer layer];
        shimmer.frame = CGRectMake(0, 0, barW, barH);
        shimmer.startPoint = CGPointMake(0.0, 0.5);
        shimmer.endPoint = CGPointMake(1.0, 0.5);
        shimmer.colors = @[
            (id)[UIColor colorWithRed:0.15 green:0.65 blue:1.00 alpha:0.25].CGColor,
            (id)[UIColor colorWithRed:0.75 green:0.95 blue:1.00 alpha:1.00].CGColor,
            (id)[UIColor colorWithRed:0.58 green:0.35 blue:0.98 alpha:0.30].CGColor
        ];
        shimmer.locations = @[@(-0.4), @(-0.2), @(0.0)];
        [fill.layer addSublayer:shimmer];

        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"locations"];
        anim.fromValue = @[@(-0.4), @(-0.2), @(0.0)];
        anim.toValue = @[@(1.0), @(1.2), @(1.4)];
        anim.duration = 1.25;
        anim.repeatCount = HUGE_VALF;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [shimmer addAnimation:anim forKey:@"hbCyanShimmer"];
    }

    self.splashOverlay = splash;
    [self.view addSubview:splash];

    __weak typeof(self) weakSelf = self;
    __weak UIView *weakSplash = splash;
    __weak UIView *weakFill = fill;
    __weak UILabel *weakLoadLabel = loadLabel;

    void (^animateProgressTo)(CGFloat pct, NSTimeInterval dur, NSString *status) = ^(CGFloat pct, NSTimeInterval dur, NSString *status) {
        if (!weakSelf || !weakSplash || weakSelf.splashOverlay != weakSplash) return;
        weakLoadLabel.text = status;
        CGRect f = weakFill.frame;
        f.size.width = MAX(8.0, floor(barW * pct));
        if (prefs.effectiveReduceMotion) {
            weakFill.frame = f;
        } else {
            [UIView animateWithDuration:dur delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
                weakFill.frame = f;
            } completion:nil];
        }
    };

    animateProgressTo(0.35, 0.9, HBStr(@"Xin chào Louhoang288 • Chúc bạn lái xe an toàn", @"Welcome Louhoang288 • Drive Safe"));

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        animateProgressTo(0.72, 1.1, HBStr(@"Đang kết nối Lux A2.0 • 3 ô & PiP sẵn sàng...", @"Connecting Lux A2.0 • 3-Pane & PiP ready..."));
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        animateProgressTo(1.00, 0.7, HBStr(@"Sẵn sàng đồng hành cùng Louhoang288 ✓", @"Ready for Louhoang288 ✓"));
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakSelf && weakSplash && weakSelf.splashOverlay == weakSplash) {
            [weakSelf dismissSplash];
        }
    });
}

- (void)dismissSplash {
    if (!self.splashOverlay) return;
    UIView *sp = self.splashOverlay;
    self.splashOverlay = nil;
    if ([HBPreferences sharedInstance].effectiveReduceMotion) {
        [sp removeFromSuperview];
    } else {
        [UIView animateWithDuration:0.55 animations:^{
            sp.alpha = 0.0;
        } completion:^(BOOL finished) {
            [sp removeFromSuperview];
        }];
    }
}

#pragma mark - CarPlay Safe Viewport & Attach / Detach

- (CGRect)effectiveCarViewportFrame {
    CGRect full = (self.fullCarBounds.size.width > 100.0 && self.fullCarBounds.size.height > 100.0)
        ? CGRectMake(0, 0, self.fullCarBounds.size.width, self.fullCarBounds.size.height)
        : CGRectMake(0, 0, 800.0, 480.0);
    UIEdgeInsets ins = [[HBPreferences sharedInstance] effectiveScreenShrinkInsetsForSize:full.size];
    CGFloat w = MAX(240.0, full.size.width - ins.left - ins.right);
    CGFloat h = MAX(160.0, full.size.height - ins.top - ins.bottom);
    return CGRectMake(ins.left, ins.top, w, h);
}

- (void)applyEffectiveCarViewportFrame {
    if (!self.overlayWindow) return;
    CGRect eff = [self effectiveCarViewportFrame];
    if (self.isMinimized) {
        if (![self.overlayWindow isKindOfClass:[HBDashboardWindow class]] && eff.size.width > 100.0) {
            self.overlayWindow.frame = CGRectMake(CGRectGetMaxX(eff) - 56.0, eff.origin.y + 12.0, 48.0, 48.0);
            self.restorePillButton.frame = CGRectMake(2.0, 2.0, 44.0, 44.0);
        } else {
            self.overlayWindow.frame = eff;
            if ([self.overlayWindow isKindOfClass:[HBDashboardWindow class]]) {
                ((HBDashboardWindow *)self.overlayWindow).activeHitBounds = self.overlayWindow.bounds;
            }
            self.restorePillButton.frame = CGRectMake(eff.size.width - 56.0, 12.0, 44.0, 44.0);
        }
        return;
    }

    if (!CGRectEqualToRect(self.overlayWindow.frame, eff)) {
        self.overlayWindow.frame = eff;
    }
    if ([self.overlayWindow isKindOfClass:[HBDashboardWindow class]]) {
        ((HBDashboardWindow *)self.overlayWindow).activeHitBounds = self.overlayWindow.bounds;
    }
}

- (void)attachToCarScreen:(UIScreen *)carScreen {
    if (!carScreen || carScreen == [UIScreen mainScreen]) return;
    FBSDisplayConfiguration *cfg = [carScreen respondsToSelector:@selector(displayConfiguration)] ? [carScreen displayConfiguration] : nil;
    [self attachToCarDisplayConfig:cfg carScreen:carScreen];
}

- (void)attachToCarDisplayConfig:(nullable FBSDisplayConfiguration *)displayConfig carScreen:(nullable UIScreen *)carScreen {
    if (!displayConfig && (!carScreen || carScreen == [UIScreen mainScreen])) return;
    HBPreferences *prefs = [HBPreferences sharedInstance];
    [prefs reload];
    if (!prefs.enabled) return;

    @try {
        CGRect targetBounds = CGRectZero;
        if (displayConfig && displayConfig.bounds.size.width > 100.0 && displayConfig.bounds.size.height > 100.0) {
            targetBounds = displayConfig.bounds;
        } else if (carScreen && carScreen.bounds.size.width > 100.0 && carScreen.bounds.size.height > 100.0) {
            targetBounds = carScreen.bounds;
        } else {
            targetBounds = CGRectMake(0, 0, 800.0, 480.0);
        }

        // Chống các sự kiện CarPlay kết nối trùng (FBDisplayManager + CARSessionStatus + UIScreen + Notification)
        // khởi động lại màn hình chào 6 giây hoặc reset tốc độ/thời gian chuyến đi khi đã gắn sẵn!
        if (self.isCarPlayAttached && self.overlayWindow) {
            if (displayConfig) {
                self.carDisplayConfig = displayConfig;
                [[HBSceneHostManager sharedInstance] updateCarDisplayConfiguration:displayConfig];
            }
            if (carScreen) self.carScreen = carScreen;
            CGRect newFull = CGRectMake(0, 0, targetBounds.size.width, targetBounds.size.height);
            if (!CGRectEqualToRect(self.fullCarBounds, newFull)) {
                self.fullCarBounds = newFull;
                [self applyEffectiveCarViewportFrame];
                if (!self.isMinimized) [self layoutWorkspaceOnly];
            }
            return;
        }

        self.isCarPlayAttached = YES;
        self.carDisplayConfig = displayConfig;
        self.carScreen = carScreen;
        self.tripStartTime = CACurrentMediaTime();
        self.currentSpeedKmh = 0;
        [[HBDriverAssist sharedInstance] exitDeepSleep];

        if (displayConfig) {
            [[HBSceneHostManager sharedInstance] updateCarDisplayConfiguration:displayConfig];
        } else if (carScreen && [carScreen respondsToSelector:@selector(displayConfiguration)]) {
            [[HBSceneHostManager sharedInstance] updateCarDisplayConfiguration:[carScreen displayConfiguration]];
        }

        self.fullCarBounds = CGRectMake(0, 0, targetBounds.size.width, targetBounds.size.height);

        if (!self.overlayWindow) {
            UIWindow *win = nil;

            // 1. Ưu tiên UIRootSceneWindow trên SpringBoard (chuẩn CarPlayEnable — nổi trên CarPlayApp + nhận cảm ứng đầy đủ)
            Class rootSceneWinCls = objc_getClass("UIRootSceneWindow");
            SEL initDispSel = NSSelectorFromString(@"initWithDisplayConfiguration:");
            if (rootSceneWinCls && displayConfig && [rootSceneWinCls instancesRespondToSelector:initDispSel]) {
                @try {
                    win = ((UIWindow *(*)(id, SEL, id))objc_msgSend)([rootSceneWinCls alloc], initDispSel, displayConfig);
                } @catch (NSException *e) {
                    win = nil;
                }
            }

            // 2. Fallback qua UIWindowScene nếu có
            if (!win && carScreen) {
                for (UIScene *cs in [UIApplication sharedApplication].connectedScenes) {
                    if ([cs isKindOfClass:[UIWindowScene class]] && ((UIWindowScene *)cs).screen == carScreen) {
                        win = [[HBDashboardWindow alloc] initWithWindowScene:(UIWindowScene *)cs];
                        break;
                    }
                }
            }

            // 3. Fallback qua HBDashboardWindow gắn trực tiếp screen
            if (!win && carScreen) {
                HBDashboardWindow *hbWin = [[HBDashboardWindow alloc] initWithFrame:self.fullCarBounds];
                hbWin.screen = carScreen;
                win = hbWin;
            }

            if (!win) return;

            CGRect eff = [self effectiveCarViewportFrame];
            win.frame = eff;
            win.clipsToBounds = YES;
            win.windowLevel = 2000.0;
            win.backgroundColor = [UIColor clearColor];
            win.rootViewController = self;
            if ([win isKindOfClass:[HBDashboardWindow class]]) {
                ((HBDashboardWindow *)win).restorePillButton = self.restorePillButton;
                ((HBDashboardWindow *)win).activeHitBounds = win.bounds;
            }
            self.overlayWindow = win;
        } else {
            [self applyEffectiveCarViewportFrame];
        }

        self.overlayWindow.hidden = NO;
        if ([self.overlayWindow isKindOfClass:[HBDashboardWindow class]]) {
            ((HBDashboardWindow *)self.overlayWindow).restorePillButton = self.restorePillButton;
            ((HBDashboardWindow *)self.overlayWindow).activeHitBounds = self.overlayWindow.bounds;
        }
        CGRect effAttach = [self effectiveCarViewportFrame];
        self.restorePillButton.frame = CGRectMake(effAttach.size.width - 56.0, 12.0, 44.0, 44.0);

        // Bắt đầu theo dõi GPS tốc độ + Đồng hồ + Now Playing + Watchdog RAM
        [self startLiveTelemetry];

        if (prefs.autoLaunchOnCarPlay) {
            [self setMinimized:NO];
            [self showSplashOverlay];
        } else {
            [self setMinimized:YES];
        }
    } @catch (NSException *e) {
        NSLog(@"[HoBang] attachToCarDisplayConfig exception: %@", e);
    }
}

- (void)detachFromCarScreen {
    if (!self.isCarPlayAttached && !self.overlayWindow && !self.carDisplayConfig && !self.carScreen) {
        return;
    }
    self.isCarPlayAttached = NO;

    HBPreferences *prefs = [HBPreferences sharedInstance];
    [prefs reload];
    HBDriverAssist *assist = [HBDriverAssist sharedInstance];

    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [self.periodicTimer invalidate];
    self.periodicTimer = nil;

    // Tắt đo tốc độ và tự ghim vị trí đỗ xe nguyên tử (không hủy tiến trình GPS giữa chừng khi nhiều sự kiện disconnect cùng bắn)
    [assist stopSpeedMonitoringWithAutoParkingPin:prefs.autoParkingPinEnabled];

    [[HBSceneHostManager sharedInstance] detachAllApps];
    [[HBSceneHostManager sharedInstance] updateCarDisplayConfiguration:nil];

    if (prefs.deepSleepEnabled) {
        [assist enterDeepSleep];
    }

    [self dismissOverlays];
    [self dismissSplash];
    if (self.overlayWindow) {
        self.overlayWindow.hidden = YES;
        self.overlayWindow.rootViewController = nil;
        self.overlayWindow = nil;
    }
    self.carScreen = nil;
    self.carDisplayConfig = nil;
}

- (void)startLiveTelemetry {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    __weak typeof(self) weakSelf = self;
    if (prefs.showGPSSpeed || prefs.autoParkingPinEnabled) {
        [[HBDriverAssist sharedInstance] startSpeedMonitoringWithUpdate:^(NSInteger kmh) {
            weakSelf.currentSpeedKmh = kmh;
            [weakSelf refreshClusterDisplay];
        }];
    }

    [self.periodicTimer invalidate];
    self.periodicTimer = [NSTimer scheduledTimerWithTimeInterval:2.5 repeats:YES block:^(NSTimer *timer) {
        if (!weakSelf) return;
        [weakSelf refreshClusterDisplay];
        if (!weakSelf.isMinimized) {
            [weakSelf refreshNowPlaying];
            [weakSelf refreshMediaWidgetPanes];
        }
        [weakSelf checkWatchdogRAM];
    }];
    [self refreshClusterDisplay];
    [self refreshNowPlaying];
    [self refreshMediaWidgetPanes];
}

- (void)refreshClusterDisplay {
    NSString *clock = [self.clockFormatter stringFromDate:[NSDate date]];
    float battLevel = [UIDevice currentDevice].batteryLevel;
    NSInteger battPct = (battLevel >= 0) ? (NSInteger)llround(battLevel * 100.0) : 100;
    BOOL hot = [[HBDriverAssist sharedInstance] isDeviceOverheating];
    NSString *battStr = hot ? [NSString stringWithFormat:HBStr(@"%ld%% • NÓNG", @"%ld%% • HOT"), (long)battPct] : [NSString stringWithFormat:@"%ld%%", (long)battPct];

    NSInteger elapsedMin = (NSInteger)((CACurrentMediaTime() - self.tripStartTime) / 60.0);
    NSString *tripStr = [NSString stringWithFormat:@"%02ld:%02ld", (long)(elapsedMin / 60), (long)(elapsedMin % 60)];

    [self.dockBar updateClock:clock speedKmh:self.currentSpeedKmh batteryText:battStr overheating:hot tripText:tripStr];
}

- (void)refreshNowPlaying {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.showNowPlayingBar) {
        self.nowPlayingPill.hidden = YES;
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[HBDriverAssist sharedInstance] fetchNowPlayingTitle:^(NSString * _Nullable text) {
        if (text.length > 0 && !weakSelf.isMinimized) {
            BOOL wasHidden = weakSelf.nowPlayingPill.hidden;
            [weakSelf.nowPlayingPill setTitle:text forState:UIControlStateNormal];
            [weakSelf.nowPlayingPill sizeToFit];
            CGFloat pw = MIN(weakSelf.workspaceView.bounds.size.width - 24.0, weakSelf.nowPlayingPill.bounds.size.width + 12.0);
            weakSelf.nowPlayingPill.frame = CGRectMake(
                (weakSelf.workspaceView.bounds.size.width - pw) * 0.5,
                weakSelf.workspaceView.bounds.size.height - 28.0,
                pw, 24.0
            );
            weakSelf.nowPlayingPill.hidden = NO;
            [weakSelf.workspaceView bringSubviewToFront:weakSelf.nowPlayingPill];
            if (wasHidden) [weakSelf layoutWorkspaceOnly];
        } else {
            BOOL wasVisible = !weakSelf.nowPlayingPill.hidden;
            weakSelf.nowPlayingPill.hidden = YES;
            if (wasVisible) [weakSelf layoutWorkspaceOnly];
        }
    }];
}

- (void)refreshMediaWidgetPanes {
    if (self.isMinimized) return;
    BOOL hasWidget = NO;
    for (HBPaneView *pane in self.paneViews) {
        if (!pane.hidden && [pane.currentBundleID isEqualToString:kHBMediaWidgetBundleID]) {
            hasWidget = YES;
            break;
        }
    }
    if (!hasWidget) return;
    __weak typeof(self) weakSelf = self;
    [[HBDriverAssist sharedInstance] fetchNowPlayingMetadata:^(NSDictionary * _Nullable metadata) {
        for (HBPaneView *pane in weakSelf.paneViews) {
            if (!pane.hidden && [pane.currentBundleID isEqualToString:kHBMediaWidgetBundleID]) {
                [pane updateMediaWidgetMetadata:metadata];
            }
        }
    }];
}

- (void)updateDockActiveIndicators {
    NSMutableArray<NSString *> *activeIDs = [NSMutableArray arrayWithCapacity:4];
    for (HBPaneView *pane in self.paneViews) {
        if (!pane.hidden && pane.currentBundleID.length > 0) {
            [activeIDs addObject:pane.currentBundleID];
        }
    }
    [self.dockBar updateActiveBundleIDs:activeIDs];
}

- (void)checkWatchdogRAM {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.antiFreezeWatchdog) return;
    NSUInteger freeMB = [[HBDriverAssist sharedInstance] availableMemoryMB];
    if (freeMB > 0 && freeMB < 140) {
        [self handleMemoryWarning];
    }
}

- (void)showHudMessage:(NSString *)text {
    self.hudPill.text = text;
    [self.hudPill sizeToFit];
    CGFloat w = MAX(120.0, self.hudPill.bounds.size.width + 28.0);
    self.hudPill.frame = CGRectMake(
        (self.workspaceView.bounds.size.width - w) * 0.5,
        (self.workspaceView.bounds.size.height - 32.0) * 0.5,
        w, 32.0
    );
    self.hudPill.hidden = NO;
    [self.workspaceView bringSubviewToFront:self.hudPill];

    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideHudMessage) object:nil];
    [self performSelector:@selector(hideHudMessage) withObject:nil afterDelay:1.4];
}

- (void)hideHudMessage {
    self.hudPill.hidden = YES;
}

- (void)toggleOverlayVisibility {
    if (!self.overlayWindow) return;
    [self setMinimized:!self.isMinimized];
}

- (void)setMinimized:(BOOL)minimized {
    self.isMinimized = minimized;
    for (HBPaneView *p in self.paneViews) {
        [p setClockPaused:minimized];
    }
    if ([self.overlayWindow isKindOfClass:[HBDashboardWindow class]]) {
        ((HBDashboardWindow *)self.overlayWindow).minimizedMode = minimized;
    }
    if (minimized) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideAutoHideDock) object:nil];
        [self dismissOverlays];
        self.view.backgroundColor = [UIColor clearColor];
        self.wallpaperImageView.hidden = YES;
        self.wallpaperDimView.hidden = YES;
        self.workspaceView.hidden = YES;
        self.dockBar.hidden = YES;
        self.dockRevealHandle.hidden = YES;
        self.keyboardOverlayContainer.hidden = YES;
        self.keyboardRestoreButton.hidden = YES;
        self.restorePillButton.hidden = NO;
        // Thu nhỏ cửa sổ UIRootSceneWindow đúng bằng nút HB để chạm xuyên xuống CarPlay gốc mượt 100%
        CGRect eff = [self effectiveCarViewportFrame];
        if (![self.overlayWindow isKindOfClass:[HBDashboardWindow class]] && eff.size.width > 100.0) {
            self.overlayWindow.frame = CGRectMake(CGRectGetMaxX(eff) - 56.0, eff.origin.y + 12.0, 48.0, 48.0);
            self.restorePillButton.frame = CGRectMake(2.0, 2.0, 44.0, 44.0);
        } else {
            self.restorePillButton.frame = CGRectMake(eff.size.width - 56.0, 12.0, 44.0, 44.0);
        }
        if ([HBPreferences sharedInstance].isLowRAMOptimizationActive) {
            [[HBSceneHostManager sharedInstance] detachAllApps];
        } else {
            // Đóng băng scene nền khi ẩn về CarPlay gốc -> giảm 35-50% GPU & nhiệt độ máy
            [[HBSceneHostManager sharedInstance] setAllScenesPaused:YES];
        }
        self.restorePillButton.alpha = 1.0;
        [self scheduleRestorePillAutoDim];
    } else {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(dimRestorePillIfMinimized) object:nil];
        self.restorePillButton.alpha = 1.0;
        [self applyEffectiveCarViewportFrame];
        self.workspaceView.hidden = NO;
        self.dockBar.hidden = ![HBPreferences sharedInstance].showDockBar;
        self.restorePillButton.hidden = YES;
        if ([self.overlayWindow isKindOfClass:[HBDashboardWindow class]]) {
            [self.overlayWindow makeKeyWindow];
        }
        [[HBSceneHostManager sharedInstance] setAllScenesPaused:NO];
        [self refreshDashboardLayoutAndScenes];
    }
}

- (void)scheduleRestorePillAutoDim {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(dimRestorePillIfMinimized) object:nil];
    [self performSelector:@selector(dimRestorePillIfMinimized) withObject:nil afterDelay:4.0];
}

- (void)dimRestorePillIfMinimized {
    if (!self.isMinimized || self.restorePillButton.hidden) return;
    if ([HBPreferences sharedInstance].effectiveReduceMotion) {
        self.restorePillButton.alpha = 0.62;
        return;
    }
    [UIView animateWithDuration:0.35 animations:^{
        self.restorePillButton.alpha = 0.62;
    }];
}

- (void)onRestorePillTouchDown {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(dimRestorePillIfMinimized) object:nil];
    self.restorePillButton.alpha = 1.0;
    if ([HBPreferences sharedInstance].effectiveReduceMotion) return;
    [UIView animateWithDuration:0.10 animations:^{
        self.restorePillButton.transform = CGAffineTransformMakeScale(0.90, 0.90);
    }];
}

- (void)onRestorePillTouchUp {
    if ([HBPreferences sharedInstance].effectiveReduceMotion) return;
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.65 initialSpringVelocity:0.8 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.restorePillButton.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)onPreferencesChanged {
    if (!self.overlayWindow) return;
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.enabled) { [self detachFromCarScreen]; return; }
    [self applyEffectiveCarViewportFrame];
    if (prefs.showGPSSpeed || prefs.autoParkingPinEnabled) {
        __weak typeof(self) weakSelf = self;
        [[HBDriverAssist sharedInstance] startSpeedMonitoringWithUpdate:^(NSInteger kmh) {
            weakSelf.currentSpeedKmh = kmh;
            [weakSelf refreshClusterDisplay];
        }];
    } else {
        [[HBDriverAssist sharedInstance] stopSpeedMonitoring];
    }
    if (!self.isMinimized) [self refreshDashboardLayoutAndScenes];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.isMinimized) [self layoutWorkspaceOnly];
}

- (void)layoutWorkspaceOnly {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    HBThemePalette *pal = [prefs currentPalette];
    CGRect bounds = self.view.bounds;
    if (bounds.size.width < 10 || bounds.size.height < 10) return;

    UIImage *wallpaperImg = [prefs loadCustomWallpaperImageForTargetSize:bounds.size];
    BOOL hasWallpaper = (wallpaperImg != nil);
    self.wallpaperImageView.frame = bounds;
    self.wallpaperDimView.frame = bounds;
    if (hasWallpaper) {
        self.ambientGradientLayer.hidden = YES;
        self.wallpaperImageView.image = wallpaperImg;
        self.wallpaperImageView.hidden = NO;
        self.wallpaperDimView.hidden = NO;
        CGFloat dimAlpha = prefs.hasActiveCustomWallpaper ? ((CGFloat)prefs.wallpaperDimLevel / 100.0) : 0.16;
        self.wallpaperDimView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:dimAlpha];
        self.view.backgroundColor = pal.bg;
        self.workspaceView.backgroundColor = [UIColor clearColor];
    } else {
        self.wallpaperImageView.image = nil;
        self.wallpaperImageView.hidden = YES;
        self.wallpaperDimView.hidden = YES;
        self.view.backgroundColor = pal.bg;
        if (!prefs.isLowRAMOptimizationActive) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            self.ambientGradientLayer.hidden = NO;
            self.ambientGradientLayer.frame = bounds;
            if (pal.isLight) {
                self.ambientGradientLayer.colors = @[
                    (id)[UIColor colorWithRed:0.92 green:0.94 blue:0.97 alpha:1.0].CGColor,
                    (id)[UIColor colorWithRed:0.86 green:0.90 blue:0.95 alpha:1.0].CGColor
                ];
            } else {
                // Deep OLED Midnight Slate harmonizing with VinFast Lux A2.0 glossy screen
                self.ambientGradientLayer.colors = @[
                    (id)[UIColor colorWithRed:0.015 green:0.025 blue:0.055 alpha:1.0].CGColor,
                    (id)[UIColor colorWithRed:0.030 green:0.068 blue:0.145 alpha:1.0].CGColor,
                    (id)[UIColor colorWithRed:0.018 green:0.035 blue:0.080 alpha:1.0].CGColor
                ];
            }
            [CATransaction commit];
            self.workspaceView.backgroundColor = [UIColor clearColor];
        } else {
            self.ambientGradientLayer.hidden = YES;
            self.workspaceView.backgroundColor = pal.bg;
        }
    }

    BOOL fullScreen = prefs.fullScreenSplit;
    CGFloat mult = prefs.uiScaleMultiplier;
    // Dock nổi dạng viên thuốc kính mờ tối giản chuẩn CarPlay, chừa lề 8pt mềm mại
    CGFloat dockW = floor(46.0 * mult);
    CGFloat dockH = floor(42.0 * mult);
    CGFloat dockMargin = fullScreen ? 0.0 : 8.0;

    BOOL showDock = prefs.showDockBar;
    BOOL autoHide = (showDock && prefs.autoHideDock);
    self.dockBar.hidden = !showDock;
    self.dockBar.dockPosition = prefs.dockPosition;
    CGRect visibleDockFrame = CGRectZero;
    CGRect hiddenDockFrame = CGRectZero;
    CGRect contentFrame = bounds;

    if (showDock) {
        switch (prefs.dockPosition) {
            case HBDockPositionLeft:
                visibleDockFrame = CGRectMake(dockMargin, dockMargin, dockW, MAX(40.0, bounds.size.height - dockMargin * 2.0));
                hiddenDockFrame = CGRectMake(-dockW - 12.0, dockMargin, dockW, MAX(40.0, bounds.size.height - dockMargin * 2.0));
                if (!autoHide) contentFrame = CGRectMake(dockMargin + dockW, 0, bounds.size.width - (dockMargin + dockW), bounds.size.height);
                break;
            case HBDockPositionRight:
                visibleDockFrame = CGRectMake(bounds.size.width - dockMargin - dockW, dockMargin, dockW, MAX(40.0, bounds.size.height - dockMargin * 2.0));
                hiddenDockFrame = CGRectMake(bounds.size.width + 12.0, dockMargin, dockW, MAX(40.0, bounds.size.height - dockMargin * 2.0));
                if (!autoHide) contentFrame = CGRectMake(0, 0, bounds.size.width - (dockMargin + dockW), bounds.size.height);
                break;
            case HBDockPositionBottom:
                visibleDockFrame = CGRectMake(dockMargin, bounds.size.height - dockMargin - dockH, MAX(80.0, bounds.size.width - dockMargin * 2.0), dockH);
                hiddenDockFrame = CGRectMake(dockMargin, bounds.size.height + 12.0, MAX(80.0, bounds.size.width - dockMargin * 2.0), dockH);
                if (!autoHide) contentFrame = CGRectMake(0, 0, bounds.size.width, bounds.size.height - (dockMargin + dockH));
                break;
        }
    }

    if (autoHide) {
        self.dockBar.frame = self.dockRevealed ? visibleDockFrame : hiddenDockFrame;
        self.dockBar.alpha = self.dockRevealed ? 1.0 : 0.0;
        self.dockRevealHandle.hidden = self.dockRevealed;
        UIView *pill = [self.dockRevealHandle viewWithTag:903];
        if (prefs.dockPosition == HBDockPositionLeft) {
            CGFloat handleH = MIN(200.0, MAX(96.0, bounds.size.height * 0.46));
            self.dockRevealHandle.frame = CGRectMake(0, (bounds.size.height - handleH) * 0.5, 22.0, handleH);
            pill.frame = CGRectMake(3.0, (handleH - 52.0) * 0.5, 4.5, 52.0);
        } else if (prefs.dockPosition == HBDockPositionRight) {
            CGFloat handleH = MIN(200.0, MAX(96.0, bounds.size.height * 0.46));
            self.dockRevealHandle.frame = CGRectMake(bounds.size.width - 22.0, (bounds.size.height - handleH) * 0.5, 22.0, handleH);
            pill.frame = CGRectMake(14.5, (handleH - 52.0) * 0.5, 4.5, 52.0);
        } else {
            CGFloat handleW = MIN(220.0, MAX(110.0, bounds.size.width * 0.30));
            self.dockRevealHandle.frame = CGRectMake((bounds.size.width - handleW) * 0.5, bounds.size.height - 22.0, handleW, 22.0);
            pill.frame = CGRectMake((handleW - 60.0) * 0.5, 14.5, 60.0, 4.5);
        }
    } else {
        self.dockRevealed = NO;
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideAutoHideDock) object:nil];
        self.dockBar.frame = visibleDockFrame;
        self.dockBar.alpha = 1.0;
        self.dockRevealHandle.hidden = YES;
    }

    self.workspaceView.frame = contentFrame;
    if (showDock) {
        [self.view bringSubviewToFront:self.dockBar];
        [self.view bringSubviewToFront:self.dockRevealHandle];
    }
    [self layoutKeyboardOverlayContainer];
    [self ensureInitialRecentApps];
    [self.dockBar updateRecentAppBundleIDs:self.recentAppBundleIDs];
    [self.dockBar applyPalette:pal
                        locked:prefs.layoutLocked
                    showRecent:prefs.showMediaControls
                       showGPS:prefs.showGPSSpeed
                     showClock:prefs.showClockAndBattery
                     showVoice:prefs.showVoiceButton
                      showLock:prefs.showLockButton
                        lowRAM:prefs.isLowRAMOptimizationActive
                   translucent:prefs.dockTransparent];

    // Vùng cử chỉ mép trái (Độ sáng) & mép phải (Âm lượng dọc + Vuốt từ phải sang trái mở tất cả app)
    self.edgeLeftZone.hidden = !prefs.drivingGesturesEnabled;
    self.edgeRightZone.hidden = (!prefs.drivingGesturesEnabled && !prefs.swipeRightAllAppsEnabled);
    CGFloat edgeLeftOffset = (autoHide && prefs.dockPosition == HBDockPositionLeft && !self.dockRevealed) ? 20.0 : 0.0;
    CGFloat edgeRightInset = (autoHide && prefs.dockPosition == HBDockPositionRight && !self.dockRevealed) ? 20.0 : 0.0;
    self.edgeLeftZone.frame = CGRectMake(edgeLeftOffset, 34, 22, MAX(40, contentFrame.size.height - 68));
    self.edgeRightZone.frame = CGRectMake(contentFrame.size.width - 28 - edgeRightInset, 26, 28, MAX(40, contentFrame.size.height - 52));

    HBLayoutMode activeMode = prefs.layoutMode;
    NSInteger maxPanes = prefs.effectiveMaxActivePanes;
    if ([HBLayoutEngine paneCountForLayout:activeMode] > maxPanes) {
        activeMode = (maxPanes <= 1) ? HBLayoutModeSingleFull : HBLayoutModeSplitTopBottom;
    }

    CGFloat bottomReserve = (!self.nowPlayingPill.hidden && prefs.showNowPlayingBar && !fullScreen) ? 30.0 : 0.0;
    CGFloat outerPad = fullScreen ? 0.0 : 8.0;
    CGFloat paneGap = fullScreen ? 0.0 : kHBPaneSpacing;
    CGRect inner = CGRectMake(outerPad, outerPad, MAX(10.0, self.workspaceView.bounds.size.width - outerPad * 2.0), MAX(10.0, self.workspaceView.bounds.size.height - outerPad * 2.0 - bottomReserve));
    HBLayoutResult *layout = [HBLayoutEngine computeLayout:activeMode
                                             contentBounds:inner
                                              primaryRatio:prefs.primarySplitRatio
                                            secondaryRatio:prefs.secondarySplitRatio
                                                   spacing:paneGap];

    BOOL isPiP = (activeMode == HBLayoutModePictureInPicture);
    self.pipPanGesture.enabled = (isPiP && !prefs.layoutLocked);

    NSInteger visibleCount = (NSInteger)layout.paneFrames.count;
    for (NSInteger i = 0; i < 4; i++) {
        HBPaneView *pane = self.paneViews[i];
        pane.lowRAMMode = prefs.isLowRAMOptimizationActive;
        pane.isPip = (isPiP && i == 1);
        pane.canSwapToMain = (!isPiP && visibleCount > 1 && i > 0);
        pane.isExpandedFullscreen = (activeMode == HBLayoutModeSingleFull && self.expandedPaneIndex >= 0 && i == 0);
        pane.customCornerRadius = prefs.paneCornerRadiusValue;
        pane.autoFadeHeaders = prefs.autoFadeHeaders;
        pane.fullScreenSplit = (fullScreen && !(isPiP && i == 1));
        [pane applyPalette:pal];
        pane.headerVisible = prefs.showPaneHeaders;
        pane.locked = prefs.layoutLocked;
        CGFloat sc = [prefs scaleForPaneIndex:i];
        [pane setScalePercent:(NSInteger)llround(sc * 100.0)];

        if (i < visibleCount) {
            pane.hidden = NO;
            CGRect targetFrame = [layout.paneFrames[i] CGRectValue];
            if (isPiP && i == 1) {
                CGFloat pipMult = (prefs.pipSizePreset == 0) ? 0.82 : ((prefs.pipSizePreset == 2) ? 1.15 : 1.0);
                CGFloat pipW = MIN(inner.size.width * 0.45, MAX(216.0, floor(inner.size.width * 0.38 * pipMult)));
                CGFloat pipH = MIN(inner.size.height * 0.38, MAX(124.0, floor(pipW * 9.0 / 16.0) + 22.0));
                CGFloat inset = 12.0;
                CGFloat px = (self.pipCorner == 2 || self.pipCorner == 3)
                    ? (inner.origin.x + inset)
                    : (CGRectGetMaxX(inner) - pipW - inset);
                CGFloat py = (self.pipCorner == 1 || self.pipCorner == 2)
                    ? (inner.origin.y + inset)
                    : (CGRectGetMaxY(inner) - pipH - inset);
                targetFrame = CGRectMake(px, py, pipW, pipH);
            }
            if (!(isPiP && i == 1 && self.isDraggingPip)) {
                pane.frame = targetFrame;
            }
            [pane layoutIfNeeded];
            BOOL isWidget = ([pane.currentBundleID isEqualToString:kHBMediaWidgetBundleID] || [pane.currentBundleID isEqualToString:kHBClockWidgetBundleID]);
            if (pane.currentBundleID.length > 0 && !isWidget) {
                [[HBSceneHostManager sharedInstance] updateFrame:[pane sceneHostingFrame] scale:sc forBundleID:pane.currentBundleID];
            }
        } else {
            pane.hidden = YES;
            BOOL isWidget = ([pane.currentBundleID isEqualToString:kHBMediaWidgetBundleID] || [pane.currentBundleID isEqualToString:kHBClockWidgetBundleID]);
            if (pane.currentBundleID.length > 0 && !isWidget) {
                BOOL stillAssignedToVisiblePane = NO;
                for (NSInteger v = 0; v < visibleCount; v++) {
                    NSString *assignedBid = [prefs bundleIDForPaneIndex:v];
                    if (assignedBid.length > 0 && [assignedBid isEqualToString:pane.currentBundleID]) {
                        stillAssignedToVisiblePane = YES;
                        break;
                    }
                }
                if (!stillAssignedToVisiblePane) {
                    [[HBSceneHostManager sharedInstance] detachAppWithBundleID:pane.currentBundleID suspendProcess:prefs.isLowRAMOptimizationActive];
                }
            }
        }
    }
    [self updateDockActiveIndicators];

    if (isPiP && visibleCount >= 2 && !self.isDraggingPip) {
        HBPaneView *pipPane = self.paneViews[1];
        [self.workspaceView bringSubviewToFront:pipPane];
        self.pipControlsPill.hidden = prefs.layoutLocked;
        if (!self.pipControlsPill.hidden) {
            NSArray *szLabels = @[@"S", @"M", @"L"];
            [self.pipSizeButton setTitle:szLabels[MIN(2, MAX(0, prefs.pipSizePreset))] forState:UIControlStateNormal];
            CGFloat pillW = 108.0;
            CGFloat pillH = 26.0;
            CGFloat pillX = pipPane.frame.origin.x + (pipPane.frame.size.width - pillW) * 0.5;
            CGFloat pillY = CGRectGetMaxY(pipPane.frame) - pillH - 8.0;
            self.pipControlsPill.frame = CGRectMake(pillX, pillY, pillW, pillH);
            self.pipControlsBlurView.frame = self.pipControlsPill.bounds;
            self.pipControlsBlurView.hidden = prefs.isLowRAMOptimizationActive;
            if (!self.pipControlsBlurView.hidden) {
                self.pipControlsBlurView.effect = [UIBlurEffect effectWithStyle:(pal.isLight ? UIBlurEffectStyleLight : UIBlurEffectStyleDark)];
            }
            self.pipControlsPill.backgroundColor = pal.pillBg;
            self.pipControlsPill.layer.borderColor = pal.border.CGColor;
            for (UIView *sub in self.pipControlsPill.subviews) {
                if ([sub isKindOfClass:[UIButton class]]) {
                    [(UIButton *)sub setTitleColor:pal.textPrimary forState:UIControlStateNormal];
                }
            }
            [self.workspaceView bringSubviewToFront:self.pipControlsPill];
        }
    } else {
        self.pipControlsPill.hidden = YES;
    }

    self.isPrimaryDividerVertical = layout.primaryDividerIsVertical;
    self.dividerHandle.hidden = (!layout.hasPrimaryDivider || prefs.layoutLocked);
    if (!self.dividerHandle.hidden) {
        UIView *grip = [self.dividerHandle viewWithTag:901];
        grip.hidden = NO;
        self.dividerHandle.frame = layout.primaryDividerFrame;
        grip.backgroundColor = pal.isLight
            ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.24]
            : [UIColor colorWithWhite:1.0 alpha:0.26];
        grip.frame = layout.primaryDividerIsVertical
            ? CGRectMake((self.dividerHandle.bounds.size.width - 4.5) * 0.5, (self.dividerHandle.bounds.size.height - 38.0) * 0.5, 4.5, 38.0)
            : CGRectMake((self.dividerHandle.bounds.size.width - 38.0) * 0.5, (self.dividerHandle.bounds.size.height - 4.5) * 0.5, 38.0, 4.5);
        [self.workspaceView bringSubviewToFront:self.dividerHandle];
    }

    self.isSecondaryDividerVertical = layout.secondaryDividerIsVertical;
    self.secondaryDividerHandle.hidden = (!layout.hasSecondaryDivider || prefs.layoutLocked);
    if (!self.secondaryDividerHandle.hidden) {
        self.secondaryDividerHandle.frame = layout.secondaryDividerFrame;
        [self.workspaceView bringSubviewToFront:self.secondaryDividerHandle];
        UIView *secGrip = [self.secondaryDividerHandle viewWithTag:902];
        secGrip.backgroundColor = pal.isLight
            ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.24]
            : [UIColor colorWithWhite:1.0 alpha:0.26];
        secGrip.frame = layout.secondaryDividerIsVertical
            ? CGRectMake((self.secondaryDividerHandle.bounds.size.width - 4.5) * 0.5, (self.secondaryDividerHandle.bounds.size.height - 32.0) * 0.5, 4.5, 32.0)
            : CGRectMake((self.secondaryDividerHandle.bounds.size.width - 32.0) * 0.5, (self.secondaryDividerHandle.bounds.size.height - 4.5) * 0.5, 32.0, 4.5);
    }

    [self.workspaceView bringSubviewToFront:self.dividerPreviewLine];
    [self.workspaceView bringSubviewToFront:self.secondaryDividerPreviewLine];
    [self.workspaceView bringSubviewToFront:self.edgeLeftZone];
    [self.workspaceView bringSubviewToFront:self.edgeRightZone];
    [self.workspaceView bringSubviewToFront:self.nowPlayingPill];
    [self.workspaceView bringSubviewToFront:self.hudPill];
    if (self.modalOverlay && !self.modalOverlay.hidden) {
        self.modalOverlay.frame = self.view.bounds;
        UIView *modalPanel = [self.modalOverlay viewWithTag:950];
        if (modalPanel) {
            CGFloat mpw = MIN(380.0, MAX(220.0, self.view.bounds.size.width - 20.0));
            CGFloat mph = MIN(252.0, MAX(148.0, self.view.bounds.size.height - 14.0));
            modalPanel.frame = CGRectMake((self.view.bounds.size.width - mpw) * 0.5, (self.view.bounds.size.height - mph) * 0.5, mpw, mph);
            [self layoutLiveShrinkModalPanel:modalPanel];
        }
        [self.view bringSubviewToFront:self.modalOverlay];
    }
}

- (void)layoutKeyboardOverlayContainer {
    CGRect b = self.view.bounds;
    if (b.size.width < 50.0 || b.size.height < 50.0) return;
    CGFloat kbW = MIN(b.size.width - 12.0, 560.0);
    CGFloat kbH = MIN(b.size.height * 0.56, 272.0);
    self.keyboardOverlayContainer.frame = CGRectMake((b.size.width - kbW) * 0.5, b.size.height - kbH, kbW, kbH);
    self.keyboardHostContentView.frame = self.keyboardOverlayContainer.bounds;
    self.keyboardDismissButton.frame = CGRectMake(kbW - 56.0, 4.0, 50.0, 22.0);
    [self.keyboardOverlayContainer bringSubviewToFront:self.keyboardDismissButton];
    [self.view bringSubviewToFront:self.keyboardOverlayContainer];

    self.keyboardRestoreButton.frame = CGRectMake(b.size.width - 46.0, b.size.height - 34.0, 36.0, 26.0);
    [self.view bringSubviewToFront:self.keyboardRestoreButton];
}

- (void)updateKeyboardOverlayVisibility:(BOOL)visible {
    if (self.isMinimized) visible = NO;
    HBSceneHostManager *mgr = [HBSceneHostManager sharedInstance];
    if (visible) {
        [self layoutKeyboardOverlayContainer];
        self.keyboardOverlayContainer.hidden = NO;
        self.keyboardRestoreButton.hidden = YES;
        [self.view bringSubviewToFront:self.keyboardOverlayContainer];
    } else {
        self.keyboardOverlayContainer.hidden = YES;
        BOOL showRestore = (!self.isMinimized && mgr.isKeyboardActive && mgr.isKeyboardManuallyDismissed);
        self.keyboardRestoreButton.hidden = !showRestore;
        if (showRestore) {
            [self layoutKeyboardOverlayContainer];
            [self.view bringSubviewToFront:self.keyboardRestoreButton];
        }
    }
}

- (void)onDismissKeyboardOverlay {
    [[HBSceneHostManager sharedInstance] dismissKeyboardOverlay];
}

- (void)onRestoreKeyboardOverlay {
    [[HBSceneHostManager sharedInstance] resetKeyboardManualDismiss];
}

- (void)onDockRevealTriggered {
    [self revealAutoHideDock];
}

- (void)onDockRevealPan:(UIPanGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.showDockBar || !prefs.autoHideDock) return;
    CGPoint tr = [g translationInView:self.view];
    BOOL triggered = NO;
    if (prefs.dockPosition == HBDockPositionLeft && tr.x > 16.0) triggered = YES;
    else if (prefs.dockPosition == HBDockPositionRight && tr.x < -16.0) triggered = YES;
    else if (prefs.dockPosition == HBDockPositionBottom && tr.y < -16.0) triggered = YES;
    if (triggered && (g.state == UIGestureRecognizerStateChanged || g.state == UIGestureRecognizerStateEnded)) {
        [self revealAutoHideDock];
    }
}

- (void)revealAutoHideDock {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.showDockBar || !prefs.autoHideDock) return;
    self.dockRevealed = YES;
    self.dockRevealHandle.hidden = YES;
    [self.view bringSubviewToFront:self.dockBar];
    if (prefs.effectiveReduceMotion) {
        [self layoutWorkspaceOnly];
    } else {
        [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            [self layoutWorkspaceOnly];
        } completion:nil];
    }
    [self resetAutoHideDockTimer];
}

- (void)resetAutoHideDockTimer {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideAutoHideDock) object:nil];
    if (prefs.showDockBar && prefs.autoHideDock && self.dockRevealed) {
        NSTimeInterval delay = (NSTimeInterval)MIN(10, MAX(5, prefs.autoHideDockDelay));
        [self performSelector:@selector(hideAutoHideDock) withObject:nil afterDelay:delay];
    }
}

- (void)hideAutoHideDock {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (!prefs.showDockBar || !prefs.autoHideDock) return;
    if (self.modalOverlay != nil || self.appPickerOverlay != nil) {
        [self resetAutoHideDockTimer];
        return;
    }
    self.dockRevealed = NO;
    if (prefs.effectiveReduceMotion) {
        [self layoutWorkspaceOnly];
    } else {
        [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            [self layoutWorkspaceOnly];
        } completion:nil];
    }
}

- (BOOL)isBundleIDInstalled:(NSString *)bid {
    if (bid.length == 0) return NO;
    if ([bid isEqualToString:kHBMediaWidgetBundleID] || [bid isEqualToString:kHBClockWidgetBundleID]) return YES;
    // 1. Chính xác nhất trong SpringBoard: SBApplicationController
    @try {
        Class sbCtrlCls = objc_getClass("SBApplicationController");
        SEL sharedSel = NSSelectorFromString(@"sharedInstance");
        SEL appSel = NSSelectorFromString(@"applicationWithBundleIdentifier:");
        if (sbCtrlCls && [sbCtrlCls respondsToSelector:sharedSel]) {
            id ctrl = ((id (*)(id, SEL))objc_msgSend)(sbCtrlCls, sharedSel);
            if (ctrl && [ctrl respondsToSelector:appSel]) {
                id sbApp = ((id (*)(id, SEL, id))objc_msgSend)(ctrl, appSel, bid);
                if (sbApp != nil) return YES;
            }
        }
    } @catch (NSException *e) {}
    // 2. LaunchServices workspace
    @try {
        Class wsCls = objc_getClass("LSApplicationWorkspace");
        SEL defSel = NSSelectorFromString(@"defaultWorkspace");
        SEL instSel = NSSelectorFromString(@"applicationIsInstalled:");
        if (wsCls && [wsCls respondsToSelector:defSel]) {
            id ws = ((id (*)(id, SEL))objc_msgSend)(wsCls, defSel);
            if (ws && [ws respondsToSelector:instSel]) {
                if (((BOOL (*)(id, SEL, id))objc_msgSend)(ws, instSel, bid)) return YES;
            }
        }
    } @catch (NSException *e) {}
    // 3. Fallback LSApplicationProxy (appState.isInstalled / isInstalled)
    @try {
        Class proxyCls = objc_getClass("LSApplicationProxy");
        SEL forIdSel = NSSelectorFromString(@"applicationProxyForIdentifier:");
        if (proxyCls && [proxyCls respondsToSelector:forIdSel]) {
            id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyCls, forIdSel, bid);
            if (proxy) {
                if ([proxy respondsToSelector:NSSelectorFromString(@"appState")]) {
                    id state = ((id (*)(id, SEL))objc_msgSend)(proxy, NSSelectorFromString(@"appState"));
                    if (state && [state respondsToSelector:NSSelectorFromString(@"isInstalled")]) {
                        if (((BOOL (*)(id, SEL))objc_msgSend)(state, NSSelectorFromString(@"isInstalled"))) return YES;
                    }
                }
                if ([proxy respondsToSelector:NSSelectorFromString(@"isInstalled")]) {
                    if (((BOOL (*)(id, SEL))objc_msgSend)(proxy, NSSelectorFromString(@"isInstalled"))) return YES;
                }
            }
        }
    } @catch (NSException *e) {}
    return NO;
}

- (nullable NSString *)resolvedGoogleMapsBundleID {
    for (NSString *cand in @[@"com.google.Maps", @"com.google.maps", @"com.google.Maps.ios"]) {
        if ([self isBundleIDInstalled:cand]) return cand;
    }
    @try {
        Class sbCtrlCls = objc_getClass("SBApplicationController");
        SEL sharedSel = NSSelectorFromString(@"sharedInstance");
        SEL allSel = NSSelectorFromString(@"allApplications");
        if (sbCtrlCls && [sbCtrlCls respondsToSelector:sharedSel]) {
            id ctrl = ((id (*)(id, SEL))objc_msgSend)(sbCtrlCls, sharedSel);
            if (ctrl && [ctrl respondsToSelector:allSel]) {
                NSArray *apps = ((id (*)(id, SEL))objc_msgSend)(ctrl, allSel);
                for (id sbApp in apps) {
                    NSString *bid = [sbApp respondsToSelector:@selector(bundleIdentifier)]
                        ? ((id (*)(id, SEL))objc_msgSend)(sbApp, @selector(bundleIdentifier))
                        : nil;
                    if (![bid isKindOfClass:[NSString class]] || bid.length == 0) continue;
                    if ([bid.lowercaseString rangeOfString:@"google.maps"].location != NSNotFound) {
                        return bid;
                    }
                }
            }
        }
    } @catch (NSException *e) {}
    return nil;
}

- (NSString *)firstInstalledBundleIDFromCandidates:(NSArray<NSString *> *)candidates excluding:(nullable NSString *)excludeBid {
    for (NSString *bid in candidates) {
        if (excludeBid.length > 0 && [bid isEqualToString:excludeBid]) continue;
        if ([self isBundleIDInstalled:bid]) return bid;
    }
    return @"";
}

- (void)ensureSmartDefaultPanesIfEmptyForVisibleCount:(NSInteger)visibleCount forceApplyPreset:(BOOL)forcePreset isEntertainment:(BOOL)entertainment {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSString *googleMapBid = [self resolvedGoogleMapsBundleID];

    if (!forcePreset) {
        // Nếu người dùng đã cài Google Maps (hoặc vừa cài thêm) mà Ô 1 vẫn đang lưu Apple Maps mặc định từ trước -> tự nâng cấp sang Google Maps 1 lần
        NSString *slot0 = [prefs bundleIDForPaneIndex:0];
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        if (googleMapBid.length > 0 &&
            (slot0.length == 0 || [slot0 isEqualToString:@"com.apple.Maps"]) &&
            ![ud boolForKey:@"HB_V4_AutoSwitchedToGoogleMaps"]) {
            [prefs setBundleID:googleMapBid forPaneIndex:0];
            [ud setBool:YES forKey:@"HB_V4_AutoSwitchedToGoogleMaps"];
            NSUInteger appleIdx = [self.recentAppBundleIDs indexOfObject:@"com.apple.Maps"];
            if (appleIdx != NSNotFound) {
                [self.recentAppBundleIDs removeObject:googleMapBid];
                if (appleIdx < self.recentAppBundleIDs.count) {
                    [self.recentAppBundleIDs replaceObjectAtIndex:appleIdx withObject:googleMapBid];
                } else {
                    [self.recentAppBundleIDs insertObject:googleMapBid atIndex:0];
                }
                [self.dockBar updateRecentAppBundleIDs:self.recentAppBundleIDs];
            }
        }

        if (googleMapBid.length == 0 && ([slot0 isEqualToString:@"com.apple.Maps"] || slot0.length == 0) && ![ud boolForKey:@"HB_V4_ShownMissingGoogleMapsHint"]) {
            [ud setBool:YES forKey:@"HB_V4_ShownMissingGoogleMapsHint"];
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf showHudMessage:HBStr(@"Chưa thấy app Google Maps trên iPhone — hãy tải từ App Store", @"Google Maps app not found on iPhone — install from App Store")];
            });
        }

        BOOL anyAssigned = NO;
        for (NSInteger i = 0; i < visibleCount; i++) {
            if ([prefs bundleIDForPaneIndex:i].length > 0) { anyAssigned = YES; break; }
        }
        if (anyAssigned) return;
    }

    // Ưu tiên Google Maps (App Store) làm bản đồ mặc định số 1 theo yêu cầu Louhoang288
    NSString *bestMap = googleMapBid;
    if (bestMap.length == 0) {
        bestMap = [self firstInstalledBundleIDFromCandidates:@[@"vn.vietmap.live", @"com.vietmap.live", @"com.waze.iphone", @"com.apple.Maps"] excluding:nil];
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        if (![ud boolForKey:@"HB_V4_ShownMissingGoogleMapsHint"]) {
            [ud setBool:YES forKey:@"HB_V4_ShownMissingGoogleMapsHint"];
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf showHudMessage:HBStr(@"Chưa thấy app Google Maps trên iPhone — hãy tải từ App Store", @"Google Maps app not found on iPhone — install from App Store")];
            });
        }
    } else {
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:@"HB_V4_AutoSwitchedToGoogleMaps"];
    }
    if (bestMap.length == 0 && prefs.enabledApps.count > 0) bestMap = prefs.enabledApps.firstObject;

    NSString *bestVideo = [self firstInstalledBundleIDFromCandidates:@[@"com.google.ios.youtube", @"com.zing.mp3", @"com.spotify.client", @"com.apple.Music"] excluding:bestMap];
    if (bestVideo.length == 0) {
        bestVideo = [self firstInstalledBundleIDFromCandidates:prefs.enabledApps excluding:bestMap];
    }

    if (entertainment) {
        NSString *yt = [self isBundleIDInstalled:@"com.google.ios.youtube"] ? @"com.google.ios.youtube" : bestVideo;
        if (yt.length > 0) [prefs setBundleID:yt forPaneIndex:0];
        if (bestMap.length > 0 && ![bestMap isEqualToString:yt]) {
            [prefs setBundleID:bestMap forPaneIndex:1];
        } else {
            [prefs setBundleID:kHBMediaWidgetBundleID forPaneIndex:1];
        }
        if (visibleCount >= 3) [prefs setBundleID:kHBClockWidgetBundleID forPaneIndex:2];
        return;
    }

    if (bestMap.length > 0) [prefs setBundleID:bestMap forPaneIndex:0];
    if (visibleCount >= 2 && bestVideo.length > 0) [prefs setBundleID:bestVideo forPaneIndex:1];
    if (visibleCount >= 3) {
        // Ô 3 mặc định là Đồng hồ Chronograph 2 Mặt Phụ (~0 MB RAM cho iPhone 7)
        [prefs setBundleID:kHBClockWidgetBundleID forPaneIndex:2];
    }
}

- (void)refreshDashboardLayoutAndScenes {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    HBLayoutMode activeMode = prefs.layoutMode;
    NSInteger maxPanes = prefs.effectiveMaxActivePanes;
    if ([HBLayoutEngine paneCountForLayout:activeMode] > maxPanes) {
        activeMode = (maxPanes <= 1) ? HBLayoutModeSingleFull : HBLayoutModeSplitTopBottom;
    }

    NSInteger visibleCount = [HBLayoutEngine paneCountForLayout:activeMode];
    [self ensureSmartDefaultPanesIfEmptyForVisibleCount:visibleCount forceApplyPreset:NO isEntertainment:NO];
    [self layoutWorkspaceOnly];

    for (NSInteger i = 0; i < visibleCount; i++) {
        NSString *bid = [prefs bundleIDForPaneIndex:i];
        HBPaneView *pane = self.paneViews[i];
        if (pane.currentBundleID.length > 0 && ![pane.currentBundleID isEqualToString:bid]) {
            [pane setAssignedBundleID:nil displayName:nil];
        }
    }
    for (NSInteger i = 0; i < visibleCount; i++) {
        NSString *bid = [prefs bundleIDForPaneIndex:i];
        HBPaneView *pane = self.paneViews[i];
        if (bid.length > 0) [self loadBundleID:bid intoPane:pane];
        else [pane setAssignedBundleID:nil displayName:nil];
    }
}

- (NSString *)displayNameForBundleID:(NSString *)bid {
    if ([bid isEqualToString:kHBMediaWidgetBundleID]) {
        return HBStr(@"Thẻ Nhạc Media", @"Media Widget");
    }
    if ([bid isEqualToString:kHBClockWidgetBundleID]) {
        return HBStr(@"Đồng hồ Chrono", @"Chronograph Clock");
    }
    Class cls = objc_getClass("LSApplicationProxy");
    if (cls && [cls respondsToSelector:@selector(applicationProxyForIdentifier:)]) {
        LSApplicationProxy *p = [cls applicationProxyForIdentifier:bid];
        if (p && [p respondsToSelector:@selector(localizedName)] && p.localizedName.length > 0) return p.localizedName;
    }
    return bid;
}

- (void)ensureInitialRecentApps {
    if (self.recentAppBundleIDs.count >= 3) return;
    HBPreferences *prefs = [HBPreferences sharedInstance];
    for (NSString *bid in prefs.paneApps) {
        if (bid.length > 0 && ![self.recentAppBundleIDs containsObject:bid]) {
            [self.recentAppBundleIDs addObject:bid];
        }
        if (self.recentAppBundleIDs.count >= 3) return;
    }
    for (NSString *bid in prefs.enabledApps) {
        if (bid.length > 0 && ![self.recentAppBundleIDs containsObject:bid]) {
            [self.recentAppBundleIDs addObject:bid];
        }
        if (self.recentAppBundleIDs.count >= 3) return;
    }
}

- (void)recordRecentAppBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return;
    [self.recentAppBundleIDs removeObject:bundleID];
    [self.recentAppBundleIDs insertObject:bundleID atIndex:0];
    while (self.recentAppBundleIDs.count > 3) {
        [self.recentAppBundleIDs removeLastObject];
    }
    [self.dockBar updateRecentAppBundleIDs:self.recentAppBundleIDs];
}

- (void)loadBundleID:(NSString *)bundleID intoPane:(HBPaneView *)pane {
    if (bundleID.length == 0 || !pane) return;
    [self recordRecentAppBundleID:bundleID];

    BOOL isTargetWidget = ([bundleID isEqualToString:kHBMediaWidgetBundleID] || [bundleID isEqualToString:kHBClockWidgetBundleID]);
    if (isTargetWidget) {
        BOOL curIsWidget = ([pane.currentBundleID isEqualToString:kHBMediaWidgetBundleID] || [pane.currentBundleID isEqualToString:kHBClockWidgetBundleID]);
        if (pane.currentBundleID.length > 0 && !curIsWidget) {
            [[HBSceneHostManager sharedInstance] detachAppWithBundleID:pane.currentBundleID suspendProcess:[HBPreferences sharedInstance].isLowRAMOptimizationActive];
        }
        for (HBPaneView *other in self.paneViews) {
            if (other != pane && [other.currentBundleID isEqualToString:bundleID]) {
                [other setAssignedBundleID:nil displayName:nil];
                [[HBPreferences sharedInstance] setBundleID:nil forPaneIndex:other.paneIndex];
            }
        }
        [pane setAssignedBundleID:bundleID displayName:[self displayNameForBundleID:bundleID]];
        [pane setStatusMessage:nil];
        [pane setLoading:NO];
        [self updateDockActiveIndicators];
        if ([bundleID isEqualToString:kHBMediaWidgetBundleID]) {
            [self refreshMediaWidgetPanes];
        }
        return;
    }

    // Nếu ô này ĐANG host đúng app đó rồi -> chỉ cập nhật khung hình (không hủy/tạo lại presenter -> hết chớp đen khi YouTube phóng to/thu nhỏ!)
    if ([pane.currentBundleID isEqualToString:bundleID] &&
        [[HBSceneHostManager sharedInstance] isHostingBundleID:bundleID] &&
        pane.sceneContainerView.subviews.count > 0) {
        CGFloat sc = [[HBPreferences sharedInstance] scaleForPaneIndex:pane.paneIndex];
        [[HBSceneHostManager sharedInstance] updateFrame:[pane sceneHostingFrame] scale:sc forBundleID:bundleID];
        [self updateDockActiveIndicators];
        return;
    }
    for (HBPaneView *other in self.paneViews) {
        if (other != pane && [other.currentBundleID isEqualToString:bundleID]) {
            [other setAssignedBundleID:nil displayName:nil];
            [[HBPreferences sharedInstance] setBundleID:nil forPaneIndex:other.paneIndex];
        }
    }
    [pane setAssignedBundleID:bundleID displayName:[self displayNameForBundleID:bundleID]];
    [self updateDockActiveIndicators];
    [pane setStatusMessage:nil];
    [pane setLoading:YES];
    CGFloat sc = [[HBPreferences sharedInstance] scaleForPaneIndex:pane.paneIndex];
    [[HBSceneHostManager sharedInstance] hostAppWithBundleID:bundleID
                                                      inView:pane.sceneContainerView
                                                       frame:[pane sceneHostingFrame]
                                                       scale:sc
                                                  completion:^(BOOL success) {
        [pane setLoading:NO];
        if (!success) {
            [pane setStatusMessage:HBStr(@"Không mở được ứng dụng.\nHãy mở khóa iPhone rồi chạm nút đổi app để thử lại.", @"Could not launch app.\nUnlock iPhone and tap switch app to retry.")];
        }
    }];
}

- (void)applyLayoutMode:(HBLayoutMode)mode resetRatio:(BOOL)resetRatio {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSInteger neededPanes = [HBLayoutEngine paneCountForLayout:mode];
    if (prefs.maxActivePanes < neededPanes) {
        prefs.maxActivePanes = MIN(4, neededPanes);
    }
    prefs.layoutMode = mode;
    if (resetRatio) prefs.primarySplitRatio = [HBLayoutEngine defaultPrimaryRatioForLayout:mode];
    [prefs recordCurrentAsRecentSetup];
    if (prefs.effectiveReduceMotion) {
        [self refreshDashboardLayoutAndScenes];
    } else {
        [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            [self layoutWorkspaceOnly];
        } completion:^(BOOL finished) {
            [self refreshDashboardLayoutAndScenes];
        }];
    }
}

- (void)onSystemMemoryWarning {
    [[HBPreferences sharedInstance] clearWallpaperCache];
    [HBAppPickerOverlay clearAppCache];
    if ([HBPreferences sharedInstance].antiFreezeWatchdog) {
        [self handleMemoryWarning];
    }
}

- (void)handleMemoryWarning {
    [[HBPreferences sharedInstance] clearWallpaperCache];
    [HBAppPickerOverlay clearAppCache];
    if (self.isMinimized) { [[HBSceneHostManager sharedInstance] detachAllApps]; return; }
    NSString *primary = self.paneViews.firstObject.currentBundleID;
    [[HBSceneHostManager sharedInstance] handleLowMemoryKeepPrimaryBundleID:primary];
    for (NSInteger i = 1; i < 4; i++) {
        HBPaneView *pane = self.paneViews[i];
        if (pane.currentBundleID.length > 0 && ![pane.currentBundleID isEqualToString:primary]) {
            [pane setAssignedBundleID:nil displayName:nil];
        }
    }
    [self showHudMessage:HBStr(@"Watchdog: Đã giải phóng RAM, ưu tiên giữ Ô 1", @"Watchdog: Freed RAM, keeping Pane 1")];
}

#pragma mark - Gestures (2-Phase Lightweight Divider + Right-to-Left Interactive Drawer + Magnetic Pill)

- (void)onDividerPan:(UIPanGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;

    CGPoint pt = [g locationInView:self.workspaceView];
    CGRect b = self.workspaceView.bounds;
    if (b.size.width < 10 || b.size.height < 10) return;

    UIView *grip = [self.dividerHandle viewWithTag:901];
    CGFloat ratio = self.isPrimaryDividerVertical ? (pt.x / b.size.width) : (pt.y / b.size.height);
    if (prefs.layoutMode == HBLayoutModeTripleColumns) {
        ratio = MIN(0.68, MAX(0.18, ratio));
    } else {
        ratio = MIN(0.80, MAX(0.20, ratio));
    }
    self.pendingDividerRatio = ratio;

    if (g.state == UIGestureRecognizerStateBegan) {
        grip.backgroundColor = [prefs currentPalette].accent;
        self.dividerPreviewLine.backgroundColor = [[prefs currentPalette].accent colorWithAlphaComponent:0.75];
        self.dividerPreviewLine.hidden = NO;
        [self.workspaceView bringSubviewToFront:self.dividerPreviewLine];
    }

    // Pha 1 (60fps siêu nhẹ): chỉ kéo đường kẻ preview bằng GPU, KHÔNG ép app bên trong relayout liên tục!
    if (self.isPrimaryDividerVertical) {
        CGFloat x = floor(b.size.width * ratio);
        self.dividerPreviewLine.frame = CGRectMake(x - 1.5, 8.0, 3.0, MAX(20.0, b.size.height - 16.0));
        self.dividerHandle.center = CGPointMake(x, self.dividerHandle.center.y);
    } else {
        CGFloat y = floor(b.size.height * ratio);
        self.dividerPreviewLine.frame = CGRectMake(8.0, y - 1.5, MAX(20.0, b.size.width - 16.0), 3.0);
        self.dividerHandle.center = CGPointMake(self.dividerHandle.center.x, y);
    }

    NSInteger a = (NSInteger)llround(ratio * 100.0);
    [self showHudMessage:self.isPrimaryDividerVertical
        ? [NSString stringWithFormat:@"%ld%%  |  %ld%%", (long)a, (long)(100 - a)]
        : [NSString stringWithFormat:@"%ld%%  /  %ld%%", (long)a, (long)(100 - a)]];

    // Pha 2: Nhả tay mới áp kích thước thật 1 lần duy nhất cho FBScene -> không bao giờ giật máy yếu!
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        self.dividerPreviewLine.hidden = YES;
        grip.backgroundColor = [prefs currentPalette].isLight
            ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.24]
            : [UIColor colorWithWhite:1.0 alpha:0.26];
        prefs.primarySplitRatio = self.pendingDividerRatio;
        if (prefs.effectiveReduceMotion) {
            [self layoutWorkspaceOnly];
        } else {
            [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                [self layoutWorkspaceOnly];
            } completion:nil];
        }
        [prefs recordCurrentAsRecentSetup];
    }
}

- (void)onDividerDoubleTap:(UITapGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;
    HBLayoutMode mode = prefs.layoutMode;
    NSInteger swapB = (mode == HBLayoutModeTripleRightMain || mode == HBLayoutModeTripleBottomMain) ? 2 : 1;
    [prefs swapPane:0 withPane:swapB];
    [prefs recordCurrentAsRecentSetup];
    [self refreshDashboardLayoutAndScenes];
    [self showHudMessage:HBStr(@"⇄ Đã đảo vị trí 2 ô", @"⇄ Swapped 2 panes")];
}

- (void)onSecondaryDividerPan:(UIPanGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;

    CGPoint pt = [g locationInView:self.workspaceView];
    CGRect b = self.workspaceView.bounds;
    if (b.size.width < 10 || b.size.height < 10) return;

    UIView *secGrip = [self.secondaryDividerHandle viewWithTag:902];
    HBLayoutMode mode = prefs.layoutMode;
    CGFloat pRatio = MIN(0.80, MAX(0.20, prefs.primarySplitRatio));
    CGFloat gap = prefs.fullScreenSplit ? 0.0 : kHBPaneSpacing;
    CGFloat ratio = 0.50;

    if (mode == HBLayoutModeTripleColumns) {
        CGFloat usableW = MAX(3.0, b.size.width - gap * 2.0);
        CGFloat col1W = floor(usableW * MIN(0.68, MAX(0.18, pRatio)));
        CGFloat startX = col1W + gap;
        CGFloat remW = MAX(20.0, b.size.width - startX);
        ratio = (pt.x - startX) / remW;
    } else if (self.isSecondaryDividerVertical) {
        ratio = pt.x / b.size.width;
    } else {
        ratio = pt.y / b.size.height;
    }
    ratio = MIN(0.80, MAX(0.20, ratio));
    self.pendingSecondaryRatio = ratio;

    if (g.state == UIGestureRecognizerStateBegan) {
        secGrip.backgroundColor = [prefs currentPalette].accent;
        self.secondaryDividerPreviewLine.backgroundColor = [[prefs currentPalette].accent colorWithAlphaComponent:0.75];
        self.secondaryDividerPreviewLine.hidden = NO;
        [self.workspaceView bringSubviewToFront:self.secondaryDividerPreviewLine];
    }

    if (mode == HBLayoutModeTripleColumns) {
        CGFloat usableW = MAX(3.0, b.size.width - gap * 2.0);
        CGFloat col1W = floor(usableW * MIN(0.68, MAX(0.18, pRatio)));
        CGFloat startX = col1W + gap;
        CGFloat remW = MAX(20.0, usableW - col1W);
        CGFloat x = floor(startX + remW * ratio);
        self.secondaryDividerPreviewLine.frame = CGRectMake(x - 1.5, 8.0, 3.0, MAX(20.0, b.size.height - 16.0));
        self.secondaryDividerHandle.center = CGPointMake(x, self.secondaryDividerHandle.center.y);
    } else if (self.isSecondaryDividerVertical) {
        CGFloat x = floor(b.size.width * ratio);
        CGRect f = self.secondaryDividerHandle.frame;
        self.secondaryDividerPreviewLine.frame = CGRectMake(x - 1.5, f.origin.y, 3.0, MAX(20.0, f.size.height));
        self.secondaryDividerHandle.center = CGPointMake(x, self.secondaryDividerHandle.center.y);
    } else {
        CGFloat y = floor(b.size.height * ratio);
        CGRect f = self.secondaryDividerHandle.frame;
        self.secondaryDividerPreviewLine.frame = CGRectMake(f.origin.x, y - 1.5, MAX(20.0, f.size.width), 3.0);
        self.secondaryDividerHandle.center = CGPointMake(self.secondaryDividerHandle.center.x, y);
    }

    NSInteger a = (NSInteger)llround(ratio * 100.0);
    [self showHudMessage:self.isSecondaryDividerVertical
        ? [NSString stringWithFormat:@"%ld%%  |  %ld%%", (long)a, (long)(100 - a)]
        : [NSString stringWithFormat:@"%ld%%  /  %ld%%", (long)a, (long)(100 - a)]];

    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        self.secondaryDividerPreviewLine.hidden = YES;
        secGrip.backgroundColor = [prefs currentPalette].isLight
            ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.24]
            : [UIColor colorWithWhite:1.0 alpha:0.26];
        prefs.secondarySplitRatio = self.pendingSecondaryRatio;
        if (prefs.effectiveReduceMotion) {
            [self layoutWorkspaceOnly];
        } else {
            [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                [self layoutWorkspaceOnly];
            } completion:nil];
        }
        [prefs recordCurrentAsRecentSetup];
    }
}

- (void)onSecondaryDividerDoubleTap:(UITapGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;
    [prefs swapPane:1 withPane:2];
    [self refreshDashboardLayoutAndScenes];
    [self showHudMessage:HBStr(@"⇄ Đã đảo 2 ô phụ", @"⇄ Swapped 2 side panes")];
}

- (void)onPipSwapTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;
    [prefs swapPane:0 withPane:1];
    [prefs recordCurrentAsRecentSetup];
    [self refreshDashboardLayoutAndScenes];
    [self showHudMessage:HBStr(@"⇄ Đã đổi ô lớn ↔ ô nổi PiP", @"⇄ Swapped Main ↔ PiP")];
}

- (void)onPipCornerCycleTapped {
    if ([HBPreferences sharedInstance].layoutLocked) return;
    self.pipCorner = (self.pipCorner + 1) % 4;
    NSArray<NSString *> *cornerNames = @[
        HBStr(@"Góc dưới phải", @"Bottom Right"),
        HBStr(@"Góc trên phải", @"Top Right"),
        HBStr(@"Góc trên trái", @"Top Left"),
        HBStr(@"Góc dưới trái", @"Bottom Left")
    ];
    if ([HBPreferences sharedInstance].effectiveReduceMotion) {
        [self layoutWorkspaceOnly];
    } else {
        [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            [self layoutWorkspaceOnly];
        } completion:nil];
    }
    [self showHudMessage:[NSString stringWithFormat:@"PiP: %@", cornerNames[self.pipCorner]]];
}

- (void)onPipSizeTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) return;
    prefs.pipSizePreset = (prefs.pipSizePreset + 1) % 3;
    [prefs save];
    NSArray *labels = @[HBStr(@"Cỡ PiP: Nhỏ (S)", @"PiP Size: S"), HBStr(@"Cỡ PiP: Vừa (M)", @"PiP Size: M"), HBStr(@"Cỡ PiP: Lớn (L)", @"PiP Size: L")];
    if (prefs.effectiveReduceMotion) {
        [self layoutWorkspaceOnly];
    } else {
        [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            [self layoutWorkspaceOnly];
        } completion:nil];
    }
    [self showHudMessage:labels[MIN(2, MAX(0, prefs.pipSizePreset))]];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.pipPanGesture) {
        UIView *pipView = self.paneViews[1];
        if (!pipView || pipView.bounds.size.height < 60.0) return NO;
        CGPoint pt = [touch locationInView:pipView];
        return (pt.y <= 34.0 || pt.y >= pipView.bounds.size.height - 36.0);
    }
    return YES;
}

- (void)onPipPanePan:(UIPanGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked || prefs.layoutMode != HBLayoutModePictureInPicture) return;
    UIView *pipView = (self.paneViews.count > 1) ? self.paneViews[1] : g.view;
    CGRect wsBounds = self.workspaceView.bounds;
    if (!pipView || wsBounds.size.width < 100.0) return;

    if (g.state == UIGestureRecognizerStateBegan) {
        self.isDraggingPip = YES;
        self.pipDragStartCenter = pipView.center;
        self.pipControlsPill.hidden = YES;
        [self.workspaceView bringSubviewToFront:pipView];
        if (!prefs.effectiveReduceMotion) {
            [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                pipView.transform = CGAffineTransformMakeScale(1.03, 1.03);
            } completion:nil];
        }
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint t = [g translationInView:self.workspaceView];
        CGFloat halfW = pipView.bounds.size.width * 0.5;
        CGFloat halfH = pipView.bounds.size.height * 0.5;
        CGFloat nx = MIN(wsBounds.size.width - halfW - 8.0, MAX(halfW + 8.0, self.pipDragStartCenter.x + t.x));
        CGFloat ny = MIN(wsBounds.size.height - halfH - 8.0, MAX(halfH + 8.0, self.pipDragStartCenter.y + t.y));
        pipView.center = CGPointMake(nx, ny);
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGPoint c = pipView.center;
        BOOL isLeft = (c.x < wsBounds.size.width * 0.5);
        BOOL isTop = (c.y < wsBounds.size.height * 0.5);
        // 0=Dưới phải, 1=Trên phải, 2=Trên trái, 3=Dưới trái
        if (!isLeft && !isTop) self.pipCorner = 0;
        else if (!isLeft && isTop) self.pipCorner = 1;
        else if (isLeft && isTop) self.pipCorner = 2;
        else self.pipCorner = 3;

        self.isDraggingPip = NO;
        if (prefs.effectiveReduceMotion) {
            pipView.transform = CGAffineTransformIdentity;
            [self layoutWorkspaceOnly];
        } else {
            [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                pipView.transform = CGAffineTransformIdentity;
                [self layoutWorkspaceOnly];
            } completion:nil];
        }
    }
}

- (void)onEdgeLeftPan:(UIPanGestureRecognizer *)g {
    if (![HBPreferences sharedInstance].drivingGesturesEnabled) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        self.edgeStartVal = [[HBDriverAssist sharedInstance] currentScreenBrightness];
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = -[g translationInView:self.workspaceView].y;
        CGFloat target = MIN(1.0, MAX(0.08, self.edgeStartVal + dy / 240.0));
        [[HBDriverAssist sharedInstance] setScreenBrightness:target];
        [self showHudMessage:[NSString stringWithFormat:HBStr(@"Độ sáng: %ld%%", @"Brightness: %ld%%"), (long)llround(target * 100.0)]];
    }
}

- (void)onSwipeLeftForAllApps:(UISwipeGestureRecognizer *)g {
    if (self.isMinimized || self.appPickerOverlay != nil) return;
    if (![HBPreferences sharedInstance].swipeRightAllAppsEnabled) return;
    [self openAllAppsDrawerAnimated:YES];
}

- (HBAppPickerOverlay *)createAllAppsDrawerInstance {
    [self dismissOverlays];
    HBPreferences *prefs = [HBPreferences sharedInstance];
    HBLayoutMode activeMode = prefs.layoutMode;
    NSInteger maxPanes = prefs.effectiveMaxActivePanes;
    if ([HBLayoutEngine paneCountForLayout:activeMode] > maxPanes) {
        activeMode = (maxPanes <= 1) ? HBLayoutModeSingleFull : HBLayoutModeSplitTopBottom;
    }
    NSInteger visibleCount = [HBLayoutEngine paneCountForLayout:activeMode];
    NSInteger defaultPane = 0;
    for (NSInteger i = 0; i < visibleCount; i++) {
        if (self.paneViews[i].currentBundleID.length == 0) {
            defaultPane = i;
            break;
        }
    }

    HBAppPickerOverlay *drawer = [[HBAppPickerOverlay alloc] initWithFrame:self.view.bounds];
    drawer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [drawer reloadAllInstalledAppsForPaneIndex:defaultPane visiblePaneCount:visibleCount];

    __weak typeof(self) weakSelf = self;
    drawer.onSelectAppForPane = ^(NSString *bid, NSString *name, NSInteger paneIdx) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) return;
        [s dismissOverlays];
        if (paneIdx >= 0 && paneIdx < 4) {
            HBPreferences *p = [HBPreferences sharedInstance];
            [p setBundleID:bid forPaneIndex:paneIdx];
            [p recordCurrentAsRecentSetup];
            [s loadBundleID:bid intoPane:s.paneViews[paneIdx]];
        }
    };
    drawer.onCancel = ^{
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) return;
        HBAppPickerOverlay *cur = s.appPickerOverlay;
        if (cur) {
            [cur dismissAnimatedWithCompletion:^{
                [s dismissOverlays];
            }];
        } else {
            [s dismissOverlays];
        }
    };

    self.appPickerOverlay = drawer;
    [self.view addSubview:drawer];
    return drawer;
}

- (void)openAllAppsDrawerAnimated:(BOOL)animated {
    HBAppPickerOverlay *drawer = [self createAllAppsDrawerInstance];
    [drawer presentAnimatedFromRight:animated];
}

- (void)onEdgeRightPan:(UIPanGestureRecognizer *)g {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    CGPoint tr = [g translationInView:self.workspaceView];
    CGPoint vel = [g velocityInView:self.workspaceView];

    if (g.state == UIGestureRecognizerStateBegan) {
        self.edgeStartVal = [[HBDriverAssist sharedInstance] currentSystemVolume];
        self.rightEdgeModeDecided = NO;
        self.rightEdgeInteractiveDrawer = NO;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        if (!self.rightEdgeModeDecided) {
            if (fabs(tr.x) < 8.0 && fabs(tr.y) < 8.0) return;
            self.rightEdgeModeDecided = YES;
            // Vuốt từ PHẢI sang TRÁI (tr.x < 0) -> Mở ngăn kéo Tất cả ứng dụng theo tay thực!
            if (prefs.swipeRightAllAppsEnabled && tr.x < 0 && fabs(tr.x) > fabs(tr.y) * 1.15) {
                self.rightEdgeInteractiveDrawer = YES;
                HBAppPickerOverlay *drawer = [self createAllAppsDrawerInstance];
                [drawer beginInteractiveRevealFromRight];
            }
        }
        if (self.rightEdgeInteractiveDrawer && self.appPickerOverlay) {
            CGFloat dragSpan = MAX(180.0, self.view.bounds.size.width * 0.68);
            CGFloat progress = MIN(1.0, MAX(0.0, -tr.x / dragSpan));
            [self.appPickerOverlay updateInteractiveRevealProgress:progress];
        } else if (prefs.drivingGesturesEnabled && !self.rightEdgeInteractiveDrawer) {
            CGFloat dy = -tr.y;
            float target = (float)MIN(1.0, MAX(0.0, self.edgeStartVal + dy / 240.0));
            [[HBDriverAssist sharedInstance] setSystemVolume:target];
            [self showHudMessage:[NSString stringWithFormat:HBStr(@"Âm lượng: %ld%%", @"Volume: %ld%%"), (long)llround(target * 100.0)]];
        }
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        if (self.rightEdgeInteractiveDrawer && self.appPickerOverlay) {
            CGFloat dragSpan = MAX(180.0, self.view.bounds.size.width * 0.68);
            CGFloat progress = MIN(1.0, MAX(0.0, -tr.x / dragSpan));
            BOOL shouldOpen = (progress > 0.24) || (vel.x < -380.0);
            __weak typeof(self) weakSelf = self;
            [self.appPickerOverlay finishInteractiveRevealOpen:shouldOpen velocity:vel.x completion:^(BOOL opened) {
                if (!opened) [weakSelf dismissOverlays];
            }];
        }
        self.rightEdgeModeDecided = NO;
        self.rightEdgeInteractiveDrawer = NO;
    }
}

- (void)onNowPlayingTapped {
    [[HBDriverAssist sharedInstance] sendMediaCommand:HBMediaCommandTogglePlayPause];
    [self showHudMessage:HBStr(@"⏯ Phát / Tạm dừng nhạc", @"⏯ Play / Pause")];
}

- (void)onRestorePillTapped { [self setMinimized:NO]; }

- (void)onRestorePillPan:(UIPanGestureRecognizer *)g {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(dimRestorePillIfMinimized) object:nil];
    self.restorePillButton.alpha = 1.0;

    BOOL isResizedRootWindow = (![self.overlayWindow isKindOfClass:[HBDashboardWindow class]] && self.fullCarBounds.size.width > 100.0);
    CGRect eff = [self effectiveCarViewportFrame];
    if (isResizedRootWindow) {
        CGPoint tr = [g translationInView:self.overlayWindow];
        if (g.state == UIGestureRecognizerStateBegan) {
            self.restorePanStartOrigin = self.overlayWindow.frame.origin;
        } else if (g.state == UIGestureRecognizerStateChanged) {
            CGRect f = self.overlayWindow.frame;
            f.origin.x = MIN(CGRectGetMaxX(eff) - f.size.width - 8.0, MAX(eff.origin.x + 8.0, self.restorePanStartOrigin.x + tr.x));
            f.origin.y = MIN(CGRectGetMaxY(eff) - f.size.height - 8.0, MAX(eff.origin.y + 8.0, self.restorePanStartOrigin.y + tr.y));
            self.overlayWindow.frame = f;
        } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
            // Hút nam châm mượt sát cạnh trái / phải gần nhất trong vùng an toàn
            CGRect f = self.overlayWindow.frame;
            CGFloat midX = CGRectGetMidX(f);
            f.origin.x = (midX < CGRectGetMidX(eff)) ? (eff.origin.x + 10.0) : (CGRectGetMaxX(eff) - f.size.width - 10.0);
            if ([HBPreferences sharedInstance].effectiveReduceMotion) {
                self.overlayWindow.frame = f;
            } else {
                [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                    self.overlayWindow.frame = f;
                } completion:nil];
            }
            [self scheduleRestorePillAutoDim];
        }
        return;
    }

    CGPoint pt = [g locationInView:self.view];
    CGFloat hw = self.restorePillButton.bounds.size.width * 0.5;
    CGFloat hh = self.restorePillButton.bounds.size.height * 0.5;
    if (g.state == UIGestureRecognizerStateChanged) {
        self.restorePillButton.center = CGPointMake(
            MIN(self.view.bounds.size.width - hw - 6.0, MAX(hw + 6.0, pt.x)),
            MIN(self.view.bounds.size.height - hh - 6.0, MAX(hh + 6.0, pt.y))
        );
    } else if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        CGFloat snapX = (self.restorePillButton.center.x < self.view.bounds.size.width * 0.5)
            ? (hw + 10.0)
            : (self.view.bounds.size.width - hw - 10.0);
        CGPoint snapCenter = CGPointMake(snapX, self.restorePillButton.center.y);
        if ([HBPreferences sharedInstance].effectiveReduceMotion) {
            self.restorePillButton.center = snapCenter;
        } else {
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                self.restorePillButton.center = snapCenter;
            } completion:nil];
        }
        [self scheduleRestorePillAutoDim];
    }
}

#pragma mark - HBPaneViewDelegate

- (void)paneViewDidRequestAppPicker:(HBPaneView *)paneView {
    [self dismissOverlays];
    self.pickingForPaneIndex = paneView.paneIndex;

    HBAppPickerOverlay *picker = [[HBAppPickerOverlay alloc] initWithFrame:self.view.bounds];
    picker.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [picker reloadAppsForPaneIndex:paneView.paneIndex];

    __weak typeof(self) weakSelf = self;
    picker.onSelectApp = ^(NSString *bid, NSString *name) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) return;
        NSInteger idx = s.pickingForPaneIndex;
        [s dismissOverlays];
        if (idx >= 0 && idx < 4) {
            HBPreferences *prefs = [HBPreferences sharedInstance];
            [prefs setBundleID:bid forPaneIndex:idx];
            [prefs recordCurrentAsRecentSetup];
            [s loadBundleID:bid intoPane:s.paneViews[idx]];
        }
    };
    picker.onCancel = ^{ [weakSelf dismissOverlays]; };

    self.appPickerOverlay = picker;
    [self.view addSubview:picker];
    [picker presentAnimatedFromRight:YES];
}

- (void)paneViewDidRequestCloseApp:(HBPaneView *)paneView {
    BOOL isWidget = ([paneView.currentBundleID isEqualToString:kHBMediaWidgetBundleID] || [paneView.currentBundleID isEqualToString:kHBClockWidgetBundleID]);
    if (paneView.currentBundleID.length > 0 && !isWidget) {
        [[HBSceneHostManager sharedInstance] detachAppWithBundleID:paneView.currentBundleID suspendProcess:YES];
    }
    [[HBPreferences sharedInstance] setBundleID:nil forPaneIndex:paneView.paneIndex];
    [paneView setAssignedBundleID:nil displayName:nil];
    [self updateDockActiveIndicators];
}

- (void)paneView:(HBPaneView *)paneView didTriggerMediaCommand:(HBMediaCommand)command {
    [self resetAutoHideDockTimer];
    [[HBDriverAssist sharedInstance] sendMediaCommand:command];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf refreshMediaWidgetPanes];
        [weakSelf refreshNowPlaying];
    });
}

- (void)paneViewDidRequestSwapWithMain:(HBPaneView *)paneView {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked || paneView.paneIndex <= 0) return;
    NSString *promotedBid = paneView.currentBundleID;
    [prefs swapPane:0 withPane:paneView.paneIndex];
    [self refreshDashboardLayoutAndScenes];
    NSString *appName = promotedBid.length > 0 ? [self displayNameForBundleID:promotedBid] : HBStr(@"Ô phụ", @"Pane");
    [self showHudMessage:[NSString stringWithFormat:HBStr(@"⇄ Đã đưa %@ lên Ô Chính", @"⇄ Promoted %@ to Main"), appName]];
}

- (void)paneViewDidRequestFullscreenToggle:(HBPaneView *)paneView {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutMode == HBLayoutModeSingleFull && self.expandedPaneIndex >= 0) {
        if (self.expandedPaneIndex != 0) [prefs swapPane:0 withPane:self.expandedPaneIndex];
        HBLayoutMode restoreMode = self.previousLayoutBeforeExpand;
        self.expandedPaneIndex = -1;
        [self applyLayoutMode:restoreMode resetRatio:NO];
        [self showHudMessage:HBStr(@"⤡ Đã quay lại bố cục chia màn", @"⤡ Restored split layout")];
    } else {
        HBLayoutMode cur = (prefs.layoutMode == HBLayoutModeSingleFull) ? HBLayoutModeTripleTopMain : prefs.layoutMode;
        self.previousLayoutBeforeExpand = cur;
        self.expandedPaneIndex = paneView.paneIndex;
        if (paneView.paneIndex != 0) [prefs swapPane:0 withPane:paneView.paneIndex];
        [self applyLayoutMode:HBLayoutModeSingleFull resetRatio:NO];
        [self showHudMessage:HBStr(@"⤢ Phóng to • Chạm lại để về 3 ô", @"⤢ Expanded • Tap again to restore")];
    }
}

- (void)paneViewDidRequestCycleScale:(HBPaneView *)paneView {
    CGFloat sc = [[HBPreferences sharedInstance] cycleScaleForPaneIndex:paneView.paneIndex];
    NSInteger pct = (NSInteger)llround(sc * 100.0);
    [paneView setScalePercent:pct];
    if (paneView.currentBundleID.length > 0) {
        [[HBSceneHostManager sharedInstance] updateFrame:[paneView sceneHostingFrame] scale:sc forBundleID:paneView.currentBundleID];
    }
    [self showHudMessage:[NSString stringWithFormat:HBStr(@"Ô %ld: Tỉ lệ %ld%%", @"Pane %ld: Scale %ld%%"), (long)(paneView.paneIndex + 1), (long)pct]];
}

#pragma mark - HBDockBarDelegate

- (UIView *)makeGlassModalPanelWithFrame:(CGRect)frame cornerRadius:(CGFloat)radius {
    UIView *panel = [[UIView alloc] initWithFrame:frame];
    panel.clipsToBounds = YES;
    HBApplyContinuousCorners(panel.layer, radius);
    panel.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.15 alpha:0.76];
    panel.layer.borderWidth = 0.75;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;
    if (![HBPreferences sharedInstance].isLowRAMOptimizationActive) {
        UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
        blur.frame = panel.bounds;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        blur.userInteractionEnabled = NO;
        [panel addSubview:blur];
    }
    return panel;
}

- (void)animateModalPopInOverlay:(UIView *)overlay panel:(UIView *)panel {
    if ([HBPreferences sharedInstance].effectiveReduceMotion) return;
    overlay.alpha = 0.0;
    panel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.6 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        overlay.alpha = 1.0;
        panel.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dockBarDidTapCluster:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    [self onOpenScreenShrinkEditor];
}

#pragma mark - Live In-Car Screen Shrink Editor

- (NSInteger)shrinkValueForEdge:(NSInteger)edge prefs:(HBPreferences *)prefs {
    switch (edge) {
        case 0: return prefs.screenShrinkBottomPct;
        case 1: return prefs.screenShrinkTopPct;
        case 2: return prefs.screenShrinkLeftPct;
        case 3: return prefs.screenShrinkRightPct;
        default: return 0;
    }
}

- (void)setShrinkValue:(NSInteger)val forEdge:(NSInteger)edge prefs:(HBPreferences *)prefs {
    NSInteger c = MIN(35, MAX(0, val));
    switch (edge) {
        case 0:
            if (c + prefs.screenShrinkTopPct > 45) prefs.screenShrinkTopPct = MAX(0, 45 - c);
            prefs.screenShrinkBottomPct = c;
            break;
        case 1:
            if (c + prefs.screenShrinkBottomPct > 45) prefs.screenShrinkBottomPct = MAX(0, 45 - c);
            prefs.screenShrinkTopPct = c;
            break;
        case 2:
            if (c + prefs.screenShrinkRightPct > 40) prefs.screenShrinkRightPct = MAX(0, 40 - c);
            prefs.screenShrinkLeftPct = c;
            break;
        case 3:
            if (c + prefs.screenShrinkLeftPct > 40) prefs.screenShrinkLeftPct = MAX(0, 40 - c);
            prefs.screenShrinkRightPct = c;
            break;
        default:
            break;
    }
}

- (void)layoutLiveShrinkModalPanel:(UIView *)panel {
    if (!panel) return;
    CGFloat pw = panel.bounds.size.width;
    CGFloat ph = panel.bounds.size.height;
    if (pw < 100.0 || ph < 100.0) return;

    if (self.shrinkTitleLabel) {
        self.shrinkTitleLabel.frame = CGRectMake(14.0, 10.0, MAX(60.0, pw - 132.0), 24.0);
    }
    if (self.shrinkToggleBtn) {
        self.shrinkToggleBtn.frame = CGRectMake(pw - 114.0, 9.0, 68.0, 26.0);
    }
    if (self.shrinkCloseBtn) {
        self.shrinkCloseBtn.frame = CGRectMake(pw - 38.0, 8.0, 28.0, 28.0);
    }

    CGFloat footH = 32.0;
    CGFloat footY = ph - footH - 8.0;
    CGFloat bodyTop = 42.0;
    CGFloat bodyH = MAX(52.0, footY - bodyTop - 6.0);
    if (self.shrinkBodyScroll) {
        self.shrinkBodyScroll.frame = CGRectMake(0.0, bodyTop, pw, bodyH);
        self.shrinkBodyScroll.contentSize = CGSizeMake(pw, 108.0);
    }

    CGFloat edgeGap = 6.0;
    CGFloat edgeW = floor((MAX(120.0, pw - 28.0) - edgeGap * 3.0) / 4.0);
    for (NSInteger i = 0; i < (NSInteger)self.shrinkEdgeButtons.count; i++) {
        self.shrinkEdgeButtons[i].frame = CGRectMake(14.0 + i * (edgeW + edgeGap), 2.0, edgeW, 30.0);
    }

    CGFloat ctrlY = 42.0;
    CGFloat btnW = (pw < 290.0) ? 34.0 : 42.0;
    CGFloat valW = (pw < 290.0) ? 36.0 : 42.0;
    if (self.shrinkMinusBtn) {
        self.shrinkMinusBtn.frame = CGRectMake(14.0, ctrlY, btnW, 34.0);
    }
    if (self.shrinkValueLabel) {
        self.shrinkValueLabel.frame = CGRectMake(pw - 14.0 - valW, ctrlY, valW, 34.0);
    }
    if (self.shrinkPlusBtn) {
        self.shrinkPlusBtn.frame = CGRectMake(pw - 14.0 - valW - 4.0 - btnW, ctrlY, btnW, 34.0);
    }
    if (self.shrinkSlider) {
        CGFloat slX = 14.0 + btnW + 8.0;
        CGFloat slRight = pw - 14.0 - valW - 4.0 - btnW - 8.0;
        self.shrinkSlider.frame = CGRectMake(slX, ctrlY + 2.0, MAX(44.0, slRight - slX), 30.0);
    }
    if (self.shrinkSummaryLabel) {
        self.shrinkSummaryLabel.frame = CGRectMake(14.0, 84.0, MAX(60.0, pw - 28.0), 18.0);
    }

    CGFloat halfW = floor((MAX(120.0, pw - 36.0)) * 0.5);
    if (self.shrinkResetBtn) {
        self.shrinkResetBtn.frame = CGRectMake(14.0, footY, halfW, footH);
    }
    if (self.shrinkDoneBtn) {
        self.shrinkDoneBtn.frame = CGRectMake(14.0 + halfW + 8.0, footY, halfW, footH);
    }
}

- (void)onOpenScreenShrinkEditor {
    [self dismissOverlays];
    self.shrinkSelectedEdge = 0;

    UIView *overlay = [[UIView alloc] initWithFrame:self.view.bounds];
    overlay.backgroundColor = [UIColor colorWithRed:0.02 green:0.03 blue:0.07 alpha:0.54];
    UIView *bgTap = [[UIView alloc] initWithFrame:overlay.bounds];
    bgTap.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bgTap addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissOverlays)]];
    [overlay addSubview:bgTap];

    CGFloat pw = MIN(380.0, MAX(220.0, self.view.bounds.size.width - 20.0));
    CGFloat ph = MIN(252.0, MAX(148.0, self.view.bounds.size.height - 14.0));
    UIView *panel = [self makeGlassModalPanelWithFrame:CGRectMake((self.view.bounds.size.width - pw) * 0.5, (self.view.bounds.size.height - ph) * 0.5, pw, ph) cornerRadius:22.0];
    panel.tag = 950;
    [overlay addSubview:panel];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectZero];
    title.text = HBStr(@"Thu nhỏ màn hình xe", @"Shrink Car Screen");
    title.font = [UIFont boldSystemFontOfSize:14.0];
    title.textColor = [UIColor whiteColor];
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.78;
    [panel addSubview:title];
    self.shrinkTitleLabel = title;

    UIButton *toggleBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    toggleBtn.layer.cornerRadius = 13.0;
    toggleBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11.5];
    [toggleBtn addTarget:self action:@selector(onShrinkToggleTapped) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:toggleBtn];
    self.shrinkToggleBtn = toggleBtn;

    UIButton *closeB = [self makeModalCloseButtonAtX:pw - 38 y:8];
    [panel addSubview:closeB];
    self.shrinkCloseBtn = closeB;

    UIScrollView *bodyScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    bodyScroll.alwaysBounceVertical = NO;
    [panel addSubview:bodyScroll];
    self.shrinkBodyScroll = bodyScroll;

    NSArray<NSString *> *edgeTitles = @[
        HBStr(@"Dưới", @"Bottom"),
        HBStr(@"Trên", @"Top"),
        HBStr(@"Trái", @"Left"),
        HBStr(@"Phải", @"Right")
    ];
    NSMutableArray<UIButton *> *edgeBtns = [NSMutableArray arrayWithCapacity:4];
    for (NSInteger i = 0; i < 4; i++) {
        UIButton *eb = [UIButton buttonWithType:UIButtonTypeCustom];
        eb.tag = i;
        eb.layer.cornerRadius = 8.0;
        eb.titleLabel.font = [UIFont boldSystemFontOfSize:12.0];
        [eb setTitle:edgeTitles[i] forState:UIControlStateNormal];
        [eb setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [eb addTarget:self action:@selector(onShrinkEdgeSelected:) forControlEvents:UIControlEventTouchUpInside];
        [bodyScroll addSubview:eb];
        [edgeBtns addObject:eb];
    }
    self.shrinkEdgeButtons = edgeBtns;

    UIButton *minusBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    minusBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.19 blue:0.28 alpha:1.0];
    minusBtn.layer.cornerRadius = 9.0;
    [minusBtn setTitle:@"−" forState:UIControlStateNormal];
    [minusBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    minusBtn.titleLabel.font = [UIFont boldSystemFontOfSize:19.0];
    [minusBtn addTarget:self action:@selector(onShrinkMinusTapped) forControlEvents:UIControlEventTouchUpInside];
    [bodyScroll addSubview:minusBtn];
    self.shrinkMinusBtn = minusBtn;

    UILabel *valLbl = [[UILabel alloc] initWithFrame:CGRectZero];
    valLbl.font = [UIFont monospacedDigitSystemFontOfSize:13.5 weight:UIFontWeightBold];
    valLbl.textColor = [UIColor colorWithRed:0.38 green:0.65 blue:0.98 alpha:1.0];
    valLbl.textAlignment = NSTextAlignmentRight;
    [bodyScroll addSubview:valLbl];
    self.shrinkValueLabel = valLbl;

    UIButton *plusBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    plusBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.19 blue:0.28 alpha:1.0];
    plusBtn.layer.cornerRadius = 9.0;
    [plusBtn setTitle:@"+" forState:UIControlStateNormal];
    [plusBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    plusBtn.titleLabel.font = [UIFont boldSystemFontOfSize:19.0];
    [plusBtn addTarget:self action:@selector(onShrinkPlusTapped) forControlEvents:UIControlEventTouchUpInside];
    [bodyScroll addSubview:plusBtn];
    self.shrinkPlusBtn = plusBtn;

    UISlider *slider = [[UISlider alloc] initWithFrame:CGRectZero];
    slider.minimumValue = 0.0f;
    slider.maximumValue = 35.0f;
    slider.continuous = YES;
    [slider addTarget:self action:@selector(onShrinkSliderChanged:) forControlEvents:UIControlEventValueChanged];
    [slider addTarget:self action:@selector(onShrinkSliderTouchEnded:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [bodyScroll addSubview:slider];
    self.shrinkSlider = slider;

    UILabel *summary = [[UILabel alloc] initWithFrame:CGRectZero];
    summary.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
    summary.textColor = [UIColor colorWithRed:0.70 green:0.76 blue:0.86 alpha:1.0];
    summary.textAlignment = NSTextAlignmentCenter;
    summary.adjustsFontSizeToFitWidth = YES;
    [bodyScroll addSubview:summary];
    self.shrinkSummaryLabel = summary;

    UIButton *resetB = [self makeModalActionButton:HBStr(@"Mặc định", @"Reset") bg:[UIColor colorWithRed:0.16 green:0.20 blue:0.29 alpha:1.0] frame:CGRectZero];
    [resetB addTarget:self action:@selector(onShrinkResetTapped) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:resetB];
    self.shrinkResetBtn = resetB;

    UIButton *doneB = [self makeModalActionButton:HBStr(@"Xong", @"Done") bg:[UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0] frame:CGRectZero];
    [doneB addTarget:self action:@selector(onShrinkDoneTapped) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:doneB];
    self.shrinkDoneBtn = doneB;

    [self layoutLiveShrinkModalPanel:panel];

    self.modalOverlay = overlay;
    [self.view addSubview:overlay];
    [self updateLiveShrinkModalControls];
    [self animateModalPopInOverlay:overlay panel:panel];
}

- (void)updateLiveShrinkModalControls {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    BOOL on = prefs.screenShrinkEnabled;
    if (self.shrinkToggleBtn) {
        [self.shrinkToggleBtn setTitle:(on ? HBStr(@"Đang BẬT", @"ON") : HBStr(@"Đang TẮT", @"OFF")) forState:UIControlStateNormal];
        self.shrinkToggleBtn.backgroundColor = on
            ? [UIColor colorWithRed:0.09 green:0.64 blue:0.29 alpha:1.0]
            : [UIColor colorWithRed:0.25 green:0.29 blue:0.38 alpha:1.0];
    }
    for (NSInteger i = 0; i < (NSInteger)self.shrinkEdgeButtons.count; i++) {
        UIButton *eb = self.shrinkEdgeButtons[i];
        BOOL sel = (i == self.shrinkSelectedEdge);
        eb.backgroundColor = sel
            ? [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0]
            : [UIColor colorWithRed:0.14 green:0.17 blue:0.24 alpha:1.0];
        eb.enabled = on;
        eb.alpha = on ? 1.0 : 0.45;
    }
    NSInteger val = [self shrinkValueForEdge:self.shrinkSelectedEdge prefs:prefs];
    if (self.shrinkSlider) {
        self.shrinkSlider.value = (float)val;
        self.shrinkSlider.enabled = on;
        self.shrinkSlider.alpha = on ? 1.0 : 0.45;
    }
    if (self.shrinkMinusBtn) {
        self.shrinkMinusBtn.enabled = on;
        self.shrinkMinusBtn.alpha = on ? 1.0 : 0.45;
    }
    if (self.shrinkPlusBtn) {
        self.shrinkPlusBtn.enabled = on;
        self.shrinkPlusBtn.alpha = on ? 1.0 : 0.45;
    }
    if (self.shrinkValueLabel) {
        self.shrinkValueLabel.text = [NSString stringWithFormat:@"%ld%%", (long)val];
        self.shrinkValueLabel.alpha = on ? 1.0 : 0.45;
    }
    if (self.shrinkSummaryLabel) {
        self.shrinkSummaryLabel.text = on
            ? [NSString stringWithFormat:HBStr(@"Dưới %ld%% • Trên %ld%% • Trái %ld%% • Phải %ld%%", @"Bottom %ld%% • Top %ld%% • Left %ld%% • Right %ld%%"),
                (long)prefs.screenShrinkBottomPct, (long)prefs.screenShrinkTopPct, (long)prefs.screenShrinkLeftPct, (long)prefs.screenShrinkRightPct]
            : HBStr(@"Đang tắt — Bật để thu gọn màn hình tránh nút trên xe", @"Off — Enable to shrink screen away from car buttons");
    }
}

- (void)applyShrinkChangeAndPersist:(BOOL)persist {
    [self updateLiveShrinkModalControls];
    [self applyEffectiveCarViewportFrame];
    [self layoutWorkspaceOnly];
    if (persist) {
        [[HBPreferences sharedInstance] save];
    }
}

- (void)onShrinkToggleTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    prefs.screenShrinkEnabled = !prefs.screenShrinkEnabled;
    [self applyShrinkChangeAndPersist:YES];
}

- (void)onShrinkEdgeSelected:(UIButton *)sender {
    self.shrinkSelectedEdge = sender.tag;
    [self updateLiveShrinkModalControls];
}

- (void)onShrinkMinusTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSInteger cur = [self shrinkValueForEdge:self.shrinkSelectedEdge prefs:prefs];
    [self setShrinkValue:(cur - 1) forEdge:self.shrinkSelectedEdge prefs:prefs];
    [self applyShrinkChangeAndPersist:YES];
}

- (void)onShrinkPlusTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    NSInteger cur = [self shrinkValueForEdge:self.shrinkSelectedEdge prefs:prefs];
    [self setShrinkValue:(cur + 1) forEdge:self.shrinkSelectedEdge prefs:prefs];
    [self applyShrinkChangeAndPersist:YES];
}

- (void)onShrinkSliderChanged:(UISlider *)sender {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    [self setShrinkValue:(NSInteger)llroundf(sender.value) forEdge:self.shrinkSelectedEdge prefs:prefs];
    [self applyShrinkChangeAndPersist:NO];
}

- (void)onShrinkSliderTouchEnded:(UISlider *)sender {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    [self setShrinkValue:(NSInteger)llroundf(sender.value) forEdge:self.shrinkSelectedEdge prefs:prefs];
    [self applyShrinkChangeAndPersist:YES];
}

- (void)onShrinkResetTapped {
    HBPreferences *prefs = [HBPreferences sharedInstance];
    prefs.screenShrinkBottomPct = 12;
    prefs.screenShrinkTopPct = 0;
    prefs.screenShrinkLeftPct = 0;
    prefs.screenShrinkRightPct = 0;
    [self applyShrinkChangeAndPersist:YES];
}

- (void)onShrinkDoneTapped {
    [[HBPreferences sharedInstance] save];
    [self dismissOverlays];
}

- (void)dockBarDidTapLayoutMenu:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) { [self showHudMessage:HBStr(@"🔒 Đang khóa bố cục", @"🔒 Layout is locked")]; return; }
    [self dismissOverlays];

    UIView *overlay = [[UIView alloc] initWithFrame:self.view.bounds];
    overlay.backgroundColor = [UIColor colorWithRed:0.02 green:0.03 blue:0.07 alpha:0.54];
    UIView *bgTap = [[UIView alloc] initWithFrame:overlay.bounds];
    bgTap.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [bgTap addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissOverlays)]];
    [overlay addSubview:bgTap];

    CGFloat pw = MIN(490.0, self.view.bounds.size.width - 28.0);
    CGFloat ph = MIN(340.0, self.view.bounds.size.height - 20.0);
    UIView *panel = [self makeGlassModalPanelWithFrame:CGRectMake((self.view.bounds.size.width - pw) * 0.5, (self.view.bounds.size.height - ph) * 0.5, pw, ph) cornerRadius:22.0];
    [overlay addSubview:panel];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(14, 10, pw - 52, 24)];
    title.text = HBStr(@"LuxACarPlay • Bố cục 3 ô & PiP", @"LuxACarPlay • 3-Pane & PiP");
    title.font = [UIFont boldSystemFontOfSize:14.0];
    title.textColor = [UIColor whiteColor];
    [panel addSubview:title];

    [panel addSubview:[self makeModalCloseButtonAtX:pw - 38 y:8]];

    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(10, 42, pw - 20, ph - 50)];
    [panel addSubview:scroll];

    CGFloat y = 0;
    NSInteger cols = (scroll.bounds.size.width < 360.0) ? 1 : 2;
    CGFloat colW = (cols == 1) ? scroll.bounds.size.width : ((scroll.bounds.size.width - 8.0) * 0.5);

    // 1. Chuyển nhanh 1 chạm: Chế độ Lái xe (3 ô) <-> Chế độ Giải trí (PiP)
    UILabel *pHdr = [[UILabel alloc] initWithFrame:CGRectMake(4, y, scroll.bounds.size.width - 8, 16)];
    pHdr.text = HBStr(@"CHẾ ĐỘ NHANH 1 CHẠM (NHẤN GIỮ DOCK ĐỂ ĐỔI NHANH)", @"QUICK 1-TAP PROFILES (HOLD DOCK TO TOGGLE)");
    pHdr.font = [UIFont boldSystemFontOfSize:10.0];
    pHdr.textColor = [UIColor colorWithRed:0.35 green:0.86 blue:0.62 alpha:1.0];
    [scroll addSubview:pHdr];
    y += 20;

    UIButton *driveBtn = [self makeModalActionButton:HBStr(@"🚗  Chế độ Lái xe (3 ô)", @"🚗  Driving (3 Panes)") bg:[UIColor colorWithRed:0.09 green:0.46 blue:0.32 alpha:0.90] frame:CGRectMake(0, y, colW, 42)];
    [driveBtn addTarget:self action:@selector(onPresetDriveTapped) forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:driveBtn];

    CGFloat entX = (cols == 1) ? 0 : (colW + 8);
    CGFloat entY = (cols == 1) ? (y + 48) : y;
    UIButton *entBtn = [self makeModalActionButton:HBStr(@"🎬  Giải trí / Chờ xe (PiP)", @"🎬  Entertainment (PiP)") bg:[UIColor colorWithRed:0.32 green:0.22 blue:0.62 alpha:0.90] frame:CGRectMake(entX, entY, colW, 42)];
    [entBtn addTarget:self action:@selector(onPresetEntertainmentTapped) forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:entBtn];
    y = entY + 52;

    // 2. Chỉ giữ đúng 5 kiểu chia ưu tiên 3 ô & PiP — không còn các kiểu lặt vặt
    NSArray<NSDictionary *> *sections = @[
        @{
            @"title": HBStr(@"ƯU TIÊN — 3 Ô & HÌNH TRONG HÌNH", @"PRIORITY — 3 PANES & PIP"),
            @"modes": @[@(HBLayoutModeTripleTopMain), @(HBLayoutModeTripleLeftMain), @(HBLayoutModePictureInPicture), @(HBLayoutModeSplitTopBottom)],
            @"featured": @YES
        },
        @{
            @"title": HBStr(@"1 Ô ĐƠN GIẢN", @"SINGLE PANE"),
            @"modes": @[@(HBLayoutModeSingleFull)],
            @"featured": @NO
        }
    ];

    for (NSDictionary *sec in sections) {
        BOOL featured = [sec[@"featured"] boolValue];
        NSArray<NSNumber *> *modes = sec[@"modes"];
        CGFloat rowH = featured ? 50.0 : 44.0;
        CGFloat btnH = featured ? 44.0 : 38.0;

        UILabel *hdr = [[UILabel alloc] initWithFrame:CGRectMake(4, y, scroll.bounds.size.width - 8, 16)];
        hdr.text = sec[@"title"];
        hdr.font = [UIFont boldSystemFontOfSize:10.0];
        hdr.textColor = featured
            ? [UIColor colorWithRed:0.30 green:0.74 blue:1.00 alpha:1.0]
            : [UIColor colorWithRed:0.58 green:0.64 blue:0.72 alpha:1.0];
        [scroll addSubview:hdr];
        y += 20;

        for (NSInteger idx = 0; idx < (NSInteger)modes.count; idx++) {
            HBLayoutMode mode = (HBLayoutMode)[modes[idx] integerValue];
            BOOL sel = (prefs.layoutMode == mode);
            NSInteger col = idx % cols;
            NSInteger row = idx / cols;

            UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = CGRectMake(col * (colW + 8), y + row * rowH, colW, btnH);
            btn.tag = mode;
            HBApplyContinuousCorners(btn.layer, featured ? 13.0 : 11.0);
            btn.backgroundColor = sel
                ? [UIColor colorWithRed:0.18 green:0.54 blue:0.98 alpha:0.90]
                : (featured ? [UIColor colorWithRed:0.12 green:0.24 blue:0.46 alpha:0.45] : [UIColor colorWithWhite:1.0 alpha:0.08]);
            btn.layer.borderWidth = featured ? 0.75 : 0.5;
            btn.layer.borderColor = sel
                ? [UIColor colorWithRed:0.45 green:0.82 blue:1.0 alpha:0.75].CGColor
                : [UIColor colorWithWhite:1.0 alpha:(featured ? 0.14 : 0.10)].CGColor;
            btn.alpha = 1.0;
            btn.enabled = YES;
            btn.titleLabel.font = [UIFont systemFontOfSize:(featured ? 11.5 : 11.0) weight:(featured ? UIFontWeightBold : UIFontWeightSemibold)];
            btn.titleLabel.adjustsFontSizeToFitWidth = YES;
            btn.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
            [btn setTitle:[NSString stringWithFormat:@"%@  %@", [HBLayoutEngine shortIconLabelForLayout:mode], [HBLayoutEngine displayNameForLayout:mode]] forState:UIControlStateNormal];
            [btn addTarget:self action:@selector(onLayoutChoiceTapped:) forControlEvents:UIControlEventTouchUpInside];
            [scroll addSubview:btn];
        }
        NSInteger secRows = (modes.count + cols - 1) / cols;
        y += secRows * rowH + (featured ? 10.0 : 6.0);
    }
    scroll.contentSize = CGSizeMake(scroll.bounds.size.width, y + 4);

    self.modalOverlay = overlay;
    [self.view addSubview:overlay];
    [self animateModalPopInOverlay:overlay panel:panel];
}

- (void)applyDrivingPreset {
    [self dismissOverlays];
    self.expandedPaneIndex = -1;
    [self ensureSmartDefaultPanesIfEmptyForVisibleCount:3 forceApplyPreset:YES isEntertainment:NO];
    [self applyLayoutMode:HBLayoutModeTripleTopMain resetRatio:YES];
    [self showHudMessage:HBStr(@"🚗 Chế độ Lái xe: Google Maps + Đồng hồ Chrono", @"🚗 Driving: Google Maps + Chrono Clock")];
}

- (void)applyEntertainmentPreset {
    [self dismissOverlays];
    self.expandedPaneIndex = -1;
    [self ensureSmartDefaultPanesIfEmptyForVisibleCount:2 forceApplyPreset:YES isEntertainment:YES];
    [self applyLayoutMode:HBLayoutModePictureInPicture resetRatio:YES];
    [self showHudMessage:HBStr(@"🎬 Giải trí: Video lớn + Google Maps PiP", @"🎬 Entertainment: Video + Maps PiP")];
}

- (void)onPresetDriveTapped { [self applyDrivingPreset]; }
- (void)onPresetEntertainmentTapped { [self applyEntertainmentPreset]; }

- (void)dockBarDidLongPressLayoutMenu:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    HBPreferences *prefs = [HBPreferences sharedInstance];
    if (prefs.layoutLocked) { [self showHudMessage:HBStr(@"🔒 Đang khóa bố cục", @"🔒 Layout is locked")]; return; }
    if (prefs.layoutMode == HBLayoutModePictureInPicture) {
        [self applyDrivingPreset];
    } else {
        [self applyEntertainmentPreset];
    }
}

- (void)onLayoutChoiceTapped:(UIButton *)sender {
    HBLayoutMode chosen = (HBLayoutMode)sender.tag;
    [self dismissOverlays];
    self.expandedPaneIndex = -1;
    [self applyLayoutMode:chosen resetRatio:YES];
}

- (void)dockBar:(HBDockBar *)dockBar didTapRecentAppBundleID:(NSString *)bundleID {
    [self resetAutoHideDockTimer];
    if (bundleID.length == 0) return;
    [self dismissOverlays];
    HBPreferences *prefs = [HBPreferences sharedInstance];
    HBLayoutMode activeMode = prefs.layoutMode;
    NSInteger maxPanes = prefs.effectiveMaxActivePanes;
    if ([HBLayoutEngine paneCountForLayout:activeMode] > maxPanes) {
        activeMode = (maxPanes <= 1) ? HBLayoutModeSingleFull : HBLayoutModeSplitTopBottom;
    }
    NSInteger visibleCount = [HBLayoutEngine paneCountForLayout:activeMode];
    // Nếu app đã đang hiển thị sẵn ở 1 ô thì giữ nguyên, không thì mở vào ô trống đầu tiên (hoặc Ô 1)
    for (NSInteger i = 0; i < visibleCount; i++) {
        if ([self.paneViews[i].currentBundleID isEqualToString:bundleID]) {
            [self showHudMessage:[NSString stringWithFormat:HBStr(@"Đang mở %@", @"Running %@"), [self displayNameForBundleID:bundleID]]];
            return;
        }
    }
    NSInteger targetIdx = 0;
    for (NSInteger i = 0; i < visibleCount; i++) {
        if (self.paneViews[i].currentBundleID.length == 0) {
            targetIdx = i;
            break;
        }
    }
    [prefs setBundleID:bundleID forPaneIndex:targetIdx];
    [prefs recordCurrentAsRecentSetup];
    [self loadBundleID:bundleID intoPane:self.paneViews[targetIdx]];
}

- (void)dockBarDidTapVoice:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    [[HBDriverAssist sharedInstance] activateVoiceAssistant];
    [self showHudMessage:HBStr(@"Đang gọi Siri / Trợ lý giọng nói", @"Activating Siri / Voice")];
}

- (void)dockBarDidTapPrevTrack:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    [[HBDriverAssist sharedInstance] sendMediaCommand:HBMediaCommandPreviousTrack];
    [self showHudMessage:HBStr(@"⏮ Bài trước", @"⏮ Previous")];
}

- (void)dockBarDidTapPlayPause:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    [[HBDriverAssist sharedInstance] sendMediaCommand:HBMediaCommandTogglePlayPause];
    [self showHudMessage:HBStr(@"⏯ Phát / Tạm dừng", @"⏯ Play / Pause")];
}

- (void)dockBarDidTapNextTrack:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    [[HBDriverAssist sharedInstance] sendMediaCommand:HBMediaCommandNextTrack];
    [self showHudMessage:HBStr(@"⏭ Bài tiếp theo", @"⏭ Next")];
}

- (void)dockBarDidTapToggleLock:(HBDockBar *)dockBar {
    [self resetAutoHideDockTimer];
    HBPreferences *prefs = [HBPreferences sharedInstance];
    prefs.layoutLocked = !prefs.layoutLocked;
    [prefs save];
    [self layoutWorkspaceOnly];
    [self showHudMessage:prefs.layoutLocked ? HBStr(@"🔒 Đã khóa bố cục", @"🔒 Layout locked") : HBStr(@"🔓 Đã mở khóa bố cục", @"🔓 Layout unlocked")];
}

- (void)dockBarDidTapMinimize:(HBDockBar *)dockBar {
    [self setMinimized:YES];
}

- (UIButton *)makeModalCloseButtonAtX:(CGFloat)x y:(CGFloat)y {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(x, y, 28, 28);
    [b setTitle:@"✕" forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    b.layer.cornerRadius = 14.0;
    [b addTarget:self action:@selector(dismissOverlays) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (UIButton *)makeModalActionButton:(NSString *)title bg:(UIColor *)bg frame:(CGRect)frame {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.backgroundColor = bg;
    HBApplyContinuousCorners(b.layer, 12.0);
    b.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.78;
    b.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    return b;
}

- (void)dismissOverlays {
    if (self.appPickerOverlay) { [self.appPickerOverlay removeFromSuperview]; self.appPickerOverlay = nil; }
    if (self.modalOverlay) { [self.modalOverlay removeFromSuperview]; self.modalOverlay = nil; }
}

@end
