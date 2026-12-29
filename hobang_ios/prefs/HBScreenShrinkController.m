#import "HBScreenShrinkController.h"
#import "HBTypes.h"
#import <CoreFoundation/CoreFoundation.h>

@interface HBScreenShrinkController ()
@property (nonatomic, strong) UISwitch *enabledSwitch;
@property (nonatomic, strong) UIView *previewScreenView;
@property (nonatomic, strong) UIView *previewActiveView;
@property (nonatomic, strong) UILabel *previewInfoLabel;
@property (nonatomic, strong) NSArray<UISlider *> *edgeSliders;
@property (nonatomic, strong) NSArray<UILabel *> *edgeValueLabels;
@property (nonatomic, strong) NSArray<UIButton *> *minusButtons;
@property (nonatomic, strong) NSArray<UIButton *> *plusButtons;
@property (nonatomic, strong) UIButton *resetButton;
@property (nonatomic, assign) BOOL shrinkEnabled;
@property (nonatomic, assign) NSInteger bottomPct;
@property (nonatomic, assign) NSInteger topPct;
@property (nonatomic, assign) NSInteger leftPct;
@property (nonatomic, assign) NSInteger rightPct;
@property (nonatomic, strong, nullable) NSTimer *notifyDebounceTimer;
@end

@implementation HBScreenShrinkController

- (NSString *)prefsFilePath {
    return @"/var/mobile/Library/Preferences/com.hobang.carplay.prefs.plist";
}

- (NSMutableDictionary *)loadPrefsDictionary {
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:[self prefsFilePath]];
    return dict ? [dict mutableCopy] : [NSMutableDictionary dictionary];
}

- (BOOL)isEnglishMode {
    NSDictionary *dict = [self loadPrefsDictionary];
    id lang = dict[kHBPrefLanguage];
    return ([lang isKindOfClass:[NSString class]] && [lang isEqualToString:@"en"]);
}

- (NSString *)locVi:(NSString *)vi en:(NSString *)en {
    return [self isEnglishMode] ? en : vi;
}

- (void)dealloc {
    [_notifyDebounceTimer invalidate];
}

- (void)loadSavedValues {
    NSDictionary *dict = [self loadPrefsDictionary];
    _shrinkEnabled = dict[kHBPrefScreenShrinkEnabled] ? [dict[kHBPrefScreenShrinkEnabled] boolValue] : NO;
    _bottomPct = dict[kHBPrefScreenShrinkBottomPct] ? MIN(35, MAX(0, [dict[kHBPrefScreenShrinkBottomPct] integerValue])) : 12;
    _topPct = dict[kHBPrefScreenShrinkTopPct] ? MIN(35, MAX(0, [dict[kHBPrefScreenShrinkTopPct] integerValue])) : 0;
    _leftPct = dict[kHBPrefScreenShrinkLeftPct] ? MIN(35, MAX(0, [dict[kHBPrefScreenShrinkLeftPct] integerValue])) : 0;
    _rightPct = dict[kHBPrefScreenShrinkRightPct] ? MIN(35, MAX(0, [dict[kHBPrefScreenShrinkRightPct] integerValue])) : 0;
    if (_topPct + _bottomPct > 45) _bottomPct = MAX(0, 45 - _topPct);
    if (_leftPct + _rightPct > 40) _rightPct = MAX(0, 40 - _leftPct);
}

- (void)persistValuesNow:(BOOL)postImmediately {
    NSMutableDictionary *dict = [self loadPrefsDictionary];
    dict[kHBPrefScreenShrinkEnabled] = @(self.shrinkEnabled);
    dict[kHBPrefScreenShrinkBottomPct] = @(self.bottomPct);
    dict[kHBPrefScreenShrinkTopPct] = @(self.topPct);
    dict[kHBPrefScreenShrinkLeftPct] = @(self.leftPct);
    dict[kHBPrefScreenShrinkRightPct] = @(self.rightPct);

    NSString *path = [self prefsFilePath];
    NSString *dir = [path stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    [dict writeToFile:path atomically:YES];

    [self.notifyDebounceTimer invalidate];
    self.notifyDebounceTimer = nil;
    if (postImmediately) {
        [self postPrefsChangedNotification];
    } else {
        __weak typeof(self) weakSelf = self;
        self.notifyDebounceTimer = [NSTimer scheduledTimerWithTimeInterval:0.08 repeats:NO block:^(NSTimer *timer) {
            [weakSelf postPrefsChangedNotification];
        }];
    }
}

- (void)postPrefsChangedNotification {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kHBPreferencesChangedNotification,
        NULL,
        NULL,
        YES
    );
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self loadSavedValues];
    self.title = [self locVi:@"Thu nhỏ màn hình xe" en:@"Screen Shrink"];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [self.view addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12.0;
    [scroll addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],

        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:16.0],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-16.0],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:14.0],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-24.0],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-32.0]
    ]];

    // 1. Live Preview Card
    UIView *previewCard = [self makeCardView];
    [stack addArrangedSubview:previewCard];

    UIView *screenBox = [[UIView alloc] init];
    screenBox.translatesAutoresizingMaskIntoConstraints = NO;
    screenBox.backgroundColor = [UIColor colorWithRed:0.11 green:0.13 blue:0.18 alpha:1.0];
    screenBox.layer.cornerRadius = 10.0;
    screenBox.layer.borderWidth = 1.2;
    screenBox.layer.borderColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.55].CGColor;
    screenBox.clipsToBounds = YES;
    [previewCard addSubview:screenBox];
    self.previewScreenView = screenBox;

    UIView *activeBox = [[UIView alloc] init];
    activeBox.backgroundColor = [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:0.32];
    activeBox.layer.cornerRadius = 6.0;
    activeBox.layer.borderWidth = 1.5;
    activeBox.layer.borderColor = [UIColor colorWithRed:0.38 green:0.65 blue:0.98 alpha:1.0].CGColor;
    [screenBox addSubview:activeBox];
    self.previewActiveView = activeBox;

    UILabel *hbTag = [[UILabel alloc] init];
    hbTag.translatesAutoresizingMaskIntoConstraints = NO;
    hbTag.text = @"LuxACarPlay";
    hbTag.font = [UIFont boldSystemFontOfSize:13.0];
    hbTag.textColor = [UIColor whiteColor];
    [activeBox addSubview:hbTag];

    UILabel *previewInfo = [[UILabel alloc] init];
    previewInfo.translatesAutoresizingMaskIntoConstraints = NO;
    previewInfo.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    previewInfo.textColor = [UIColor secondaryLabelColor];
    previewInfo.numberOfLines = 0;
    previewInfo.textAlignment = NSTextAlignmentCenter;
    [previewCard addSubview:previewInfo];
    self.previewInfoLabel = previewInfo;

    [NSLayoutConstraint activateConstraints:@[
        [screenBox.topAnchor constraintEqualToAnchor:previewCard.topAnchor constant:12.0],
        [screenBox.centerXAnchor constraintEqualToAnchor:previewCard.centerXAnchor],
        [screenBox.widthAnchor constraintEqualToConstant:230.0],
        [screenBox.heightAnchor constraintEqualToConstant:118.0],

        [hbTag.centerXAnchor constraintEqualToAnchor:activeBox.centerXAnchor],
        [hbTag.centerYAnchor constraintEqualToAnchor:activeBox.centerYAnchor],

        [previewInfo.topAnchor constraintEqualToAnchor:screenBox.bottomAnchor constant:8.0],
        [previewInfo.leadingAnchor constraintEqualToAnchor:previewCard.leadingAnchor constant:12.0],
        [previewInfo.trailingAnchor constraintEqualToAnchor:previewCard.trailingAnchor constant:-12.0],
        [previewInfo.bottomAnchor constraintEqualToAnchor:previewCard.bottomAnchor constant:-12.0]
    ]];

    // 2. Enable Toggle Card
    UIView *switchCard = [self makeCardView];
    [stack addArrangedSubview:switchCard];

    UILabel *swTitle = [[UILabel alloc] init];
    swTitle.translatesAutoresizingMaskIntoConstraints = NO;
    swTitle.text = [self locVi:@"Bật thu nhỏ màn hình" en:@"Enable screen shrink"];
    swTitle.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    swTitle.textColor = [UIColor labelColor];
    [switchCard addSubview:swTitle];

    UILabel *swSub = [[UILabel alloc] init];
    swSub.translatesAutoresizingMaskIntoConstraints = NO;
    swSub.text = [self locVi:@"Tắt = giữ nguyên 100% màn hình như hiện tại. Bật = chừa khoảng trống cho nút điều hòa / nút cứng của xe."
                              en:@"Off = keep 100% full screen. On = reserve space for OEM car climate/control buttons."];
    swSub.font = [UIFont systemFontOfSize:12.0];
    swSub.textColor = [UIColor secondaryLabelColor];
    swSub.numberOfLines = 0;
    [switchCard addSubview:swSub];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    sw.on = self.shrinkEnabled;
    [sw addTarget:self action:@selector(onEnableSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    [switchCard addSubview:sw];
    self.enabledSwitch = sw;

    [NSLayoutConstraint activateConstraints:@[
        [sw.trailingAnchor constraintEqualToAnchor:switchCard.trailingAnchor constant:-14.0],
        [sw.centerYAnchor constraintEqualToAnchor:switchCard.centerYAnchor],

        [swTitle.leadingAnchor constraintEqualToAnchor:switchCard.leadingAnchor constant:14.0],
        [swTitle.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-10.0],
        [swTitle.topAnchor constraintEqualToAnchor:switchCard.topAnchor constant:12.0],

        [swSub.leadingAnchor constraintEqualToAnchor:switchCard.leadingAnchor constant:14.0],
        [swSub.trailingAnchor constraintEqualToAnchor:sw.leadingAnchor constant:-10.0],
        [swSub.topAnchor constraintEqualToAnchor:swTitle.bottomAnchor constant:4.0],
        [swSub.bottomAnchor constraintEqualToAnchor:switchCard.bottomAnchor constant:-12.0]
    ]];

    // 3. 4 Edge Control Cards: 0=Bottom, 1=Top, 2=Left, 3=Right
    NSArray<NSString *> *titles = @[
        [self locVi:@"Cạnh dưới (Đáy — Điều hòa)" en:@"Bottom Margin (AC / Climate Bar)"],
        [self locVi:@"Cạnh trên (Đỉnh)" en:@"Top Margin"],
        [self locVi:@"Cạnh trái" en:@"Left Margin"],
        [self locVi:@"Cạnh phải" en:@"Right Margin"]
    ];

    NSMutableArray *sliders = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray *valLabels = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray *minusBtns = [NSMutableArray arrayWithCapacity:4];
    NSMutableArray *plusBtns = [NSMutableArray arrayWithCapacity:4];

    for (NSInteger i = 0; i < 4; i++) {
        UIView *card = [self makeCardView];
        [stack addArrangedSubview:card];

        UILabel *tLbl = [[UILabel alloc] init];
        tLbl.translatesAutoresizingMaskIntoConstraints = NO;
        tLbl.text = titles[i];
        tLbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        tLbl.textColor = [UIColor labelColor];
        [card addSubview:tLbl];

        UILabel *vLbl = [[UILabel alloc] init];
        vLbl.translatesAutoresizingMaskIntoConstraints = NO;
        vLbl.font = [UIFont monospacedDigitSystemFontOfSize:14.0 weight:UIFontWeightBold];
        vLbl.textColor = [UIColor systemBlueColor];
        vLbl.textAlignment = NSTextAlignmentRight;
        [card addSubview:vLbl];
        [valLabels addObject:vLbl];

        UIButton *minusB = [self makeStepButton:@"−" tag:i action:@selector(onMinusTapped:)];
        UIButton *plusB = [self makeStepButton:@"+" tag:i action:@selector(onPlusTapped:)];
        [card addSubview:minusB];
        [card addSubview:plusB];
        [minusBtns addObject:minusB];
        [plusBtns addObject:plusB];

        UISlider *sl = [[UISlider alloc] init];
        sl.translatesAutoresizingMaskIntoConstraints = NO;
        sl.tag = i;
        sl.minimumValue = 0.0f;
        sl.maximumValue = 35.0f;
        sl.continuous = YES;
        [sl addTarget:self action:@selector(onSliderChanged:) forControlEvents:UIControlEventValueChanged];
        [sl addTarget:self action:@selector(onSliderTouchEnded:) forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
        [card addSubview:sl];
        [sliders addObject:sl];

        [NSLayoutConstraint activateConstraints:@[
            [tLbl.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
            [tLbl.topAnchor constraintEqualToAnchor:card.topAnchor constant:11.0],
            [vLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
            [vLbl.centerYAnchor constraintEqualToAnchor:tLbl.centerYAnchor],
            [tLbl.trailingAnchor constraintLessThanOrEqualToAnchor:vLbl.leadingAnchor constant:-8.0],

            [minusB.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
            [minusB.topAnchor constraintEqualToAnchor:tLbl.bottomAnchor constant:10.0],
            [minusB.widthAnchor constraintEqualToConstant:36.0],
            [minusB.heightAnchor constraintEqualToConstant:32.0],
            [minusB.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-11.0],

            [plusB.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
            [plusB.centerYAnchor constraintEqualToAnchor:minusB.centerYAnchor],
            [plusB.widthAnchor constraintEqualToConstant:36.0],
            [plusB.heightAnchor constraintEqualToConstant:32.0],

            [sl.leadingAnchor constraintEqualToAnchor:minusB.trailingAnchor constant:10.0],
            [sl.trailingAnchor constraintEqualToAnchor:plusB.leadingAnchor constant:-10.0],
            [sl.centerYAnchor constraintEqualToAnchor:minusB.centerYAnchor]
        ]];
    }

    self.edgeSliders = sliders;
    self.edgeValueLabels = valLabels;
    self.minusButtons = minusBtns;
    self.plusButtons = plusBtns;

    // 4. Reset Button
    UIButton *resetBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    resetBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [resetBtn setTitle:[self locVi:@"Đặt lại mặc định (Đáy 12%, các cạnh 0%)" en:@"Reset Default (Bottom 12%, others 0%)"] forState:UIControlStateNormal];
    [resetBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    resetBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14.5];
    resetBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0];
    resetBtn.layer.cornerRadius = 12.0;
    [resetBtn addTarget:self action:@selector(onResetTapped) forControlEvents:UIControlEventTouchUpInside];
    [resetBtn.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [stack addArrangedSubview:resetBtn];
    self.resetButton = resetBtn;

    [self refreshControlsAndPreview];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updatePreviewFrame];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.notifyDebounceTimer) {
        [self.notifyDebounceTimer invalidate];
        self.notifyDebounceTimer = nil;
        [self postPrefsChangedNotification];
    }
}

- (UIView *)makeCardView {
    UIView *v = [[UIView alloc] init];
    v.translatesAutoresizingMaskIntoConstraints = NO;
    v.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    v.layer.cornerRadius = 12.0;
    return v;
}

- (UIButton *)makeStepButton:(NSString *)title tag:(NSInteger)tag action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.tag = tag;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:18.0];
    b.backgroundColor = [UIColor tertiarySystemFillColor];
    b.layer.cornerRadius = 8.0;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (NSInteger)valueForEdge:(NSInteger)idx {
    switch (idx) {
        case 0: return self.bottomPct;
        case 1: return self.topPct;
        case 2: return self.leftPct;
        case 3: return self.rightPct;
        default: return 0;
    }
}

- (void)setValue:(NSInteger)val forEdge:(NSInteger)idx {
    NSInteger c = MIN(35, MAX(0, val));
    switch (idx) {
        case 0:
            if (c + self.topPct > 45) self.topPct = MAX(0, 45 - c);
            self.bottomPct = c;
            break;
        case 1:
            if (c + self.bottomPct > 45) self.bottomPct = MAX(0, 45 - c);
            self.topPct = c;
            break;
        case 2:
            if (c + self.rightPct > 40) self.rightPct = MAX(0, 40 - c);
            self.leftPct = c;
            break;
        case 3:
            if (c + self.leftPct > 40) self.leftPct = MAX(0, 40 - c);
            self.rightPct = c;
            break;
        default:
            break;
    }
}

- (void)refreshControlsAndPreview {
    self.enabledSwitch.on = self.shrinkEnabled;
    for (NSInteger i = 0; i < 4; i++) {
        NSInteger val = [self valueForEdge:i];
        self.edgeSliders[i].value = (float)val;
        self.edgeSliders[i].enabled = self.shrinkEnabled;
        self.minusButtons[i].enabled = self.shrinkEnabled;
        self.plusButtons[i].enabled = self.shrinkEnabled;
        self.edgeValueLabels[i].text = [NSString stringWithFormat:@"%ld%%", (long)val];
        CGFloat alpha = self.shrinkEnabled ? 1.0 : 0.45;
        self.edgeSliders[i].alpha = alpha;
        self.minusButtons[i].alpha = alpha;
        self.plusButtons[i].alpha = alpha;
        self.edgeValueLabels[i].alpha = alpha;
    }
    [self updatePreviewFrame];
}

- (void)updatePreviewFrame {
    CGSize sz = self.previewScreenView.bounds.size;
    if (sz.width < 10.0 || sz.height < 10.0) return;
    if (!self.shrinkEnabled) {
        self.previewActiveView.frame = CGRectMake(2.0, 2.0, sz.width - 4.0, sz.height - 4.0);
        self.previewInfoLabel.text = [self locVi:@"Đang TẮT — Hiển thị tràn 100% màn hình xe như hiện tại."
                                                en:@"OFF — Displaying full 100% car screen as default."];
        return;
    }
    CGFloat l = floor(sz.width * ((CGFloat)self.leftPct / 100.0));
    CGFloat r = floor(sz.width * ((CGFloat)self.rightPct / 100.0));
    CGFloat t = floor(sz.height * ((CGFloat)self.topPct / 100.0));
    CGFloat b = floor(sz.height * ((CGFloat)self.bottomPct / 100.0));
    self.previewActiveView.frame = CGRectMake(l + 2.0, t + 2.0, MAX(20.0, sz.width - l - r - 4.0), MAX(16.0, sz.height - t - b - 4.0));
    self.previewInfoLabel.text = [NSString stringWithFormat:
        [self locVi:@"Đang BẬT • Dưới %ld%% • Trên %ld%% • Trái %ld%% • Phải %ld%%"
                 en:@"ON • Bottom %ld%% • Top %ld%% • Left %ld%% • Right %ld%%"],
        (long)self.bottomPct, (long)self.topPct, (long)self.leftPct, (long)self.rightPct];
}

- (void)onEnableSwitchChanged:(UISwitch *)sender {
    self.shrinkEnabled = sender.isOn;
    [self refreshControlsAndPreview];
    [self persistValuesNow:YES];
}

- (void)onSliderChanged:(UISlider *)sender {
    NSInteger val = (NSInteger)llroundf(sender.value);
    [self setValue:val forEdge:sender.tag];
    [self refreshControlsAndPreview];
    [self persistValuesNow:NO];
}

- (void)onSliderTouchEnded:(UISlider *)sender {
    NSInteger val = (NSInteger)llroundf(sender.value);
    [self setValue:val forEdge:sender.tag];
    [self refreshControlsAndPreview];
    [self persistValuesNow:YES];
}

- (void)onMinusTapped:(UIButton *)sender {
    NSInteger idx = sender.tag;
    [self setValue:([self valueForEdge:idx] - 1) forEdge:idx];
    [self refreshControlsAndPreview];
    [self persistValuesNow:YES];
}

- (void)onPlusTapped:(UIButton *)sender {
    NSInteger idx = sender.tag;
    [self setValue:([self valueForEdge:idx] + 1) forEdge:idx];
    [self refreshControlsAndPreview];
    [self persistValuesNow:YES];
}

- (void)onResetTapped {
    self.bottomPct = 12;
    self.topPct = 0;
    self.leftPct = 0;
    self.rightPct = 0;
    [self refreshControlsAndPreview];
    [self persistValuesNow:YES];
}

@end
