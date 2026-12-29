#import "HBPaneView.h"

static const CGFloat kHBHeaderHeight = 24.0;

@interface HBPanePassThroughView : UIView
@end

@implementation HBPanePassThroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;
}
@end

@interface HBPaneView ()
@property (nonatomic, assign, readwrite) NSInteger paneIndex;
@property (nonatomic, strong) UIView *cardContentView;
@property (nonatomic, strong, readwrite) UIView *sceneContainerView;
@property (nonatomic, strong) HBPanePassThroughView *headerView;
@property (nonatomic, strong) UIView *titlePillView;
@property (nonatomic, strong) UIView *controlsPillView;
@property (nonatomic, strong) UIView *activeDot;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *scaleButton;
@property (nonatomic, strong) UIButton *swapMainButton;
@property (nonatomic, strong) UIButton *pickAppButton;
@property (nonatomic, strong) UIButton *expandButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *floatingCloseButton;
@property (nonatomic, strong) UIButton *emptyAddButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong, nullable) HBThemePalette *lastPalette;

// Frosted Media Glass Widget (Now Playing CarPlay Card)
@property (nonatomic, strong) UIView *mediaWidgetView;
@property (nonatomic, strong) CAGradientLayer *mediaBgGradient;
@property (nonatomic, strong) UIImageView *mediaBackdropArtView;
@property (nonatomic, strong) UIVisualEffectView *mediaBlurView;
@property (nonatomic, strong) CAGradientLayer *mediaScrimGradient;
@property (nonatomic, strong) UIView *mediaArtContainer;
@property (nonatomic, strong) CAGradientLayer *mediaArtFallbackGradient;
@property (nonatomic, strong) UIImageView *mediaArtImageView;
@property (nonatomic, strong) UILabel *mediaBadgeLabel;
@property (nonatomic, strong) UILabel *mediaClockLabel;
@property (nonatomic, strong) NSDateFormatter *mediaClockFormatter;
@property (nonatomic, strong) UILabel *mediaTitleLabel;
@property (nonatomic, strong) UILabel *mediaArtistLabel;
@property (nonatomic, strong) UIView *mediaProgressTrack;
@property (nonatomic, strong) UIView *mediaProgressFill;
@property (nonatomic, strong) UILabel *mediaTimeLeftLabel;
@property (nonatomic, strong) UILabel *mediaTimeRightLabel;
@property (nonatomic, strong) UIView *mediaControlsPill;
@property (nonatomic, strong) UIButton *mediaPrevBtn;
@property (nonatomic, strong) UIButton *mediaPlayBtn;
@property (nonatomic, strong) UIButton *mediaNextBtn;
@property (nonatomic, assign) CGFloat mediaProgressFraction;
@property (nonatomic, assign) BOOL mediaIsPlaying;

// Mechanical Chronograph Watch Widget (Mẫu D - Dual Subdial)
@property (nonatomic, strong) UIView *clockWidgetView;
@property (nonatomic, strong) CAGradientLayer *clockBgGradient;
@property (nonatomic, strong) UIView *clockDialHostView;
@property (nonatomic, strong) UIImageView *clockDialImageView;
@property (nonatomic, strong) CALayer *clockSubLeftHandLayer;
@property (nonatomic, strong) CALayer *clockSubRightHandLayer;
@property (nonatomic, strong) CALayer *clockHourHandLayer;
@property (nonatomic, strong) CALayer *clockMinHandLayer;
@property (nonatomic, strong) CALayer *clockSecHandLayer;
@property (nonatomic, strong) CALayer *clockCenterCapLayer;
@property (nonatomic, strong) CAGradientLayer *clockGlassSheenLayer;
@property (nonatomic, strong, nullable) CADisplayLink *clockDisplayLink;
@property (nonatomic, assign) BOOL clockPaused;
@property (nonatomic, assign) CGFloat clockCachedDialSize;
@property (nonatomic, assign) BOOL clockCachedIsLight;
@property (nonatomic, assign) NSInteger clockCachedDay;
@end

@implementation HBPaneView

- (instancetype)initWithPaneIndex:(NSInteger)paneIndex {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _paneIndex = paneIndex;
        _headerVisible = YES;
        _customCornerRadius = 20.0;

        self.clipsToBounds = NO;
        self.backgroundColor = [UIColor clearColor];

        _cardContentView = [[UIView alloc] initWithFrame:CGRectZero];
        _cardContentView.clipsToBounds = YES;
        HBApplyContinuousCorners(_cardContentView.layer, _customCornerRadius);
        _cardContentView.layer.borderWidth = 0.75;
        [self addSubview:_cardContentView];

        _sceneContainerView = [[UIView alloc] initWithFrame:CGRectZero];
        _sceneContainerView.backgroundColor = [UIColor clearColor];
        _sceneContainerView.clipsToBounds = YES;
        [_cardContentView addSubview:_sceneContainerView];

        // Native Frosted Media Glass Widget View (CarPlay Now Playing Card)
        _mediaWidgetView = [[UIView alloc] initWithFrame:CGRectZero];
        _mediaWidgetView.hidden = YES;
        _mediaWidgetView.clipsToBounds = YES;
        _mediaBgGradient = [CAGradientLayer layer];
        _mediaBgGradient.startPoint = CGPointMake(0.1, 0.05);
        _mediaBgGradient.endPoint = CGPointMake(0.9, 0.95);
        _mediaBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.05 green:0.11 blue:0.24 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.03 green:0.07 blue:0.16 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.04 blue:0.10 alpha:1.0].CGColor
        ];
        [_mediaWidgetView.layer addSublayer:_mediaBgGradient];

        _mediaBackdropArtView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _mediaBackdropArtView.contentMode = UIViewContentModeScaleAspectFill;
        _mediaBackdropArtView.clipsToBounds = YES;
        _mediaBackdropArtView.alpha = 0.65;
        [_mediaWidgetView addSubview:_mediaBackdropArtView];

        _mediaBlurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
        _mediaBlurView.userInteractionEnabled = NO;
        [_mediaWidgetView addSubview:_mediaBlurView];

        _mediaScrimGradient = [CAGradientLayer layer];
        _mediaScrimGradient.startPoint = CGPointMake(0.5, 0.0);
        _mediaScrimGradient.endPoint = CGPointMake(0.5, 1.0);
        _mediaScrimGradient.colors = @[
            (id)[UIColor colorWithRed:0.03 green:0.05 blue:0.12 alpha:0.25].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.04 blue:0.10 alpha:0.68].CGColor
        ];
        [_mediaWidgetView.layer addSublayer:_mediaScrimGradient];

        _mediaArtContainer = [[UIView alloc] initWithFrame:CGRectZero];
        _mediaArtContainer.backgroundColor = [UIColor clearColor];
        _mediaArtContainer.layer.shadowColor = [UIColor blackColor].CGColor;
        _mediaArtContainer.layer.shadowOffset = CGSizeMake(0, 6);
        _mediaArtContainer.layer.shadowRadius = 12.0;
        _mediaArtContainer.layer.shadowOpacity = 0.35f;
        [_mediaWidgetView addSubview:_mediaArtContainer];

        _mediaArtImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _mediaArtImageView.contentMode = UIViewContentModeScaleAspectFill;
        _mediaArtImageView.clipsToBounds = YES;
        _mediaArtImageView.layer.borderWidth = 0.75;
        _mediaArtImageView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
        HBApplyContinuousCorners(_mediaArtImageView.layer, 14.0);
        _mediaArtFallbackGradient = [CAGradientLayer layer];
        _mediaArtFallbackGradient.startPoint = CGPointMake(0.0, 0.0);
        _mediaArtFallbackGradient.endPoint = CGPointMake(1.0, 1.0);
        _mediaArtFallbackGradient.colors = @[
            (id)[UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.71 blue:0.83 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.49 green:0.23 blue:0.93 alpha:1.0].CGColor
        ];
        [_mediaArtImageView.layer addSublayer:_mediaArtFallbackGradient];
        [_mediaArtContainer addSubview:_mediaArtImageView];

        _mediaClockFormatter = [[NSDateFormatter alloc] init];
        _mediaClockFormatter.dateFormat = @"HH:mm";

        _mediaBadgeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaBadgeLabel.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightBold];
        _mediaBadgeLabel.text = HBStr(@"♫ SẴN SÀNG", @"♫ READY");
        [_mediaWidgetView addSubview:_mediaBadgeLabel];

        _mediaClockLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaClockLabel.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightBold];
        _mediaClockLabel.textAlignment = NSTextAlignmentRight;
        _mediaClockLabel.text = [_mediaClockFormatter stringFromDate:[NSDate date]];
        [_mediaWidgetView addSubview:_mediaClockLabel];

        _mediaTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaTitleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
        _mediaTitleLabel.numberOfLines = 2;
        _mediaTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _mediaTitleLabel.text = HBStr(@"Chưa có nhạc đang phát", @"Nothing Playing");
        [_mediaWidgetView addSubview:_mediaTitleLabel];

        _mediaArtistLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaArtistLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        _mediaArtistLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _mediaArtistLabel.text = HBStr(@"Mở Apple Music, Spotify hoặc Zing MP3", @"Play audio on your iPhone");
        [_mediaWidgetView addSubview:_mediaArtistLabel];

        _mediaProgressTrack = [[UIView alloc] initWithFrame:CGRectZero];
        _mediaProgressTrack.clipsToBounds = YES;
        HBApplyContinuousCorners(_mediaProgressTrack.layer, 2.0);
        [_mediaWidgetView addSubview:_mediaProgressTrack];

        _mediaProgressFill = [[UIView alloc] initWithFrame:CGRectZero];
        HBApplyContinuousCorners(_mediaProgressFill.layer, 2.0);
        [_mediaProgressTrack addSubview:_mediaProgressFill];

        _mediaTimeLeftLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaTimeLeftLabel.font = [UIFont monospacedDigitSystemFontOfSize:9.5 weight:UIFontWeightMedium];
        _mediaTimeLeftLabel.text = @"0:00";
        [_mediaWidgetView addSubview:_mediaTimeLeftLabel];

        _mediaTimeRightLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _mediaTimeRightLabel.font = [UIFont monospacedDigitSystemFontOfSize:9.5 weight:UIFontWeightMedium];
        _mediaTimeRightLabel.textAlignment = NSTextAlignmentRight;
        _mediaTimeRightLabel.text = @"--:--";
        [_mediaWidgetView addSubview:_mediaTimeRightLabel];

        _mediaControlsPill = [[UIView alloc] initWithFrame:CGRectZero];
        _mediaControlsPill.clipsToBounds = YES;
        _mediaControlsPill.layer.borderWidth = 0.5;
        HBApplyContinuousCorners(_mediaControlsPill.layer, 15.0);
        [_mediaWidgetView addSubview:_mediaControlsPill];

        _mediaPrevBtn = [self makeMediaSymbolButton:@"backward.fill" pointSize:15.0];
        [_mediaPrevBtn addTarget:self action:@selector(onMediaPrevTapped) forControlEvents:UIControlEventTouchUpInside];
        [_mediaControlsPill addSubview:_mediaPrevBtn];

        _mediaPlayBtn = [self makeMediaSymbolButton:@"play.fill" pointSize:17.0];
        HBApplyContinuousCorners(_mediaPlayBtn.layer, 11.0);
        [_mediaPlayBtn addTarget:self action:@selector(onMediaPlayPauseTapped) forControlEvents:UIControlEventTouchUpInside];
        [_mediaControlsPill addSubview:_mediaPlayBtn];

        _mediaNextBtn = [self makeMediaSymbolButton:@"forward.fill" pointSize:15.0];
        [_mediaNextBtn addTarget:self action:@selector(onMediaNextTapped) forControlEvents:UIControlEventTouchUpInside];
        [_mediaControlsPill addSubview:_mediaNextBtn];

        [_cardContentView addSubview:_mediaWidgetView];

        // Mechanical Chronograph Watch Widget View (Mẫu D - Dual Subdial)
        _clockWidgetView = [[UIView alloc] initWithFrame:CGRectZero];
        _clockWidgetView.hidden = YES;
        _clockWidgetView.clipsToBounds = YES;
        _clockBgGradient = [CAGradientLayer layer];
        _clockBgGradient.startPoint = CGPointMake(0.15, 0.05);
        _clockBgGradient.endPoint = CGPointMake(0.85, 0.95);
        _clockBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.11 green:0.13 blue:0.17 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.04 green:0.05 blue:0.07 alpha:1.0].CGColor
        ];
        [_clockWidgetView.layer addSublayer:_clockBgGradient];

        _clockDialHostView = [[UIView alloc] initWithFrame:CGRectZero];
        _clockDialHostView.backgroundColor = [UIColor clearColor];
        _clockDialHostView.layer.shadowColor = [UIColor blackColor].CGColor;
        _clockDialHostView.layer.shadowOffset = CGSizeMake(0.0, 8.0);
        _clockDialHostView.layer.shadowRadius = 14.0;
        _clockDialHostView.layer.shadowOpacity = 0.45f;
        [_clockWidgetView addSubview:_clockDialHostView];

        _clockDialImageView = [[UIImageView alloc] initWithFrame:CGRectZero];
        _clockDialImageView.contentMode = UIViewContentModeScaleToFill;
        [_clockDialHostView addSubview:_clockDialImageView];

        _clockSubLeftHandLayer = [CALayer layer];
        _clockSubRightHandLayer = [CALayer layer];
        _clockHourHandLayer = [CALayer layer];
        _clockMinHandLayer = [CALayer layer];
        _clockSecHandLayer = [CALayer layer];
        _clockCenterCapLayer = [CALayer layer];
        _clockGlassSheenLayer = [CAGradientLayer layer];
        _clockGlassSheenLayer.startPoint = CGPointMake(0.15, 0.0);
        _clockGlassSheenLayer.endPoint = CGPointMake(0.85, 1.0);
        _clockGlassSheenLayer.colors = @[
            (id)[UIColor colorWithWhite:1.0 alpha:0.14].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.02].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.00].CGColor,
            (id)[UIColor colorWithWhite:1.0 alpha:0.04].CGColor
        ];
        _clockGlassSheenLayer.locations = @[@0.0, @0.38, @0.44, @1.0];

        [_clockDialHostView.layer addSublayer:_clockSubLeftHandLayer];
        [_clockDialHostView.layer addSublayer:_clockSubRightHandLayer];
        [_clockDialHostView.layer addSublayer:_clockHourHandLayer];
        [_clockDialHostView.layer addSublayer:_clockMinHandLayer];
        [_clockDialHostView.layer addSublayer:_clockSecHandLayer];
        [_clockDialHostView.layer addSublayer:_clockCenterCapLayer];
        [_clockDialHostView.layer addSublayer:_clockGlassSheenLayer];

        [_cardContentView addSubview:_clockWidgetView];

        _headerView = [[HBPanePassThroughView alloc] initWithFrame:CGRectZero];
        _headerView.backgroundColor = [UIColor clearColor];
        [_cardContentView addSubview:_headerView];

        _titlePillView = [[UIView alloc] initWithFrame:CGRectZero];
        _titlePillView.clipsToBounds = YES;
        HBApplyContinuousCorners(_titlePillView.layer, 12.0);
        _titlePillView.layer.borderWidth = 0.5;
        UITapGestureRecognizer *dblTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(onExpandTapped)];
        dblTap.numberOfTapsRequired = 2;
        [_titlePillView addGestureRecognizer:dblTap];
        [_headerView addSubview:_titlePillView];

        _activeDot = [[UIView alloc] initWithFrame:CGRectZero];
        _activeDot.layer.cornerRadius = 3.0;
        [_titlePillView addSubview:_activeDot];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightSemibold];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.text = [NSString stringWithFormat:HBStr(@"Ô %ld", @"Pane %ld"), (long)(paneIndex + 1)];
        [_titlePillView addSubview:_titleLabel];

        _controlsPillView = [[UIView alloc] initWithFrame:CGRectZero];
        _controlsPillView.clipsToBounds = YES;
        HBApplyContinuousCorners(_controlsPillView.layer, 12.0);
        _controlsPillView.layer.borderWidth = 0.5;
        [_headerView addSubview:_controlsPillView];

        _scaleButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_scaleButton setTitle:@"100%" forState:UIControlStateNormal];
        _scaleButton.titleLabel.font = [UIFont boldSystemFontOfSize:9.5];
        _scaleButton.hidden = YES;
        HBApplyContinuousCorners(_scaleButton.layer, 9.0);
        [_scaleButton addTarget:self action:@selector(onScaleTapped) forControlEvents:UIControlEventTouchUpInside];
        [_controlsPillView addSubview:_scaleButton];

        _swapMainButton = [self makeCircleSymbolButton:@"arrow.up.arrow.down"];
        _swapMainButton.hidden = YES;
        [_swapMainButton addTarget:self action:@selector(onSwapMainTapped) forControlEvents:UIControlEventTouchUpInside];
        [_controlsPillView addSubview:_swapMainButton];

        _pickAppButton = [self makeCircleSymbolButton:@"square.grid.2x2"];
        [_pickAppButton addTarget:self action:@selector(onPickAppTapped) forControlEvents:UIControlEventTouchUpInside];
        [_controlsPillView addSubview:_pickAppButton];

        _expandButton = [self makeCircleSymbolButton:@"arrow.up.left.and.arrow.down.right"];
        [_expandButton addTarget:self action:@selector(onExpandTapped) forControlEvents:UIControlEventTouchUpInside];
        [_controlsPillView addSubview:_expandButton];

        _closeButton = [self makeCircleSymbolButton:@"xmark"];
        _closeButton.hidden = YES;
        [_closeButton addTarget:self action:@selector(onCloseTapped) forControlEvents:UIControlEventTouchUpInside];
        [_controlsPillView addSubview:_closeButton];

        _emptyAddButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_emptyAddButton setTitle:HBStr(@"+  Thêm ứng dụng", @"+  Add App") forState:UIControlStateNormal];
        _emptyAddButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        _emptyAddButton.titleLabel.adjustsFontSizeToFitWidth = YES;
        _emptyAddButton.titleLabel.minimumScaleFactor = 0.72;
        HBApplyContinuousCorners(_emptyAddButton.layer, 16.0);
        _emptyAddButton.layer.borderWidth = 0.75;
        [_emptyAddButton addTarget:self action:@selector(onPickAppTapped) forControlEvents:UIControlEventTouchUpInside];
        [_cardContentView addSubview:_emptyAddButton];

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.color = [UIColor whiteColor];
        _spinner.hidesWhenStopped = YES;
        [_cardContentView addSubview:_spinner];

        _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _statusLabel.textColor = [UIColor colorWithWhite:0.85 alpha:1.0];
        _statusLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        _statusLabel.numberOfLines = 3;
        _statusLabel.hidden = YES;
        [_cardContentView addSubview:_statusLabel];

        _floatingCloseButton = [self makeCircleSymbolButton:@"xmark"];
        _floatingCloseButton.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.14 alpha:0.72];
        _floatingCloseButton.tintColor = [UIColor colorWithRed:0.96 green:0.32 blue:0.32 alpha:1.0];
        _floatingCloseButton.layer.cornerRadius = 12.0;
        _floatingCloseButton.layer.borderWidth = 0.5;
        _floatingCloseButton.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
        _floatingCloseButton.hidden = YES;
        [_floatingCloseButton addTarget:self action:@selector(onCloseTapped) forControlEvents:UIControlEventTouchUpInside];
        [_cardContentView addSubview:_floatingCloseButton];
    }
    return self;
}

- (void)dealloc {
    [_clockDisplayLink invalidate];
    _clockDisplayLink = nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self syncClockDisplayLink];
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    [self syncClockDisplayLink];
}

- (void)setClockPaused:(BOOL)paused {
    if (_clockPaused == paused) return;
    _clockPaused = paused;
    [self syncClockDisplayLink];
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit != nil && _autoFadeHeaders && _headerVisible) {
        [self bumpHeaderActivity];
    }
    return hit;
}

- (UIButton *)makeCircleSymbolButton:(NSString *)symbol {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:9.5 weight:UIImageSymbolWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:symbol withConfiguration:cfg];
    if (!img) img = [UIImage systemImageNamed:@"circle.fill" withConfiguration:cfg];
    [btn setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    btn.layer.cornerRadius = 10.0;
    btn.clipsToBounds = YES;
    return btn;
}

- (UIButton *)makeMediaSymbolButton:(NSString *)symbol pointSize:(CGFloat)pt {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pt weight:UIImageSymbolWeightSemibold];
    UIImage *img = [UIImage systemImageNamed:symbol withConfiguration:cfg];
    if (!img) img = [UIImage systemImageNamed:@"play.fill" withConfiguration:cfg];
    [btn setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    btn.clipsToBounds = YES;
    return btn;
}

- (NSString *)formatMediaSeconds:(NSTimeInterval)seconds {
    if (seconds < 0 || isnan(seconds) || isinf(seconds)) return @"--:--";
    NSInteger s = (NSInteger)llround(seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(s / 60), (long)(s % 60)];
}

- (CGFloat)effectiveCornerRadius {
    if (_fullScreenSplit && !_isPip) return 0.0;
    CGFloat base = (_customCornerRadius >= 8.0) ? _customCornerRadius : 20.0;
    return _isPip ? (base + 2.0) : base;
}

- (void)updateCardChromeAndShadow {
    BOOL noFrame = (_fullScreenSplit && !_isPip);
    CGFloat radius = [self effectiveCornerRadius];
    HBApplyContinuousCorners(_cardContentView.layer, radius);
    _cardContentView.layer.borderWidth = noFrame ? 0.0 : (_isPip ? 0.85 : 0.75);

    if (_lastPalette) {
        UIColor *hairline = _isPip
            ? (_lastPalette.isLight ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.14] : [UIColor colorWithWhite:1.0 alpha:0.18])
            : _lastPalette.border;
        _cardContentView.layer.borderColor = hairline.CGColor;
    }

    if (noFrame || _lowRAMMode) {
        self.layer.shadowOpacity = 0.0f;
        self.layer.shadowPath = nil;
    } else {
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOffset = _isPip ? CGSizeMake(0.0, 8.0) : CGSizeMake(0.0, 4.0);
        self.layer.shadowRadius = _isPip ? 16.0 : 10.0;
        self.layer.shadowOpacity = _isPip ? 0.46f : 0.28f;
        if (!CGRectIsEmpty(self.bounds)) {
            self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:radius].CGPath;
        }
    }
}

- (void)applyPalette:(HBThemePalette *)palette {
    _lastPalette = palette;
    BOOL hasApp = (_currentBundleID.length > 0);
    _cardContentView.backgroundColor = hasApp
        ? palette.surface
        : [palette.surface colorWithAlphaComponent:(palette.isLight ? 0.56 : 0.36)];
    [self updateCardChromeAndShadow];

    _headerView.backgroundColor = [UIColor clearColor];
    UIColor *pillGlass = palette.pillBg;
    UIColor *pillBorder = palette.border;

    _titlePillView.backgroundColor = pillGlass;
    _titlePillView.layer.borderColor = pillBorder.CGColor;
    _controlsPillView.backgroundColor = pillGlass;
    _controlsPillView.layer.borderColor = pillBorder.CGColor;

    _activeDot.backgroundColor = (_paneIndex == 0) ? palette.accentGreen : palette.accent;
    _titleLabel.textColor = palette.textPrimary;

    UIColor *miniBtnBg = palette.isLight
        ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.08]
        : [UIColor colorWithWhite:1.0 alpha:0.11];
    _scaleButton.backgroundColor = miniBtnBg;
    [_scaleButton setTitleColor:palette.textPrimary forState:UIControlStateNormal];

    _swapMainButton.backgroundColor = [palette.accent colorWithAlphaComponent:(palette.isLight ? 0.14 : 0.24)];
    _swapMainButton.tintColor = palette.accent;
    _pickAppButton.backgroundColor = miniBtnBg;
    _pickAppButton.tintColor = palette.textPrimary;
    _expandButton.backgroundColor = _isExpandedFullscreen ? [palette.accent colorWithAlphaComponent:0.28] : miniBtnBg;
    _expandButton.tintColor = _isExpandedFullscreen ? palette.accent : palette.textPrimary;
    _closeButton.backgroundColor = miniBtnBg;
    _closeButton.tintColor = palette.danger;

    _floatingCloseButton.backgroundColor = pillGlass;
    _floatingCloseButton.tintColor = palette.danger;
    _floatingCloseButton.layer.borderColor = pillBorder.CGColor;

    _emptyAddButton.backgroundColor = [palette.surfaceAlt colorWithAlphaComponent:0.86];
    _emptyAddButton.layer.borderColor = palette.border.CGColor;
    [_emptyAddButton setTitleColor:palette.textPrimary forState:UIControlStateNormal];
    [_emptyAddButton setTitle:HBStr(@"+  Thêm ứng dụng", @"+  Add App") forState:UIControlStateNormal];

    // Frosted Media Glass Widget theming
    if (palette.isLight) {
        _mediaBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.90 green:0.94 blue:0.99 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.83 green:0.89 blue:0.97 alpha:1.0].CGColor
        ];
        _mediaBlurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleLight];
        _mediaScrimGradient.colors = @[
            (id)[UIColor colorWithWhite:1.0 alpha:0.15].CGColor,
            (id)[UIColor colorWithRed:0.92 green:0.95 blue:1.0 alpha:0.55].CGColor
        ];
        _mediaControlsPill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.65];
        _mediaProgressTrack.backgroundColor = [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.14];
    } else {
        _mediaBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.04 green:0.09 blue:0.20 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.05 blue:0.13 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.015 green:0.03 blue:0.08 alpha:1.0].CGColor
        ];
        _mediaBlurView.effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark];
        _mediaScrimGradient.colors = @[
            (id)[UIColor colorWithRed:0.03 green:0.05 blue:0.12 alpha:0.22].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.04 blue:0.10 alpha:0.70].CGColor
        ];
        _mediaControlsPill.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.11];
        _mediaProgressTrack.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.16];
    }
    _mediaBlurView.hidden = _lowRAMMode;
    _mediaControlsPill.layer.borderColor = palette.border.CGColor;
    _mediaBadgeLabel.textColor = _mediaIsPlaying ? palette.accentGreen : palette.accent;
    _mediaClockLabel.textColor = palette.textSecondary;
    _mediaTitleLabel.textColor = palette.textPrimary;
    _mediaArtistLabel.textColor = palette.textSecondary;
    _mediaProgressFill.backgroundColor = palette.accent;
    _mediaTimeLeftLabel.textColor = palette.textSecondary;
    _mediaTimeRightLabel.textColor = palette.textSecondary;
    _mediaPrevBtn.tintColor = palette.textPrimary;
    _mediaNextBtn.tintColor = palette.textPrimary;
    _mediaPlayBtn.backgroundColor = [palette.accent colorWithAlphaComponent:(palette.isLight ? 0.16 : 0.28)];
    _mediaPlayBtn.tintColor = palette.accent;

    // Chronograph Watch Widget palette sync
    if (palette.isLight) {
        _clockBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.96 green:0.95 blue:0.92 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.86 green:0.83 blue:0.77 alpha:1.0].CGColor
        ];
    } else {
        _clockBgGradient.colors = @[
            (id)[UIColor colorWithRed:0.11 green:0.13 blue:0.17 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.05 green:0.06 blue:0.08 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.03 green:0.035 blue:0.05 alpha:1.0].CGColor
        ];
    }
    _clockCachedDialSize = 0.0; // force re-render crisp dial for theme
    [self setNeedsLayout];
}

- (void)setCustomCornerRadius:(CGFloat)customCornerRadius {
    if (fabs(_customCornerRadius - customCornerRadius) < 0.1) return;
    _customCornerRadius = customCornerRadius;
    [self updateCardChromeAndShadow];
    [self setNeedsLayout];
}

- (void)setFullScreenSplit:(BOOL)fullScreenSplit {
    _fullScreenSplit = fullScreenSplit;
    [self updateCardChromeAndShadow];
}

- (void)setIsPip:(BOOL)isPip {
    if (_isPip == isPip) return;
    _isPip = isPip;
    [self updateCardChromeAndShadow];
    [self bumpHeaderActivity];
    [self setNeedsLayout];
}

- (void)setLowRAMMode:(BOOL)lowRAMMode {
    if (_lowRAMMode == lowRAMMode) return;
    _lowRAMMode = lowRAMMode;
    [self updateCardChromeAndShadow];
}

- (void)setAutoFadeHeaders:(BOOL)autoFadeHeaders {
    if (_autoFadeHeaders == autoFadeHeaders) return;
    _autoFadeHeaders = autoFadeHeaders;
    [self bumpHeaderActivity];
}

- (void)bumpHeaderActivity {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(fadeHeaderPillsQuietly) object:nil];
    if (_headerView.alpha < 0.99) {
        [UIView animateWithDuration:0.22 delay:0 options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut) animations:^{
            self.headerView.alpha = 1.0;
        } completion:nil];
    }
    if (_autoFadeHeaders && _headerVisible && _currentBundleID.length > 0 && !_isPip) {
        [self performSelector:@selector(fadeHeaderPillsQuietly) withObject:nil afterDelay:3.8];
    }
}

- (void)fadeHeaderPillsQuietly {
    if (!_autoFadeHeaders || !_headerVisible || _currentBundleID.length == 0 || _isPip) return;
    [UIView animateWithDuration:0.42 delay:0 options:(UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseInOut) animations:^{
        self.headerView.alpha = 0.0;
    } completion:nil];
}

- (void)updateFloatingCloseVisibility {
    BOOL hasApp = (_currentBundleID.length > 0);
    _floatingCloseButton.hidden = (_headerVisible || _locked || !hasApp);
    if (!_floatingCloseButton.hidden) {
        [_cardContentView bringSubviewToFront:_floatingCloseButton];
    }
}

- (void)setHeaderVisible:(BOOL)headerVisible {
    _headerVisible = headerVisible;
    _headerView.hidden = !headerVisible;
    [self updateFloatingCloseVisibility];
    [self bumpHeaderActivity];
    [self setNeedsLayout];
}

- (void)setLocked:(BOOL)locked {
    _locked = locked;
    _scaleButton.hidden = YES;
    _swapMainButton.hidden = locked || !_canSwapToMain || (_currentBundleID.length == 0);
    _pickAppButton.hidden = locked;
    _closeButton.hidden = locked || (_currentBundleID.length == 0);
    [self updateFloatingCloseVisibility];
    [self setNeedsLayout];
}

- (void)setCanSwapToMain:(BOOL)canSwapToMain {
    if (_canSwapToMain == canSwapToMain) return;
    _canSwapToMain = canSwapToMain;
    _swapMainButton.hidden = _locked || !_canSwapToMain || (_currentBundleID.length == 0);
    [self setNeedsLayout];
}

- (void)setIsExpandedFullscreen:(BOOL)isExpandedFullscreen {
    if (_isExpandedFullscreen == isExpandedFullscreen) return;
    _isExpandedFullscreen = isExpandedFullscreen;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:9.5 weight:UIImageSymbolWeightSemibold];
    NSString *sym = isExpandedFullscreen ? @"arrow.down.right.and.arrow.up.left" : @"arrow.up.left.and.arrow.down.right";
    UIImage *img = [UIImage systemImageNamed:sym withConfiguration:cfg];
    if (img) {
        [_expandButton setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    }
    if (_lastPalette) {
        UIColor *miniBtnBg = _lastPalette.isLight
            ? [UIColor colorWithRed:0.06 green:0.09 blue:0.16 alpha:0.08]
            : [UIColor colorWithWhite:1.0 alpha:0.11];
        _expandButton.backgroundColor = isExpandedFullscreen ? [_lastPalette.accent colorWithAlphaComponent:0.28] : miniBtnBg;
        _expandButton.tintColor = isExpandedFullscreen ? _lastPalette.accent : _lastPalette.textPrimary;
    }
    [self setNeedsLayout];
}

- (void)setScalePercent:(NSInteger)percent {
    [_scaleButton setTitle:[NSString stringWithFormat:@"%ld%%", (long)percent] forState:UIControlStateNormal];
}

- (void)setAssignedBundleID:(nullable NSString *)bundleID displayName:(nullable NSString *)displayName {
    _currentBundleID = [bundleID copy];
    BOOL hasApp = (bundleID.length > 0);
    BOOL isMediaWidget = [bundleID isEqualToString:kHBMediaWidgetBundleID];
    BOOL isClockWidget = [bundleID isEqualToString:kHBClockWidgetBundleID];
    BOOL isWidget = (isMediaWidget || isClockWidget);
    _emptyAddButton.hidden = hasApp;
    _swapMainButton.hidden = _locked || !_canSwapToMain || !hasApp;
    _closeButton.hidden = _locked || !hasApp;
    [self updateFloatingCloseVisibility];
    _statusLabel.hidden = YES;
    _mediaWidgetView.hidden = !isMediaWidget;
    _clockWidgetView.hidden = !isClockWidget;
    _sceneContainerView.hidden = isWidget;
    _sceneContainerView.backgroundColor = (hasApp && !isWidget) ? [UIColor blackColor] : [UIColor clearColor];
    if (_lastPalette) {
        _cardContentView.backgroundColor = hasApp
            ? _lastPalette.surface
            : [_lastPalette.surface colorWithAlphaComponent:(_lastPalette.isLight ? 0.56 : 0.36)];
    }

    if (hasApp) {
        _titleLabel.text = displayName.length > 0 ? displayName : bundleID;
    } else {
        _titleLabel.text = [NSString stringWithFormat:HBStr(@"Ô %ld", @"Pane %ld"), (long)(_paneIndex + 1)];
        for (UIView *sub in _sceneContainerView.subviews) [sub removeFromSuperview];
    }
    if (isWidget) {
        [_spinner stopAnimating];
        for (UIView *sub in _sceneContainerView.subviews) [sub removeFromSuperview];
    }
    [self syncClockDisplayLink];
    [self bumpHeaderActivity];
    [self setNeedsLayout];
}

- (void)updateMediaWidgetMetadata:(nullable NSDictionary *)metadata {
    NSString *title = metadata[@"title"];
    NSString *artist = metadata[@"artist"];
    NSString *album = metadata[@"album"];
    NSData *artData = metadata[@"artworkData"];
    double rate = metadata[@"playbackRate"] ? [metadata[@"playbackRate"] doubleValue] : 0.0;
    double elapsed = metadata[@"elapsed"] ? [metadata[@"elapsed"] doubleValue] : 0.0;
    double duration = metadata[@"duration"] ? [metadata[@"duration"] doubleValue] : 0.0;

    if (title.length > 0) {
        _mediaTitleLabel.text = title;
        if (artist.length > 0 && album.length > 0) {
            _mediaArtistLabel.text = [NSString stringWithFormat:@"%@ • %@", artist, album];
        } else if (artist.length > 0) {
            _mediaArtistLabel.text = artist;
        } else {
            _mediaArtistLabel.text = @"Louhoang288 • Lux A2.0";
        }
    } else {
        _mediaTitleLabel.text = HBStr(@"Sẵn sàng phát nhạc", @"Ready for Audio");
        _mediaArtistLabel.text = HBStr(@"Chạm ▶ hoặc mở Zing MP3 / Spotify", @"Tap ▶ or open Spotify / Zing MP3");
    }

    UIImage *artImg = (artData.length > 0) ? [UIImage imageWithData:artData] : nil;
    _mediaArtImageView.image = artImg;
    _mediaBackdropArtView.image = artImg;
    _mediaArtFallbackGradient.hidden = (artImg != nil);

    _mediaIsPlaying = (rate > 0.05);
    _mediaClockLabel.text = [_mediaClockFormatter stringFromDate:[NSDate date]];
    if (title.length > 0) {
        _mediaBadgeLabel.text = _mediaIsPlaying ? HBStr(@"● ĐANG PHÁT", @"● NOW PLAYING") : HBStr(@"❚❚ TẠM DỪNG", @"❚❚ PAUSED");
    } else {
        _mediaBadgeLabel.text = HBStr(@"♫ SẴN SÀNG", @"♫ READY");
    }
    if (_lastPalette) {
        _mediaBadgeLabel.textColor = _mediaIsPlaying ? _lastPalette.accentGreen : _lastPalette.accent;
    }
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:(_isPip ? 14.0 : 17.0) weight:UIImageSymbolWeightSemibold];
    UIImage *playImg = [UIImage systemImageNamed:(_mediaIsPlaying ? @"pause.fill" : @"play.fill") withConfiguration:cfg];
    [_mediaPlayBtn setImage:[playImg imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];

    if (duration > 1.0) {
        _mediaProgressFraction = (CGFloat)MIN(1.0, MAX(0.0, elapsed / duration));
        _mediaTimeLeftLabel.text = [self formatMediaSeconds:elapsed];
        _mediaTimeRightLabel.text = [self formatMediaSeconds:duration];
    } else {
        _mediaProgressFraction = 0.0;
        _mediaTimeLeftLabel.text = @"0:00";
        _mediaTimeRightLabel.text = @"--:--";
    }
    [self setNeedsLayout];
}

- (void)setLoading:(BOOL)loading {
    if (loading) {
        _statusLabel.hidden = YES;
        [_spinner startAnimating];
    } else {
        [_spinner stopAnimating];
    }
}

- (void)setStatusMessage:(nullable NSString *)message {
    _statusLabel.text = message;
    _statusLabel.hidden = (message.length == 0);
    [self setNeedsLayout];
}

- (CGRect)sceneHostingFrame {
    return CGRectMake(0.0, 0.0, MAX(1.0, self.bounds.size.width), MAX(1.0, self.bounds.size.height));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _cardContentView.frame = self.bounds;
    CGFloat w = self.bounds.size.width;
    BOOL noFrame = (_fullScreenSplit && !_isPip);

    if (!noFrame && !_lowRAMMode && !CGRectIsEmpty(self.bounds)) {
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:[self effectiveCornerRadius]].CGPath;
    }

    _sceneContainerView.frame = [self sceneHostingFrame];

    if (!_mediaWidgetView.hidden) {
        _mediaWidgetView.frame = _sceneContainerView.frame;
        CGFloat mw = _mediaWidgetView.bounds.size.width;
        CGFloat mh = _mediaWidgetView.bounds.size.height;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _mediaBgGradient.frame = _mediaWidgetView.bounds;
        _mediaBackdropArtView.frame = _mediaWidgetView.bounds;
        _mediaBlurView.frame = _mediaWidgetView.bounds;
        _mediaScrimGradient.frame = _mediaWidgetView.bounds;

        CGFloat topPad = _headerVisible ? (_isPip ? 36.0 : 34.0) : 14.0;
        CGFloat bottomPad = (_isPip && !_locked) ? 40.0 : 12.0;
        CGFloat availH = MAX(60.0, mh - topPad - bottomPad);
        BOOL compact = (mw < 250.0 || availH < 150.0);
        CGFloat sidePad = compact ? 12.0 : 16.0;
        CGFloat artSize = compact ? MIN(44.0, floor(availH * 0.36)) : MIN(66.0, floor(availH * 0.38));
        CGFloat ctrlH = compact ? 32.0 : 42.0;
        CGFloat ctrlY = mh - bottomPad - ctrlH;

        _mediaArtContainer.frame = CGRectMake(sidePad, topPad, artSize, artSize);
        _mediaArtImageView.frame = _mediaArtContainer.bounds;
        _mediaArtFallbackGradient.frame = _mediaArtImageView.bounds;
        HBApplyContinuousCorners(_mediaArtImageView.layer, compact ? 10.0 : 14.0);
        if (!_lowRAMMode) {
            _mediaArtContainer.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_mediaArtContainer.bounds cornerRadius:(compact ? 10.0 : 14.0)].CGPath;
        } else {
            _mediaArtContainer.layer.shadowPath = nil;
        }
        [CATransaction commit];

        CGFloat metaX = sidePad + artSize + (compact ? 10.0 : 14.0);
        CGFloat metaW = MAX(40.0, mw - metaX - sidePad);
        CGFloat clockW = 42.0;
        _mediaClockLabel.text = [_mediaClockFormatter stringFromDate:[NSDate date]];
        _mediaClockLabel.frame = CGRectMake(mw - sidePad - clockW, topPad, clockW, 13.0);
        _mediaBadgeLabel.frame = CGRectMake(metaX, topPad + 1.0, MAX(36.0, metaW - clockW - 4.0), 13.0);
        _mediaTitleLabel.font = [UIFont systemFontOfSize:(compact ? 12.5 : 15.0) weight:UIFontWeightBold];
        _mediaTitleLabel.numberOfLines = compact ? 1 : 2;
        CGFloat titleH = compact ? 17.0 : 36.0;
        _mediaTitleLabel.frame = CGRectMake(metaX, CGRectGetMaxY(_mediaBadgeLabel.frame) + 2.0, metaW, MIN(titleH, MAX(16.0, artSize - 26.0)));
        _mediaArtistLabel.font = [UIFont systemFontOfSize:(compact ? 10.5 : 12.0) weight:UIFontWeightMedium];
        _mediaArtistLabel.frame = CGRectMake(metaX, CGRectGetMaxY(_mediaTitleLabel.frame) + 2.0, metaW, 15.0);

        CGFloat gapBetweenTopAndCtrl = ctrlY - (topPad + artSize);
        BOOL showProgress = (gapBetweenTopAndCtrl >= 26.0);
        _mediaProgressTrack.hidden = !showProgress;
        _mediaTimeLeftLabel.hidden = !showProgress;
        _mediaTimeRightLabel.hidden = !showProgress;
        if (showProgress) {
            CGFloat trackY = topPad + artSize + floor((gapBetweenTopAndCtrl - 18.0) * 0.5);
            CGFloat trackW = MAX(40.0, mw - sidePad * 2.0);
            _mediaProgressTrack.frame = CGRectMake(sidePad, trackY, trackW, 4.0);
            _mediaProgressFill.frame = CGRectMake(0.0, 0.0, floor(trackW * _mediaProgressFraction), 4.0);
            _mediaTimeLeftLabel.frame = CGRectMake(sidePad, trackY + 6.0, 52.0, 12.0);
            _mediaTimeRightLabel.frame = CGRectMake(mw - sidePad - 52.0, trackY + 6.0, 52.0, 12.0);
        }

        CGFloat pillW = MAX(100.0, mw - sidePad * 2.0);
        _mediaControlsPill.frame = CGRectMake(sidePad, ctrlY, pillW, ctrlH);
        HBApplyContinuousCorners(_mediaControlsPill.layer, compact ? 12.0 : 15.0);
        CGFloat btnPad = 4.0;
        CGFloat btnW = floor((pillW - btnPad * 4.0) / 3.0);
        CGFloat btnH = ctrlH - btnPad * 2.0;
        _mediaPrevBtn.frame = CGRectMake(btnPad, btnPad, btnW, btnH);
        _mediaPlayBtn.frame = CGRectMake(btnPad * 2.0 + btnW, btnPad, btnW, btnH);
        HBApplyContinuousCorners(_mediaPlayBtn.layer, compact ? 9.0 : 11.0);
        _mediaNextBtn.frame = CGRectMake(btnPad * 3.0 + btnW * 2.0, btnPad, btnW, btnH);
    }

    if (!_clockWidgetView.hidden) {
        _clockWidgetView.frame = _sceneContainerView.frame;
        CGFloat cw = _clockWidgetView.bounds.size.width;
        CGFloat ch = _clockWidgetView.bounds.size.height;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _clockBgGradient.frame = _clockWidgetView.bounds;

        CGFloat topPad = _headerVisible ? (_isPip ? 34.0 : 28.0) : 10.0;
        CGFloat bottomPad = (_isPip && !_locked) ? 38.0 : 10.0;
        CGFloat availW = MAX(80.0, cw - 20.0);
        CGFloat availH = MAX(80.0, ch - topPad - bottomPad);
        CGFloat dialSize = floor(MIN(availW, availH) * 0.92);
        CGFloat dialX = floor((cw - dialSize) * 0.5);
        CGFloat dialY = topPad + floor((availH - dialSize) * 0.5);

        _clockDialHostView.frame = CGRectMake(dialX, dialY, dialSize, dialSize);
        _clockDialImageView.frame = _clockDialHostView.bounds;
        if (!_lowRAMMode) {
            _clockDialHostView.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(_clockDialHostView.bounds, 4.0 * (dialSize / 240.0), 4.0 * (dialSize / 240.0))].CGPath;
        } else {
            _clockDialHostView.layer.shadowPath = nil;
        }
        [CATransaction commit];
        [self renderChronographDialAndHandsIfNeeded:dialSize];
    }

    if (_headerVisible && w > 40.0) {
        _headerView.frame = CGRectMake(8.0, 7.0, MAX(20.0, w - 16.0), kHBHeaderHeight);
        CGFloat hw = _headerView.bounds.size.width;

        BOOL compactW = (hw < 210.0);
        CGFloat btnSize = compactW ? 18.0 : 20.0;
        CGFloat btnGap = compactW ? 2.5 : 3.5;
        CGFloat pillPadX = 3.0;
        CGFloat pillPadY = 2.0;

        CGFloat ctrlInnerX = pillPadX;
        // Hide cluttered 100% scale text pill cleanly; show Swap-to-Main on secondary panes + Pick / Expand / Close
        _scaleButton.frame = CGRectZero;
        _scaleButton.alpha = 0.0;
        _scaleButton.hidden = YES;
        if (!_swapMainButton.hidden) {
            _swapMainButton.frame = CGRectMake(ctrlInnerX, pillPadY, btnSize, btnSize);
            _swapMainButton.layer.cornerRadius = btnSize * 0.5;
            ctrlInnerX += btnSize + btnGap;
        }
        if (!_pickAppButton.hidden) {
            _pickAppButton.frame = CGRectMake(ctrlInnerX, pillPadY, btnSize, btnSize);
            _pickAppButton.layer.cornerRadius = btnSize * 0.5;
            ctrlInnerX += btnSize + btnGap;
        }
        _expandButton.frame = CGRectMake(ctrlInnerX, pillPadY, btnSize, btnSize);
        _expandButton.layer.cornerRadius = btnSize * 0.5;
        ctrlInnerX += btnSize;

        if (!_closeButton.hidden) {
            ctrlInnerX += btnGap;
            _closeButton.frame = CGRectMake(ctrlInnerX, pillPadY, btnSize, btnSize);
            _closeButton.layer.cornerRadius = btnSize * 0.5;
            ctrlInnerX += btnSize;
        }
        CGFloat ctrlW = ctrlInnerX + pillPadX;
        CGFloat ctrlH = btnSize + pillPadY * 2.0;
        _controlsPillView.frame = CGRectMake(MAX(0.0, hw - ctrlW), (kHBHeaderHeight - ctrlH) * 0.5, ctrlW, ctrlH);
        HBApplyContinuousCorners(_controlsPillView.layer, ctrlH * 0.5);

        CGFloat maxTitlePillW = MAX(52.0, hw - ctrlW - 8.0);
        CGSize textSz = [_titleLabel sizeThatFits:CGSizeMake(maxTitlePillW, kHBHeaderHeight)];
        CGFloat titlePillW = MIN(maxTitlePillW, MAX(64.0, ceil(textSz.width) + 28.0));
        _titlePillView.frame = CGRectMake(0.0, (kHBHeaderHeight - ctrlH) * 0.5, titlePillW, ctrlH);
        HBApplyContinuousCorners(_titlePillView.layer, ctrlH * 0.5);
        _activeDot.frame = CGRectMake(8.0, (ctrlH - 6.0) * 0.5, 6.0, 6.0);
        _titleLabel.frame = CGRectMake(18.0, 0.0, MAX(14.0, titlePillW - 26.0), ctrlH);
    }

    [_cardContentView bringSubviewToFront:_headerView];
    _floatingCloseButton.frame = CGRectMake(MAX(6.0, w - 31.0), 7.0, 24.0, 24.0);
    if (!_floatingCloseButton.hidden) {
        [_cardContentView bringSubviewToFront:_floatingCloseButton];
    }

    CGFloat addW = MIN(184.0, MAX(96.0, _sceneContainerView.bounds.size.width - 24.0));
    CGFloat addH = MIN(44.0, MAX(32.0, _sceneContainerView.bounds.size.height - 20.0));
    _emptyAddButton.frame = CGRectMake(
        CGRectGetMidX(_sceneContainerView.frame) - addW * 0.5,
        CGRectGetMidY(_sceneContainerView.frame) - addH * 0.5,
        addW,
        addH
    );
    _spinner.center = CGPointMake(CGRectGetMidX(_sceneContainerView.frame), CGRectGetMidY(_sceneContainerView.frame));
    _statusLabel.frame = CGRectInset(_sceneContainerView.frame, 14.0, 14.0);
}

- (void)syncClockDisplayLink {
    BOOL shouldRun = (!_clockWidgetView.hidden && !self.hidden && self.window != nil && !_clockPaused && [_currentBundleID isEqualToString:kHBClockWidgetBundleID]);
    if (shouldRun) {
        if (!_clockDisplayLink) {
            _clockDisplayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onClockDisplayLinkTick:)];
            _clockDisplayLink.preferredFramesPerSecond = 20;
            [_clockDisplayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
        }
        [self updateChronographHands];
    } else if (_clockDisplayLink) {
        [_clockDisplayLink invalidate];
        _clockDisplayLink = nil;
    }
}

- (void)onClockDisplayLinkTick:(CADisplayLink *)link {
    [self updateChronographHands];
}

- (UIImage *)renderDauphineHandWidth:(CGFloat)w lengthAbove:(CGFloat)up tailBelow:(CGFloat)tail leftColor:(UIColor *)leftCol rightColor:(UIColor *)rightCol {
    CGFloat h = up + tail;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat cx = w * 0.5;
        CGFloat shoulderY = up - MIN(10.0, up * 0.16);
        CGFloat tipY = 0.5;
        CGFloat tailY = h - 0.5;

        CGContextMoveToPoint(c, cx, tailY);
        CGContextAddLineToPoint(c, 0.5, shoulderY);
        CGContextAddLineToPoint(c, cx, tipY);
        CGContextClosePath(c);
        [leftCol setFill];
        CGContextFillPath(c);

        CGContextMoveToPoint(c, cx, tailY);
        CGContextAddLineToPoint(c, w - 0.5, shoulderY);
        CGContextAddLineToPoint(c, cx, tipY);
        CGContextClosePath(c);
        [rightCol setFill];
        CGContextFillPath(c);
    }];
}

- (UIImage *)renderSubdialHandHeight:(CGFloat)h tail:(CGFloat)tail color:(UIColor *)col {
    CGFloat w = 6.0;
    CGFloat totalH = h + tail;
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, totalH) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat cx = w * 0.5;
        CGContextSetStrokeColorWithColor(c, col.CGColor);
        CGContextSetLineWidth(c, 1.6);
        CGContextSetLineCap(c, kCGLineCapRound);
        CGContextMoveToPoint(c, cx, totalH - 1.0);
        CGContextAddLineToPoint(c, cx, 1.0);
        CGContextStrokePath(c);
    }];
}

- (UIImage *)renderSweepSecondHandWithScale:(CGFloat)s color:(UIColor *)col outBounds:(CGRect *)outBounds outAnchorY:(CGFloat *)outAnchorY {
    CGFloat w = MAX(8.0, ceil(10.0 * s));
    CGFloat up = 91.0 * s;
    CGFloat tail = 20.0 * s;
    CGFloat totalH = up + tail;
    if (outBounds) *outBounds = CGRectMake(0, 0, w, totalH);
    if (outAnchorY) *outAnchorY = up / totalH;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, totalH) format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat cx = w * 0.5;
        [col setFill];
        CGContextMoveToPoint(c, cx - 0.9 * s, totalH - 1.0);
        CGContextAddLineToPoint(c, cx + 0.9 * s, totalH - 1.0);
        CGContextAddLineToPoint(c, cx + 0.35 * s, 1.0);
        CGContextAddLineToPoint(c, cx - 0.35 * s, 1.0);
        CGContextClosePath(c);
        CGContextFillPath(c);

        CGFloat ringY = up + 13.5 * s;
        CGFloat ringR = 2.6 * s;
        CGContextFillEllipseInRect(c, CGRectMake(cx - ringR, ringY - ringR, ringR * 2.0, ringR * 2.0));
    }];
}

- (void)renderChronographDialAndHandsIfNeeded:(CGFloat)dialSize {
    if (dialSize < 60.0) return;
    BOOL isLight = _lastPalette ? _lastPalette.isLight : NO;
    NSInteger dayNum = [[NSCalendar currentCalendar] component:NSCalendarUnitDay fromDate:[NSDate date]];

    BOOL needsRebuild = (fabs(_clockCachedDialSize - dialSize) > 1.5 || _clockCachedIsLight != isLight || _clockCachedDay != dayNum || !_clockDialImageView.image);
    if (!needsRebuild) {
        [self updateChronographHands];
        return;
    }

    _clockCachedDialSize = dialSize;
    _clockCachedIsLight = isLight;
    _clockCachedDay = dayNum;
    CGFloat s = dialSize / 240.0;

    UIColor *inkCol = isLight ? [UIColor colorWithRed:0.11 green:0.12 blue:0.15 alpha:1.0] : [UIColor colorWithRed:0.97 green:0.98 blue:1.00 alpha:1.0];
    UIColor *subCol = isLight ? [UIColor colorWithRed:0.39 green:0.44 blue:0.51 alpha:1.0] : [UIColor colorWithRed:0.58 green:0.64 blue:0.72 alpha:1.0];
    UIColor *crimsonCol = [UIColor colorWithRed:0.85 green:0.22 blue:0.18 alpha:1.0];

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.opaque = NO;
    fmt.scale = 2.0;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(dialSize, dialSize) format:fmt];
    UIImage *dialImg = [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextScaleCTM(c, s, s);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();

        // 1. Brushed Steel Outer Case (r = 115)
        CGContextSaveGState(c);
        CGContextAddEllipseInRect(c, CGRectMake(5.0, 5.0, 230.0, 230.0));
        CGContextClip(c);
        NSArray *steelColors = @[
            (id)[UIColor colorWithRed:0.97 green:0.98 blue:0.99 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.58 green:0.64 blue:0.72 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.89 green:0.91 blue:0.94 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.28 green:0.33 blue:0.41 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.80 green:0.84 blue:0.88 alpha:1.0].CGColor
        ];
        CGFloat steelLocs[5] = { 0.0, 0.28, 0.54, 0.82, 1.0 };
        CGGradientRef steelGrad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)steelColors, steelLocs);
        if (steelGrad) {
            CGContextDrawLinearGradient(c, steelGrad, CGPointMake(0, 0), CGPointMake(240.0, 240.0), 0);
            CGGradientRelease(steelGrad);
        }
        CGContextRestoreGState(c);

        // 2. Dark Bezel Step (r = 106)
        [[UIColor colorWithRed:0.035 green:0.04 blue:0.05 alpha:0.68] setFill];
        CGContextFillEllipseInRect(c, CGRectMake(14.0, 14.0, 212.0, 212.0));

        // 3. Anthracite / Ivory Radial Sunburst Dial (r = 102)
        CGContextSaveGState(c);
        CGContextAddEllipseInRect(c, CGRectMake(18.0, 18.0, 204.0, 204.0));
        CGContextClip(c);
        NSArray *dialCols = isLight
            ? @[
                (id)[UIColor colorWithRed:0.99 green:0.98 blue:0.95 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.92 green:0.89 blue:0.83 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.82 green:0.78 blue:0.70 alpha:1.0].CGColor
            ]
            : @[
                (id)[UIColor colorWithRed:0.17 green:0.19 blue:0.24 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.08 green:0.09 blue:0.12 alpha:1.0].CGColor,
                (id)[UIColor colorWithRed:0.03 green:0.04 blue:0.055 alpha:1.0].CGColor
            ];
        CGFloat dialLocs[3] = { 0.0, 0.58, 1.0 };
        CGGradientRef dialGrad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)dialCols, dialLocs);
        if (dialGrad) {
            CGContextDrawRadialGradient(c, dialGrad, CGPointMake(106.0, 92.0), 4.0, CGPointMake(120.0, 120.0), 112.0, kCGGradientDrawsAfterEndLocation);
            CGGradientRelease(dialGrad);
        }
        CGContextRestoreGState(c);
        CGColorSpaceRelease(cs);

        // 4. 60 Crisp Ticks
        for (NSInteger i = 0; i < 60; i++) {
            CGContextSaveGState(c);
            CGContextTranslateCTM(c, 120.0, 120.0);
            CGContextRotateCTM(c, (CGFloat)i * (M_PI / 30.0));
            BOOL major = (i % 5 == 0);
            [(major ? inkCol : [subCol colorWithAlphaComponent:0.55]) setStroke];
            CGContextSetLineWidth(c, major ? 2.1 : 0.75);
            CGContextMoveToPoint(c, 0.0, -98.0);
            CGContextAddLineToPoint(c, 0.0, major ? -89.5 : -94.0);
            CGContextStrokePath(c);
            CGContextRestoreGState(c);
        }

        // 5. Dual Symmetric Metallic Subdials (Left 30-Min Chrono @ 80, Right 24H @ 160)
        NSArray<NSNumber *> *subCentersX = @[@80.0, @160.0];
        NSArray<NSString *> *subLabels = @[@"30", @"24"];
        for (NSInteger si = 0; si < 2; si++) {
            CGFloat sx = subCentersX[si].doubleValue;
            CGFloat sy = 120.0;
            CGRect subRect = CGRectMake(sx - 24.0, sy - 24.0, 48.0, 48.0);
            [(isLight ? [UIColor colorWithRed:0.89 green:0.87 blue:0.84 alpha:1.0] : [UIColor colorWithRed:0.06 green:0.075 blue:0.10 alpha:1.0]) setFill];
            CGContextFillEllipseInRect(c, subRect);
            [[UIColor colorWithRed:0.75 green:0.79 blue:0.85 alpha:0.88] setStroke];
            CGContextSetLineWidth(c, 1.2);
            CGContextStrokeEllipseInRect(c, subRect);

            // 12 fine index ticks inside each subdial
            for (NSInteger k = 0; k < 12; k++) {
                CGFloat a = (CGFloat)k * (M_PI / 6.0);
                [[subCol colorWithAlphaComponent:0.70] setStroke];
                CGContextSetLineWidth(c, (k % 3 == 0) ? 1.1 : 0.65);
                CGContextMoveToPoint(c, sx + cos(a) * 17.5, sy + sin(a) * 17.5);
                CGContextAddLineToPoint(c, sx + cos(a) * 20.5, sy + sin(a) * 20.5);
                CGContextStrokePath(c);
            }

            NSMutableParagraphStyle *ps = [[NSParagraphStyle defaultParagraphStyle] mutableCopy];
            ps.alignment = NSTextAlignmentCenter;
            NSDictionary *subAttrs = @{
                NSFontAttributeName: [UIFont systemFontOfSize:6.5 weight:UIFontWeightBold],
                NSForegroundColorAttributeName: subCol,
                NSParagraphStyleAttributeName: ps
            };
            [subLabels[si] drawInRect:CGRectMake(sx - 14.0, sy + 10.0, 28.0, 9.0) withAttributes:subAttrs];
        }

        // 6. Signature Text ("CHRONOGRAPH" + "LOUHOANG288")
        NSMutableParagraphStyle *psCenter = [[NSParagraphStyle defaultParagraphStyle] mutableCopy];
        psCenter.alignment = NSTextAlignmentCenter;
        [@"CHRONOGRAPH" drawInRect:CGRectMake(55.0, 61.0, 130.0, 10.0) withAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:6.8 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: subCol,
            NSKernAttributeName: @1.8,
            NSParagraphStyleAttributeName: psCenter
        }];
        [@"LOUHOANG288" drawInRect:CGRectMake(60.0, 71.0, 120.0, 9.0) withAttributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:5.0 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: [subCol colorWithAlphaComponent:0.72],
            NSKernAttributeName: @1.5,
            NSParagraphStyleAttributeName: psCenter
        }];

        // 7. Beveled Steel Date Aperture @ 6h
        CGRect dateRect = CGRectMake(108.0, 164.0, 24.0, 17.0);
        UIBezierPath *datePath = [UIBezierPath bezierPathWithRoundedRect:dateRect cornerRadius:2.5];
        [(isLight ? [UIColor whiteColor] : [UIColor colorWithRed:0.08 green:0.09 blue:0.12 alpha:1.0]) setFill];
        [datePath fill];
        [[UIColor colorWithRed:0.75 green:0.79 blue:0.85 alpha:0.90] setStroke];
        datePath.lineWidth = 0.9;
        [datePath stroke];
        NSString *dayStr = [NSString stringWithFormat:@"%ld", (long)dayNum];
        [dayStr drawInRect:CGRectMake(108.0, 166.5, 24.0, 14.0) withAttributes:@{
            NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:10.0 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: inkCol,
            NSParagraphStyleAttributeName: psCenter
        }];
    }];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _clockDialImageView.image = dialImg;

    // 3D Faceted Dauphine Hands + Crimson Sweep Hand + Subdial Hands
    CGPoint dialCenter = CGPointMake(dialSize * 0.5, dialSize * 0.5);
    UIColor *handRightCol = isLight ? [UIColor colorWithRed:0.35 green:0.40 blue:0.48 alpha:1.0] : [UIColor colorWithRed:0.60 green:0.66 blue:0.74 alpha:1.0];

    CGFloat hW = MAX(8.0, ceil(10.0 * s));
    CGFloat hUp = 58.0 * s;
    CGFloat hTail = 6.0 * s;
    UIImage *hImg = [self renderDauphineHandWidth:hW lengthAbove:hUp tailBelow:hTail leftColor:inkCol rightColor:handRightCol];
    _clockHourHandLayer.transform = CATransform3DIdentity;
    _clockHourHandLayer.bounds = CGRectMake(0, 0, hW, hUp + hTail);
    _clockHourHandLayer.anchorPoint = CGPointMake(0.5, hUp / (hUp + hTail));
    _clockHourHandLayer.position = dialCenter;
    _clockHourHandLayer.contents = (__bridge id)hImg.CGImage;

    CGFloat mW = MAX(7.0, ceil(8.0 * s));
    CGFloat mUp = 85.0 * s;
    CGFloat mTail = 6.0 * s;
    UIImage *mImg = [self renderDauphineHandWidth:mW lengthAbove:mUp tailBelow:mTail leftColor:inkCol rightColor:handRightCol];
    _clockMinHandLayer.transform = CATransform3DIdentity;
    _clockMinHandLayer.bounds = CGRectMake(0, 0, mW, mUp + mTail);
    _clockMinHandLayer.anchorPoint = CGPointMake(0.5, mUp / (mUp + mTail));
    _clockMinHandLayer.position = dialCenter;
    _clockMinHandLayer.contents = (__bridge id)mImg.CGImage;

    CGRect secBounds = CGRectZero;
    CGFloat secAnchorY = 0.8;
    UIImage *secImg = [self renderSweepSecondHandWithScale:s color:crimsonCol outBounds:&secBounds outAnchorY:&secAnchorY];
    _clockSecHandLayer.transform = CATransform3DIdentity;
    _clockSecHandLayer.bounds = secBounds;
    _clockSecHandLayer.anchorPoint = CGPointMake(0.5, secAnchorY);
    _clockSecHandLayer.position = dialCenter;
    _clockSecHandLayer.contents = (__bridge id)secImg.CGImage;

    // Subdial hands
    CGFloat subUp = 17.0 * s;
    CGFloat subTail = 4.0 * s;
    UIImage *subLeftImg = [self renderSubdialHandHeight:subUp tail:subTail color:crimsonCol];
    _clockSubLeftHandLayer.transform = CATransform3DIdentity;
    _clockSubLeftHandLayer.bounds = CGRectMake(0, 0, 6.0, subUp + subTail);
    _clockSubLeftHandLayer.anchorPoint = CGPointMake(0.5, subUp / (subUp + subTail));
    _clockSubLeftHandLayer.position = CGPointMake(80.0 * s, 120.0 * s);
    _clockSubLeftHandLayer.contents = (__bridge id)subLeftImg.CGImage;

    UIImage *subRightImg = [self renderSubdialHandHeight:subUp tail:subTail color:inkCol];
    _clockSubRightHandLayer.transform = CATransform3DIdentity;
    _clockSubRightHandLayer.bounds = CGRectMake(0, 0, 6.0, subUp + subTail);
    _clockSubRightHandLayer.anchorPoint = CGPointMake(0.5, subUp / (subUp + subTail));
    _clockSubRightHandLayer.position = CGPointMake(160.0 * s, 120.0 * s);
    _clockSubRightHandLayer.contents = (__bridge id)subRightImg.CGImage;

    // Center Metallic Cap + Ruby Jewel Pin
    CGFloat capSz = MAX(8.0, 10.5 * s);
    UIGraphicsImageRenderer *capR = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(capSz, capSz) format:fmt];
    UIImage *capImg = [capR imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull ctx) {
        CGContextRef c = ctx.CGContext;
        [[UIColor colorWithRed:0.84 green:0.87 blue:0.92 alpha:1.0] setFill];
        CGContextFillEllipseInRect(c, CGRectMake(0, 0, capSz, capSz));
        [crimsonCol setFill];
        CGFloat inner = capSz * 0.44;
        CGContextFillEllipseInRect(c, CGRectMake((capSz - inner) * 0.5, (capSz - inner) * 0.5, inner, inner));
    }];
    _clockCenterCapLayer.bounds = CGRectMake(0, 0, capSz, capSz);
    _clockCenterCapLayer.position = dialCenter;
    _clockCenterCapLayer.contents = (__bridge id)capImg.CGImage;

    // Sapphire Glass Sheen
    CGFloat glassInset = 18.0 * s;
    CGRect glassFrame = CGRectMake(glassInset, glassInset, dialSize - glassInset * 2.0, dialSize - glassInset * 2.0);
    _clockGlassSheenLayer.frame = glassFrame;
    _clockGlassSheenLayer.cornerRadius = glassFrame.size.width * 0.5;
    _clockGlassSheenLayer.masksToBounds = YES;

    [CATransaction commit];
    [self updateChronographHands];
}

- (void)updateChronographHands {
    if (_clockWidgetView.hidden || _clockCachedDialSize < 60.0) return;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *dc = [cal components:(NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond | NSCalendarUnitNanosecond)
                                  fromDate:[NSDate date]];
    if (dc.day != _clockCachedDay) {
        [self renderChronographDialAndHandsIfNeeded:_clockCachedDialSize];
        return;
    }

    double sec = (double)dc.second + (double)dc.nanosecond / 1000000000.0;
    double min = (double)dc.minute + sec / 60.0;
    double hr12 = (double)(dc.hour % 12) + min / 60.0;
    double hr24 = (double)dc.hour + min / 60.0;
    double subMin30 = fmod(min, 30.0);

    CGFloat secA = (CGFloat)((sec / 60.0) * (M_PI * 2.0));
    CGFloat minA = (CGFloat)((min / 60.0) * (M_PI * 2.0));
    CGFloat hrA  = (CGFloat)((hr12 / 12.0) * (M_PI * 2.0));
    CGFloat subLA = (CGFloat)((subMin30 / 30.0) * (M_PI * 2.0));
    CGFloat subRA = (CGFloat)((hr24 / 24.0) * (M_PI * 2.0));

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _clockHourHandLayer.transform = CATransform3DMakeRotation(hrA, 0.0, 0.0, 1.0);
    _clockMinHandLayer.transform = CATransform3DMakeRotation(minA, 0.0, 0.0, 1.0);
    _clockSecHandLayer.transform = CATransform3DMakeRotation(secA, 0.0, 0.0, 1.0);
    _clockSubLeftHandLayer.transform = CATransform3DMakeRotation(subLA, 0.0, 0.0, 1.0);
    _clockSubRightHandLayer.transform = CATransform3DMakeRotation(subRA, 0.0, 0.0, 1.0);
    [CATransaction commit];
}

- (void)onSwapMainTapped {
    [self bumpHeaderActivity];
    if (!_locked && [self.delegate respondsToSelector:@selector(paneViewDidRequestSwapWithMain:)]) {
        [self.delegate paneViewDidRequestSwapWithMain:self];
    }
}
- (void)onPickAppTapped { [self bumpHeaderActivity]; if (!_locked) [self.delegate paneViewDidRequestAppPicker:self]; }
- (void)onCloseTapped { [self bumpHeaderActivity]; if (!_locked) [self.delegate paneViewDidRequestCloseApp:self]; }
- (void)onExpandTapped { [self bumpHeaderActivity]; [self.delegate paneViewDidRequestFullscreenToggle:self]; }
- (void)onScaleTapped { [self bumpHeaderActivity]; if (!_locked) [self.delegate paneViewDidRequestCycleScale:self]; }

- (void)onMediaPrevTapped {
    [self bumpHeaderActivity];
    if ([self.delegate respondsToSelector:@selector(paneView:didTriggerMediaCommand:)]) {
        [self.delegate paneView:self didTriggerMediaCommand:HBMediaCommandPreviousTrack];
    }
}

- (void)onMediaPlayPauseTapped {
    [self bumpHeaderActivity];
    if ([self.delegate respondsToSelector:@selector(paneView:didTriggerMediaCommand:)]) {
        [self.delegate paneView:self didTriggerMediaCommand:HBMediaCommandTogglePlayPause];
    }
}

- (void)onMediaNextTapped {
    [self bumpHeaderActivity];
    if ([self.delegate respondsToSelector:@selector(paneView:didTriggerMediaCommand:)]) {
        [self.delegate paneView:self didTriggerMediaCommand:HBMediaCommandNextTrack];
    }
}

@end
