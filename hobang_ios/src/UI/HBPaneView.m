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
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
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
    _emptyAddButton.hidden = hasApp;
    _swapMainButton.hidden = _locked || !_canSwapToMain || !hasApp;
    _closeButton.hidden = _locked || !hasApp;
    [self updateFloatingCloseVisibility];
    _statusLabel.hidden = YES;
    _mediaWidgetView.hidden = !isMediaWidget;
    _sceneContainerView.hidden = isMediaWidget;
    _sceneContainerView.backgroundColor = (hasApp && !isMediaWidget) ? [UIColor blackColor] : [UIColor clearColor];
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
    if (isMediaWidget) {
        [_spinner stopAnimating];
        for (UIView *sub in _sceneContainerView.subviews) [sub removeFromSuperview];
    }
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
