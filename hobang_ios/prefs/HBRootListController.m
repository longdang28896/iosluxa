#import "HBRootListController.h"
#import "HBTypes.h"
#import "HBIconData.h"
#import <Preferences/PSSpecifier.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <spawn.h>

extern char **environ;

@interface HBRootListController ()
@property (nonatomic, strong, nullable) id pinLocationManager;
@property (nonatomic, assign) BOOL waitingForParkingPin;
@property (nonatomic, assign) double pinRequestStartTime;
@property (nonatomic, assign) NSUInteger pinRequestGen;
@property (nonatomic, assign) BOOL darwinPinObserverRegistered;
@property (nonatomic, assign) BOOL didCheckFirstTimeIntro;
@property (nonatomic, assign) BOOL hasAppearedOnce;
@property (nonatomic, strong, nullable) UILabel *headerSubLabel;
@property (nonatomic, strong, nullable) UIButton *headerAboutBtn;
- (void)handleSpringBoardParkingPinDone;
@end

static void HBPinParkingDoneDarwinCallback(CFNotificationCenterRef center,
                                           void *observer,
                                           CFStringRef name,
                                           const void *object,
                                           CFDictionaryRef userInfo) {
    HBRootListController *ctrl = (__bridge HBRootListController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        [ctrl handleSpringBoardParkingPinDone];
    });
}

@implementation HBRootListController

- (void)dealloc {
    if (_darwinPinObserverRegistered) {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self,
            (__bridge CFStringRef)kHBPinParkingDoneNotification,
            NULL
        );
        _darwinPinObserverRegistered = NO;
    }
    if (_pinLocationManager && [_pinLocationManager respondsToSelector:NSSelectorFromString(@"stopUpdatingLocation")]) {
        ((void (*)(id, SEL))objc_msgSend)(_pinLocationManager, NSSelectorFromString(@"stopUpdatingLocation"));
    }
}

- (NSString *)prefsFilePath {
    // /var/mobile/Library/Preferences luôn có quyền ghi từ ứng dụng Cài đặt trên cả Rootless & Rootful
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

- (id)sanitizePlistObject:(id)obj {
    if (!obj || [obj isKindOfClass:[NSNull class]]) return nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *clean = [NSMutableDictionary dictionary];
        [(NSDictionary *)obj enumerateKeysAndObjectsUsingBlock:^(id key, id val, BOOL *stop) {
            if (![key isKindOfClass:[NSString class]]) return;
            id sv = [self sanitizePlistObject:val];
            if (sv) clean[key] = sv;
        }];
        return clean;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *clean = [NSMutableArray array];
        for (id item in (NSArray *)obj) {
            id sv = [self sanitizePlistObject:item];
            if (sv) [clean addObject:sv];
        }
        return clean;
    }
    if ([obj isKindOfClass:[NSString class]] ||
        [obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSDate class]] ||
        [obj isKindOfClass:[NSData class]]) {
        return obj;
    }
    return nil;
}

- (BOOL)savePrefsDictionary:(NSDictionary *)dict {
    NSDictionary *cleanDict = [self sanitizePlistObject:dict] ?: @{};
    NSString *path = [self prefsFilePath];
    NSString *dir = [path stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    BOOL ok = [cleanDict writeToFile:path atomically:YES];
    if (ok) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge CFStringRef)kHBPreferencesChangedNotification,
            NULL,
            NULL,
            YES
        );
    }
    return ok;
}

- (void)localizeSpecifier:(PSSpecifier *)sp isEnglish:(BOOL)en {
    if (!en || !sp) return;
    static NSDictionary<NSString *, NSString *> *kEnMap = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        kEnMap = @{
            @"HoBang CarPlay v1.6": @"HoBang CarPlay v1.6",
            @"Buồng lái chia màn hình siêu nhẹ cho CarPlay trên màn hình zin ô tô. Tối ưu chạy mượt ngay cả trên iPhone 6s / SE / 7 / 8 (2GB RAM).": @"Ultra-light CarPlay split-screen cockpit. Smooth even on 2GB RAM iPhones.",
            @"Bật HoBang trên CarPlay": @"Enable HoBang on CarPlay",
            @"Tự mở khi cắm cáp / CarPlay không dây": @"Auto-launch when CarPlay connects",
            @"Vuốt từ phải sang trái để mở tất cả ứng dụng": @"Swipe right-to-left to open All Apps drawer",
            @"Ngôn ngữ / Language": @"Language / Ngôn ngữ",
            @"Ảnh nền phía sau (Cá nhân hóa)": @"Background Wallpaper",
            @"Chọn bất kỳ ảnh nào từ Thư viện ảnh iPhone làm nền phía sau giao diện chia màn hình trên xe. Tự động nén tối ưu cho máy RAM yếu.": @"Pick any photo from iPhone Photos as background behind split-screen panes.",
            @"Bật ảnh nền cá nhân phía sau": @"Enable custom wallpaper",
            @"Chọn ảnh nền từ Thư viện ảnh iPhone": @"Choose wallpaper from Photos",
            @"Độ làm tối ảnh nền (dễ nhìn chữ)": @"Wallpaper dim level",
            @"Xóa ảnh nền cá nhân (Về nền mặc định)": @"Reset custom wallpaper (Default)",
            @"Ứng dụng iPhone trên CarPlay": @"iPhone Apps on CarPlay",
            @"Chọn bất kỳ ứng dụng nào đã cài trên iPhone (YouTube, Google Maps, Vietmap, Zalo, TikTok, Spotify...) để mở và chia màn hình trên màn hình zin của xe.": @"Select any iPhone app (YouTube, Google Maps, Zalo, Spotify...) to display on CarPlay.",
            @"Chọn ứng dụng hiển thị trên CarPlay": @"Select CarPlay apps",
            @"Mở khóa tất cả ứng dụng iPhone": @"Unlock all iPhone apps",
            @"Chia màn hình & Giao diện": @"Split-Screen & Appearance",
            @"HoBang tự lưu 4 setup chia màn hình gần nhất. \"Giữ bố cục gốc iPhone\": Bật = giữ bố cục gốc điện thoại rồi co/giãn khít 100% ô chia; Tắt = app tự dàn trang lại thật theo kích thước ô chia, chữ/icon vừa vặn 1:1 không bị giãn méo.": @"Saves 4 recent split setups. \"Keep native iPhone layout\": On = keep native phone layout and stretch 100% to fill pane; Off = true dynamic reflow to pane size (1:1, no distortion).",
            @"Kiểu chia mặc định": @"Default split layout",
            @"Giao diện Sáng / Tối": @"Light / Dark theme",
            @"Cỡ chữ & nút bấm": @"Text & button size",
            @"Full toàn màn hình (không khung nhỏ)": @"Full-screen split (edge-to-edge)",
            @"Giữ bố cục gốc iPhone (co giãn khít 100% ô)": @"Keep native iPhone layout (stretch 100% to fill)",
            @"Hiện thanh tiêu đề ô (trong suốt)": @"Show pane title bar (transparent)",
            @"Khóa bố cục (chống chạm nhầm khi lái)": @"Lock layout while driving",
            @"Thu nhỏ màn hình (tránh nút điều hòa / nút xe)": @"Shrink screen (avoid car AC / OEM buttons)",
            @"Tùy chỉnh kích thước màn hình thu nhỏ": @"Customize shrink screen margins",
            @"Thanh Dock điều khiển": @"Dock Control Bar",
            @"Tùy chỉnh vị trí, màu nền trong suốt / đậm và bật tắt từng nút hiển thị trên thanh Dock điều khiển.": @"Customize Dock position, transparency, auto-hide and visible controls.",
            @"Hiện thanh Dock điều khiển": @"Show Dock control bar",
            @"Tự ẩn thanh Dock (vuốt ra 5–10s tự ẩn)": @"Auto-hide Dock (swipe to show 5–10s)",
            @"Thời gian hiện Dock trước khi tự ẩn": @"Auto-hide Dock duration",
            @"Thanh Dock trong suốt (Tắt = Nền đậm)": @"Transparent Dock (Off = Solid)",
            @"Vị trí thanh Dock": @"Dock position",
            @"Hiện Đồng hồ & Pin trên Dock": @"Show Clock & Battery on Dock",
            @"Hiển thị tốc độ GPS (km/h) trên Dock": @"Show GPS Speed (km/h) on Dock",
            @"Hiện 3 ứng dụng gần nhất trên Dock": @"Show 3 recent apps on Dock",
            @"Hiện nút Siri / Giọng nói trên Dock": @"Show Siri / Voice button on Dock",
            @"Hiện nút Khóa bố cục trên Dock": @"Show Layout Lock button on Dock",
            @"Hỗ trợ lái xe thông minh": @"Smart Driving Assist",
            @"Vuốt cạnh trái màn hình để chỉnh độ sáng, vuốt cạnh phải để chỉnh âm lượng mà không cần nhìn màn hình.": @"Swipe left edge for brightness, right edge for volume.",
            @"Hiện tên bài hát đang phát": @"Show Now Playing bar",
            @"Vuốt mép trái/phải (Sáng & Âm lượng)": @"Edge gestures (Brightness & Volume)",
            @"Tự ghim vị trí đỗ xe khi tắt máy": @"Auto-pin parking spot on disconnect",
            @"Ghim vị trí đỗ xe hiện tại (GPS)": @"Pin current parking location (GPS)",
            @"Tìm xe đã đỗ trên Bản đồ": @"Find parked car on Maps",
            @"Hiệu năng & Chống giật máy yếu": @"Performance & Low-RAM Optimization",
            @"Chế độ Tiết kiệm RAM tự động bật trên máy ≤ 2GB RAM, tắt hiệu ứng nặng và bảo vệ máy không bị văng Safe Mode.": @"Automatically optimizes memory on ≤ 2GB RAM devices to prevent Safe Mode.",
            @"Chế độ Tiết kiệm RAM (LITE)": @"Low-RAM Mode (LITE)",
            @"Số ô chạy đồng thời tối đa": @"Max simultaneous panes",
            @"Giảm hiệu ứng chuyển động (Siêu nhẹ)": @"Reduce motion effects",
            @"Ngủ sâu khi rút cáp (Tiết kiệm pin)": @"Deep sleep when disconnected",
            @"Watchdog chống tràn RAM / Safe Mode": @"RAM & Anti-freeze Watchdog",
            @"Sao lưu & Áp dụng nhanh": @"Backup & Quick Actions",
            @"Hầu hết cài đặt có hiệu lực ngay lập tức. Chỉ cần Respring sau khi lần đầu cài đặt hoặc thay đổi danh sách mở khóa app CarPlay.": @"Most settings apply immediately. Respring only after changing CarPlay app unlocks.",
            @"Bật / Ẩn HoBang trên CarPlay ngay": @"Show / Hide HoBang on CarPlay now",
            @"Sao lưu cấu hình (Copy JSON)": @"Export config (Copy JSON)",
            @"Khôi phục cấu hình từ JSON": @"Restore config from JSON",
            @"Respring (Khởi động lại SpringBoard)": @"Respring (Restart SpringBoard)"
        };
    });

    if (sp.name && kEnMap[sp.name]) {
        sp.name = kEnMap[sp.name];
    }
    NSString *footer = [sp propertyForKey:@"footerText"];
    if (footer && kEnMap[footer]) {
        [sp setProperty:kEnMap[footer] forKey:@"footerText"];
    }
    NSString *key = [sp propertyForKey:@"key"];
    NSDictionary *td = nil;
    NSArray *vals = nil;
    if ([key isEqualToString:kHBPrefWallpaperDim]) {
        vals = @[@0, @25, @45, @65];
        td = @{ @0: @"None (0%)", @25: @"Light (25%)", @45: @"Balanced (45%)", @65: @"Deep (65%)" };
    } else if ([key isEqualToString:kHBPrefLayoutMode]) {
        vals = @[@0, @1, @2, @3, @4, @5, @6, @7, @8, @9];
        td = @{
            @0: @"Full Screen (1 Pane)", @1: @"Split Horizontal (Free resize)", @2: @"Split Top / Bottom (2 Panes)",
            @3: @"1 Main Left + 2 Right (3 Panes)", @4: @"1 Main Top + 2 Bottom (3 Panes)", @5: @"Quad Grid (2x2)",
            @6: @"Picture in Picture - PiP (4 corners)", @7: @"3 Columns (Widescreen)",
            @8: @"2 Left + 1 Main Right (3 Panes)", @9: @"2 Top + 1 Main Bottom (3 Panes)"
        };
    } else if ([key isEqualToString:kHBPrefThemeMode]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Auto (06:00 Light / 18:00 Dark)", @1: @"Always Dark", @2: @"Always Light" };
    } else if ([key isEqualToString:kHBPrefUiScale]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Compact (7 inch)", @1: @"Standard (8-9 inch)", @2: @"Large (10-12 inch)" };
    } else if ([key isEqualToString:kHBPrefDockPosition]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Left Edge (Recommended)", @1: @"Bottom Edge", @2: @"Right Edge" };
    } else if ([key isEqualToString:kHBPrefAutoHideDockDelay]) {
        vals = @[@5, @7, @10];
        td = @{ @5: @"5 seconds", @7: @"7 seconds (Recommended)", @10: @"10 seconds" };
    } else if ([key isEqualToString:kHBPrefLowRAMMode]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Auto (On if ≤ 2GB RAM)", @1: @"Always On (Ultra-light)", @2: @"Off (4GB+ RAM)" };
    } else if ([key isEqualToString:kHBPrefMaxActivePanes]) {
        vals = @[@1, @2, @3, @4];
        td = @{ @1: @"1 pane", @2: @"2 panes (2GB RAM)", @3: @"3 panes", @4: @"4 panes (3GB+ RAM)" };
    }
    if (td && vals) {
        SEL setTdSel = NSSelectorFromString(@"setTitleDictionary:");
        if ([sp respondsToSelector:setTdSel]) {
            ((void (*)(id, SEL, id))objc_msgSend)(sp, setTdSel, td);
        }
        SEL setValsSel = NSSelectorFromString(@"setValues:titles:");
        if ([sp respondsToSelector:setValsSel]) {
            NSMutableArray *titles = [NSMutableArray arrayWithCapacity:vals.count];
            for (id v in vals) [titles addObject:td[v] ?: @""];
            ((void (*)(id, SEL, id, id))objc_msgSend)(sp, setValsSel, vals, titles);
        }
    }
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
        BOOL en = [self isEnglishMode];
        for (PSSpecifier *sp in _specifiers) {
            [self localizeSpecifier:sp isEnglish:en];
        }
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"HoBang";

    // Biểu tượng Logo / Giới thiệu ở góc phải thanh điều hướng
    NSData *navIconData = [NSData dataWithBytesNoCopy:(void *)kHBIconPNGBytes length:kHBIconPNGSize freeWhenDone:NO];
    UIImage *navImg = [[UIImage imageWithData:navIconData] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    UIButton *cornerAboutBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    cornerAboutBtn.frame = CGRectMake(0, 0, 32, 32);
    if (navImg) {
        [cornerAboutBtn setImage:navImg forState:UIControlStateNormal];
        cornerAboutBtn.imageView.contentMode = UIViewContentModeScaleAspectFit;
        cornerAboutBtn.imageEdgeInsets = UIEdgeInsetsMake(3, 3, 3, 3);
    } else {
        [cornerAboutBtn setTitle:@"ⓘ" forState:UIControlStateNormal];
    }
    cornerAboutBtn.backgroundColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.14 alpha:0.92];
    cornerAboutBtn.layer.cornerRadius = 16.0;
    cornerAboutBtn.layer.borderWidth = 1.0;
    cornerAboutBtn.layer.borderColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.75].CGColor;
    [cornerAboutBtn addTarget:self action:@selector(showAboutIntroModal) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:cornerAboutBtn];

    // Header banner dạng card bo góc cân đối chuẩn iOS 16 InsetGrouped
    NSUInteger ramMB = (NSUInteger)([NSProcessInfo processInfo].physicalMemory / (1024ULL * 1024ULL));
    BOOL isLowRAM = (ramMB <= 2300);

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 112)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.05 green:0.07 blue:0.12 alpha:1.0];
    card.layer.cornerRadius = 16.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithRed:0.83 green:0.69 blue:0.22 alpha:0.35].CGColor;
    card.clipsToBounds = YES;
    [header addSubview:card];

    UIView *iconTile = [[UIView alloc] init];
    iconTile.translatesAutoresizingMaskIntoConstraints = NO;
    iconTile.backgroundColor = [UIColor colorWithRed:0.04 green:0.05 blue:0.09 alpha:1.0];
    iconTile.layer.cornerRadius = 14.0;
    iconTile.layer.borderWidth = 1.25;
    iconTile.layer.borderColor = [UIColor colorWithRed:0.86 green:0.72 blue:0.26 alpha:0.75].CGColor;
    iconTile.clipsToBounds = YES;
    [card addSubview:iconTile];

    NSData *iconData = [NSData dataWithBytesNoCopy:(void *)kHBIconPNGBytes length:kHBIconPNGSize freeWhenDone:NO];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage imageWithData:iconData]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconTile addSubview:iconView];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"HoBang";
    titleLbl.textColor = [UIColor whiteColor];
    titleLbl.font = [UIFont systemFontOfSize:24 weight:UIFontWeightHeavy];
    [card addSubview:titleLbl];

    UIButton *aboutPill = [UIButton buttonWithType:UIButtonTypeSystem];
    aboutPill.translatesAutoresizingMaskIntoConstraints = NO;
    [aboutPill setTitle:[self locVi:@"ⓘ Giới thiệu" en:@"ⓘ About"] forState:UIControlStateNormal];
    [aboutPill setTitleColor:[UIColor colorWithRed:0.96 green:0.87 blue:0.55 alpha:1.0] forState:UIControlStateNormal];
    aboutPill.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    aboutPill.backgroundColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.16];
    aboutPill.layer.cornerRadius = 11.0;
    aboutPill.layer.borderWidth = 0.8;
    aboutPill.layer.borderColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.55].CGColor;
    aboutPill.contentEdgeInsets = UIEdgeInsetsMake(3, 8, 3, 8);
    [aboutPill addTarget:self action:@selector(showAboutIntroModal) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:aboutPill];
    self.headerAboutBtn = aboutPill;

    UILabel *subLbl = [[UILabel alloc] init];
    subLbl.translatesAutoresizingMaskIntoConstraints = NO;
    subLbl.text = [NSString stringWithFormat:@"CarPlay Split-Screen • RAM %lu MB%@",
                   (unsigned long)ramMB,
                   isLowRAM ? [self locVi:@" (Tối ưu Lux A2.0)" en:@" (Lux A2.0 Tuned)"] : [self locVi:@" (Hiệu năng tối đa)" en:@" (Full Performance)"]];
    subLbl.textColor = isLowRAM ? [UIColor colorWithRed:0.96 green:0.62 blue:0.04 alpha:1.0]
                                : [UIColor colorWithRed:0.90 green:0.78 blue:0.42 alpha:1.0];
    subLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    subLbl.adjustsFontSizeToFitWidth = YES;
    subLbl.minimumScaleFactor = 0.75;
    [card addSubview:subLbl];
    self.headerSubLabel = subLbl;

    [NSLayoutConstraint activateConstraints:@[
        [card.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:16],
        [card.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-16],
        [card.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [card.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-8],

        [iconTile.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
        [iconTile.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [iconTile.widthAnchor constraintEqualToConstant:52],
        [iconTile.heightAnchor constraintEqualToConstant:52],

        [iconView.leadingAnchor constraintEqualToAnchor:iconTile.leadingAnchor constant:6],
        [iconView.trailingAnchor constraintEqualToAnchor:iconTile.trailingAnchor constant:-6],
        [iconView.topAnchor constraintEqualToAnchor:iconTile.topAnchor constant:6],
        [iconView.bottomAnchor constraintEqualToAnchor:iconTile.bottomAnchor constant:-6],

        [aboutPill.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
        [aboutPill.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [aboutPill.heightAnchor constraintEqualToConstant:24],

        [titleLbl.leadingAnchor constraintEqualToAnchor:iconTile.trailingAnchor constant:14],
        [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:aboutPill.leadingAnchor constant:-8],
        [titleLbl.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],

        [subLbl.leadingAnchor constraintEqualToAnchor:iconTile.trailingAnchor constant:14],
        [subLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
        [subLbl.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:5]
    ]];

    self.table.tableHeaderView = header;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.hasAppearedOnce) {
        [self reloadSpecifiers];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.hasAppearedOnce = YES;
    if (!self.didCheckFirstTimeIntro) {
        self.didCheckFirstTimeIntro = YES;
        NSMutableDictionary *dict = [self loadPrefsDictionary];
        if (![dict[kHBPrefHasSeenIntro] boolValue]) {
            dict[kHBPrefHasSeenIntro] = @YES;
            [self savePrefsDictionary:dict];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showAboutIntroModal];
            });
        }
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *header = self.table.tableHeaderView;
    if (header && self.table.bounds.size.width > 0 && fabs(header.frame.size.width - self.table.bounds.size.width) > 0.5) {
        CGRect f = header.frame;
        f.size.width = self.table.bounds.size.width;
        header.frame = f;
        self.table.tableHeaderView = header;
    }
}

- (id)readPreferenceValue:(PSSpecifier *)specifier {
    NSDictionary *dict = [self loadPrefsDictionary];
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return [specifier propertyForKey:@"default"];
    if (dict[key] == nil && [key isEqualToString:kHBPrefKeepNativeAppLayout]) {
        NSOperatingSystemVersion ver = [NSProcessInfo processInfo].operatingSystemVersion;
        return @(ver.majorVersion < 16);
    }
    return dict[key] ?: [specifier propertyForKey:@"default"];
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return;
    NSMutableDictionary *dict = [self loadPrefsDictionary];
    if (value) {
        dict[key] = value;
    } else {
        [dict removeObjectForKey:key];
    }
    [self savePrefsDictionary:dict];
    if ([key isEqualToString:kHBPrefLanguage]) {
        [self.headerAboutBtn setTitle:[self locVi:@"ⓘ Giới thiệu" en:@"ⓘ About"] forState:UIControlStateNormal];
        [self reloadSpecifiers];
    }
}

#pragma mark - Author & Features Intro Modal

- (void)showAboutIntroModal {
    BOOL en = [self isEnglishMode];
    NSString *title = en ? @"About HoBang" : @"Giới thiệu HoBang";
    NSString *body = en
        ? @"Author: Hồ Lâm Bằng\n\n"
          @"Key Features of HoBang:\n"
          @"• Split-screen CarPlay & Android Auto (10 flexible layouts including PiP 4 corners, 3 columns, 2+1 splits).\n"
          @"• Resize every pane freely (supports resizing all 3 panes) & double-tap divider to swap.\n"
          @"• Full-screen edge-to-edge split mode & transparent pane title bars.\n"
          @"• Auto-hide Dock (swipe out for 5–10s then auto-hide) + 3 recent apps + clock/battery.\n"
          @"• Real-time GPS speed (km/h) & Auto Parking Pin (find parked car).\n"
          @"• Edge swipe brightness/volume gestures, Now Playing bar, custom wallpaper & Low-RAM LITE mode.\n"
          @"• Vietnamese & English language support."
        : @"Tác giả phần mềm: Hồ Lâm Bằng\n\n"
          @"Tất cả tính năng nổi bật của HoBang:\n"
          @"• Chia màn hình CarPlay & Android Auto với 10 kiểu chia linh hoạt (gồm PiP 4 góc, 3 cột ngang, 2+1 trên/dưới/trái/phải).\n"
          @"• Kéo chỉnh kích thước từng ô (hỗ trợ chỉnh cả 3 ô khi chia 3 màn hình) & chạm đúp vách ngăn để đảo vị trí.\n"
          @"• Tùy chỉnh Full toàn màn hình (không khung nhỏ) & thanh tiêu đề ô trong suốt.\n"
          @"• Tự ẩn thanh Dock (vuốt ra khoảng 5–10 giây rồi tự trượt vào) + 3 app gần nhất + đồng hồ/pin.\n"
          @"• Hiển thị tốc độ GPS thực tế (km/h) & tự ghim vị trí đỗ xe (tìm xe trên Bản đồ).\n"
          @"• Vuốt mép trái/phải chỉnh sáng & âm lượng, hiện bài đang phát, ảnh nền cá nhân, chế độ LITE tối ưu máy RAM yếu.\n"
          @"• Hỗ trợ song ngữ Tiếng Việt & English.";

    UIViewController *vc = [[UIViewController alloc] init];
    vc.title = title;
    vc.view.backgroundColor = [UIColor systemBackgroundColor];
    vc.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:(en ? @"Close" : @"Đóng")
                                                                            style:UIBarButtonItemStyleDone
                                                                           target:self
                                                                           action:@selector(dismissAboutIntroModal)];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.alwaysBounceVertical = YES;
    [vc.view addSubview:scroll];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 14.0;
    [scroll addSubview:stack];

    UILabel *bodyLbl = [[UILabel alloc] init];
    bodyLbl.translatesAutoresizingMaskIntoConstraints = NO;
    bodyLbl.text = body;
    bodyLbl.numberOfLines = 0;
    bodyLbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightRegular];
    bodyLbl.textColor = [UIColor labelColor];
    [stack addArrangedSubview:bodyLbl];

    UILabel *coffeeLbl = [[UILabel alloc] init];
    coffeeLbl.translatesAutoresizingMaskIntoConstraints = NO;
    coffeeLbl.text = en
        ? @"☕ You can buy admin a cup of coffee\n(bạn có thể mời admin 1 cốc cafe)"
        : @"☕ bạn có thể mời admin 1 cốc cafe";
    coffeeLbl.numberOfLines = 0;
    coffeeLbl.textAlignment = NSTextAlignmentCenter;
    coffeeLbl.font = [UIFont boldSystemFontOfSize:15.0];
    coffeeLbl.textColor = [UIColor colorWithRed:0.80 green:0.58 blue:0.10 alpha:1.0];
    [stack addArrangedSubview:coffeeLbl];

    NSString *qrPath = [[NSBundle bundleForClass:self.class] pathForResource:@"HoBangDonateQR" ofType:@"jpg"];
    UIImage *qrImage = qrPath ? [UIImage imageWithContentsOfFile:qrPath] : nil;
    if (qrImage) {
        UIView *qrCard = [[UIView alloc] init];
        qrCard.translatesAutoresizingMaskIntoConstraints = NO;
        qrCard.backgroundColor = [UIColor whiteColor];
        qrCard.layer.cornerRadius = 14.0;
        qrCard.layer.borderWidth = 1.2;
        qrCard.layer.borderColor = [UIColor colorWithRed:0.84 green:0.69 blue:0.25 alpha:0.85].CGColor;
        qrCard.clipsToBounds = YES;

        UIImageView *qrView = [[UIImageView alloc] initWithImage:qrImage];
        qrView.translatesAutoresizingMaskIntoConstraints = NO;
        qrView.contentMode = UIViewContentModeScaleAspectFit;
        [qrCard addSubview:qrView];
        [stack addArrangedSubview:qrCard];

        CGFloat aspect = (qrImage.size.width > 1.0) ? (qrImage.size.height / qrImage.size.width) : 1.254;
        NSLayoutConstraint *prefW = [qrCard.widthAnchor constraintEqualToConstant:240.0];
        prefW.priority = UILayoutPriorityDefaultHigh;
        [NSLayoutConstraint activateConstraints:@[
            prefW,
            [qrCard.widthAnchor constraintLessThanOrEqualToConstant:250.0],
            [qrCard.widthAnchor constraintLessThanOrEqualToAnchor:stack.widthAnchor],
            [qrView.leadingAnchor constraintEqualToAnchor:qrCard.leadingAnchor constant:6.0],
            [qrView.trailingAnchor constraintEqualToAnchor:qrCard.trailingAnchor constant:-6.0],
            [qrView.topAnchor constraintEqualToAnchor:qrCard.topAnchor constant:6.0],
            [qrView.bottomAnchor constraintEqualToAnchor:qrCard.bottomAnchor constant:-6.0],
            [qrView.heightAnchor constraintEqualToAnchor:qrView.widthAnchor multiplier:aspect]
        ]];
    }

    UIButton *copyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    copyBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [copyBtn setTitle:(en ? @"Copy Account: 108877106680 (VietinBank)" : @"Sao chép STK: 108877106680 (VietinBank)") forState:UIControlStateNormal];
    [copyBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    copyBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13.0];
    copyBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.39 blue:0.92 alpha:1.0];
    copyBtn.layer.cornerRadius = 10.0;
    copyBtn.contentEdgeInsets = UIEdgeInsetsMake(9.0, 16.0, 9.0, 16.0);
    [copyBtn addTarget:self action:@selector(copyDonateAccountNumber:) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:copyBtn];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor],

        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:18.0],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-18.0],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:18.0],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-24.0],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-36.0],

        [bodyLbl.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [coffeeLbl.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
    ]];

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)dismissAboutIntroModal {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)copyDonateAccountNumber:(UIButton *)sender {
    [UIPasteboard generalPasteboard].string = @"108877106680";
    BOOL en = [self isEnglishMode];
    [sender setTitle:(en ? @"✓ Copied: 108877106680 (HO LAM BANG)" : @"✓ Đã sao chép STK: 108877106680") forState:UIControlStateNormal];
    sender.backgroundColor = [UIColor colorWithRed:0.09 green:0.64 blue:0.29 alpha:1.0];
}

#pragma mark - Actions

- (void)showAlertTitle:(NSString *)title message:(NSString *)message {
    void (^presentBlock)(void) = ^{
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                    message:message
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Đóng" en:@"Close"] style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    };
    if (self.presentedViewController && [self.presentedViewController isKindOfClass:[UIAlertController class]]) {
        [self dismissViewControllerAnimated:NO completion:presentBlock];
    } else {
        presentBlock();
    }
}

- (void)chooseWallpaperFromPhotos {
    if (![UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypePhotoLibrary]) {
        [self showAlertTitle:[self locVi:@"Không thể mở Thư viện ảnh" en:@"Cannot open Photos"]
                     message:[self locVi:@"Thiết bị không hỗ trợ chọn ảnh từ Thư viện ảnh trong Cài đặt." en:@"Photo Library is unavailable."]];
        return;
    }
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.delegate = self;
    picker.allowsEditing = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (UIImage *)resizedWallpaperImage:(UIImage *)image maxDimension:(CGFloat)maxDim {
    if (!image) return nil;
    CGSize sz = image.size;
    if (sz.width <= 0 || sz.height <= 0) return image;
    CGFloat scale = MIN(1.0, maxDim / MAX(sz.width, sz.height));
    CGSize target = CGSizeMake(floor(sz.width * scale), floor(sz.height * scale));
    UIGraphicsBeginImageContextWithOptions(target, YES, 1.0);
    [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out ?: image;
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey, id> *)info {
    UIImage *chosen = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!chosen) return;
        UIImage *optimized = [self resizedWallpaperImage:chosen maxDimension:1280.0];
        NSData *jpg = UIImageJPEGRepresentation(optimized, 0.82);
        if (!jpg || jpg.length == 0) {
            [self showAlertTitle:[self locVi:@"Lỗi lưu ảnh nền" en:@"Wallpaper error"] message:[self locVi:@"Không thể nén ảnh đã chọn." en:@"Could not compress image."]];
            return;
        }
        NSString *dir = [kHBWallpaperFilePath stringByDeletingLastPathComponent];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        BOOL ok = [jpg writeToFile:kHBWallpaperFilePath atomically:YES];
        if (!ok) {
            [self showAlertTitle:[self locVi:@"Lỗi lưu ảnh nền" en:@"Wallpaper error"] message:[self locVi:@"Không có quyền ghi ảnh nền vào thư mục Preferences." en:@"Permission denied writing wallpaper."]];
            return;
        }
        NSMutableDictionary *dict = [self loadPrefsDictionary];
        dict[kHBPrefWallpaperEnabled] = @YES;
        [self savePrefsDictionary:dict];
        [self reloadSpecifiers];
        [self showAlertTitle:[self locVi:@"Đã đặt ảnh nền cá nhân" en:@"Wallpaper saved"]
                     message:[self locVi:@"Ảnh nền mới đã được lưu và tự động áp dụng ngay lên màn hình CarPlay!" en:@"New wallpaper applied to CarPlay."]];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)clearCustomWallpaper {
    [[NSFileManager defaultManager] removeItemAtPath:kHBWallpaperFilePath error:nil];
    NSMutableDictionary *dict = [self loadPrefsDictionary];
    dict[kHBPrefWallpaperEnabled] = @NO;
    [self savePrefsDictionary:dict];
    [self reloadSpecifiers];
    [self showAlertTitle:[self locVi:@"Đã xóa ảnh nền cá nhân" en:@"Wallpaper reset"]
                 message:[self locVi:@"Giao diện CarPlay đã quay về màu nền mặc định." en:@"Restored default background."]];
}

- (void)toggleCarPlayOverlay {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kHBToggleDashboardNotification,
        NULL,
        NULL,
        YES
    );
    [self showAlertTitle:@"HoBang" message:[self locVi:@"Đã gửi lệnh Bật / Ẩn giao diện HoBang lên màn hình CarPlay." en:@"Sent Show / Hide command to CarPlay."]];
}

- (id)createSettingsLocationManagerWithClass:(Class)clCls {
    if (!clCls) return nil;
    SEL authPathSel = NSSelectorFromString(@"authorizationStatusForBundlePath:");
    SEL authBidSel = NSSelectorFromString(@"authorizationStatusForBundleIdentifier:");
    SEL initPathDelQ = NSSelectorFromString(@"initWithEffectiveBundlePath:delegate:onQueue:");
    SEL initPathSel = NSSelectorFromString(@"initWithEffectiveBundlePath:");
    SEL initBidDelQ = NSSelectorFromString(@"initWithEffectiveBundleIdentifier:delegate:onQueue:");
    SEL initBidSel = NSSelectorFromString(@"initWithEffectiveBundleIdentifier:");

    NSArray<NSString *> *paths = @[
        @"/System/Library/LocationBundles/Traffic.bundle",
        @"/System/Library/LocationBundles/CompassCalibration.bundle",
        @"/System/Library/LocationBundles/MotionCalibration.bundle",
        @"/System/Library/LocationBundles/TimeZone.bundle",
        @"/System/Library/LocationBundles/Routine.bundle",
        @"/System/Library/LocationBundles/EmergencyCall.bundle"
    ];
    for (NSString *p in paths) {
        if (![[NSFileManager defaultManager] fileExistsAtPath:p]) continue;
        int st = [clCls respondsToSelector:authPathSel]
            ? ((int (*)(id, SEL, id))objc_msgSend)(clCls, authPathSel, p)
            : 0;
        if (st == 3) {
            id m = nil;
            if ([clCls instancesRespondToSelector:initPathDelQ]) {
                m = ((id (*)(id, SEL, id, id, dispatch_queue_t))objc_msgSend)([clCls alloc], initPathDelQ, p, self, dispatch_get_main_queue());
            } else if ([clCls instancesRespondToSelector:initPathSel]) {
                m = ((id (*)(id, SEL, id))objc_msgSend)([clCls alloc], initPathSel, p);
            }
            if (m) return m;
        }
    }

    for (NSString *bid in @[@"com.apple.weather", @"com.apple.Maps", @"com.google.Maps", @"vn.vietmap.live"]) {
        int st = [clCls respondsToSelector:authBidSel]
            ? ((int (*)(id, SEL, id))objc_msgSend)(clCls, authBidSel, bid)
            : 0;
        if (st >= 3) {
            id m = nil;
            if ([clCls instancesRespondToSelector:initBidDelQ]) {
                m = ((id (*)(id, SEL, id, id, dispatch_queue_t))objc_msgSend)([clCls alloc], initBidDelQ, bid, self, dispatch_get_main_queue());
            } else if ([clCls instancesRespondToSelector:initBidSel]) {
                m = ((id (*)(id, SEL, id))objc_msgSend)([clCls alloc], initBidSel, bid);
            }
            if (m) return m;
        }
    }

    return [[clCls alloc] init];
}

- (void)stopLocalPinLocationManager {
    if (self.pinLocationManager) {
        if ([self.pinLocationManager respondsToSelector:NSSelectorFromString(@"stopUpdatingLocation")]) {
            ((void (*)(id, SEL))objc_msgSend)(self.pinLocationManager, NSSelectorFromString(@"stopUpdatingLocation"));
        }
        if ([self.pinLocationManager respondsToSelector:NSSelectorFromString(@"setDelegate:")]) {
            ((void (*)(id, SEL, id))objc_msgSend)(self.pinLocationManager, NSSelectorFromString(@"setDelegate:"), nil);
        }
        self.pinLocationManager = nil;
    }
}

- (BOOL)consumeSpringBoardParkingResultIfReady {
    CFPreferencesAppSynchronize((__bridge CFStringRef)kHBPreferencesDomain);
    NSDictionary *dict = [self loadPrefsDictionary];
    double statusTime = [dict[kHBPrefParkStatusTime] doubleValue];
    if (statusTime < (self.pinRequestStartTime - 1.5)) return NO;

    NSString *status = [dict[kHBPrefParkStatus] isKindOfClass:[NSString class]] ? dict[kHBPrefParkStatus] : @"";
    double lat = [dict[kHBPrefParkLat] doubleValue];
    double lon = [dict[kHBPrefParkLon] doubleValue];

    self.waitingForParkingPin = NO;
    [self stopLocalPinLocationManager];

    if ([status isEqualToString:@"ok"] && (fabs(lat) > 0.0001 || fabs(lon) > 0.0001)) {
        [self showAlertTitle:[self locVi:@"Đã ghim vị trí đỗ xe" en:@"Parking Spot Pinned"]
                     message:[NSString stringWithFormat:[self locVi:@"Tọa độ: %.5f, %.5f" en:@"Coordinates: %.5f, %.5f"], lat, lon]];
    } else if ([status isEqualToString:@"disabled"]) {
        [self showAlertTitle:[self locVi:@"Dịch vụ vị trí đang tắt" en:@"Location Services Disabled"]
                     message:[self locVi:@"Hãy bật Cài đặt → Quyền riêng tư & Bảo mật → Dịch vụ vị trí, sau đó thử lại." en:@"Please enable Settings → Privacy & Security → Location Services and try again."]];
    } else if ([status isEqualToString:@"denied"]) {
        [self showAlertTitle:[self locVi:@"Chưa có quyền định vị" en:@"Location Permission Required"]
                     message:[self locVi:@"Hãy bật Dịch vụ vị trí → Dịch vụ hệ thống (Hiệu chỉnh la bàn / Định tuyến & Giao thông) hoặc cấp quyền Vị trí cho Bản đồ / Google Maps." en:@"Enable System Services (Compass Calibration / Routing & Traffic) or grant Location access to Maps / Google Maps."]];
    } else {
        [self showAlertTitle:[self locVi:@"Chưa bắt được tín hiệu GPS" en:@"No GPS Signal"]
                     message:[self locVi:@"Thiết bị chưa khóa được vệ tinh GPS (có thể đang trong nhà/hầm xe). Hãy thử lại ở nơi thoáng." en:@"Could not lock GPS signal (possibly indoors). Please try again outdoors."]];
    }
    return YES;
}

- (void)handleSpringBoardParkingPinDone {
    if (!self.waitingForParkingPin) return;
    [self consumeSpringBoardParkingResultIfReady];
}

- (void)startLocalPinFallbackWithClass:(Class)clCls {
    if (!self.waitingForParkingPin || !clCls) return;
    [self stopLocalPinLocationManager];
    id mgr = [self createSettingsLocationManagerWithClass:clCls];
    if (!mgr) return;
    if ([mgr respondsToSelector:NSSelectorFromString(@"setDelegate:")]) {
        ((void (*)(id, SEL, id))objc_msgSend)(mgr, NSSelectorFromString(@"setDelegate:"), self);
    }
    if ([mgr respondsToSelector:NSSelectorFromString(@"setDesiredAccuracy:")]) {
        ((void (*)(id, SEL, double))objc_msgSend)(mgr, NSSelectorFromString(@"setDesiredAccuracy:"), -1.0);
    }
    self.pinLocationManager = mgr;

    id existingLoc = [mgr respondsToSelector:NSSelectorFromString(@"location")]
        ? ((id (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"location"))
        : nil;
    if (existingLoc && [self saveCoordinateFromLocationObj:existingLoc]) {
        self.waitingForParkingPin = NO;
        [self stopLocalPinLocationManager];
        return;
    }

    if ([mgr respondsToSelector:NSSelectorFromString(@"startUpdatingLocation")]) {
        ((void (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"startUpdatingLocation"));
    } else if ([mgr respondsToSelector:NSSelectorFromString(@"requestLocation")]) {
        ((void (*)(id, SEL))objc_msgSend)(mgr, NSSelectorFromString(@"requestLocation"));
    }
}

- (void)pinCurrentParking {
    dlopen("/System/Library/Frameworks/CoreLocation.framework/CoreLocation", RTLD_LAZY);
    Class clCls = objc_getClass("CLLocationManager");
    if (!clCls) {
        [self showAlertTitle:[self locVi:@"Không thể truy cập GPS" en:@"GPS unavailable"]
                     message:[self locVi:@"Không tìm thấy dịch vụ CoreLocation." en:@"CoreLocation framework unavailable."]];
        return;
    }

    SEL enabledSel = NSSelectorFromString(@"locationServicesEnabled");
    if ([clCls respondsToSelector:enabledSel]) {
        BOOL enabled = ((BOOL (*)(id, SEL))objc_msgSend)(clCls, enabledSel);
        if (!enabled) {
            [self showAlertTitle:[self locVi:@"Dịch vụ vị trí đang tắt" en:@"Location Services Disabled"]
                         message:[self locVi:@"Hãy bật Cài đặt → Quyền riêng tư & Bảo mật → Dịch vụ vị trí, sau đó thử lại." en:@"Please enable Settings → Privacy & Security → Location Services and try again."]];
            return;
        }
    }

    if (!self.darwinPinObserverRegistered) {
        self.darwinPinObserverRegistered = YES;
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self,
            HBPinParkingDoneDarwinCallback,
            (__bridge CFStringRef)kHBPinParkingDoneNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately
        );
    }

    self.waitingForParkingPin = YES;
    self.pinRequestStartTime = [[NSDate date] timeIntervalSince1970];
    NSUInteger gen = ++self.pinRequestGen;

    // Gửi yêu cầu sang SpringBoard (có đủ quyền CoreLocation hệ thống) để lấy GPS chính xác và lưu tọa độ
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kHBPinParkingRequestNotification,
        NULL,
        NULL,
        YES
    );

    // Chỉ hiện thông báo đang định vị nếu sau 0.35s SpringBoard chưa trả kết quả ngay (tránh chớp/xung đột transition alert)
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || !weakSelf.waitingForParkingPin || weakSelf.pinRequestGen != gen) return;
        if ([weakSelf consumeSpringBoardParkingResultIfReady]) return;
        [weakSelf showAlertTitle:[weakSelf locVi:@"Đang định vị GPS..." en:@"Acquiring GPS..."]
                         message:[weakSelf locVi:@"Đang lấy tọa độ GPS hiện tại qua hệ thống, vui lòng chờ vài giây..." en:@"Fetching current GPS coordinates via system, please wait..."]];
    });

    // Fallback nếu người dùng chưa Respring sau khi cập nhật tweak hoặc SpringBoard chưa phản hồi trong 3.5 giây
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || !weakSelf.waitingForParkingPin || weakSelf.pinRequestGen != gen) return;
        if ([weakSelf consumeSpringBoardParkingResultIfReady]) return;
        [weakSelf startLocalPinFallbackWithClass:clCls];
    });

    // Timeout tổng 14 giây để không bị treo thông báo vô hạn
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(14.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || !weakSelf.waitingForParkingPin || weakSelf.pinRequestGen != gen) return;
        if ([weakSelf consumeSpringBoardParkingResultIfReady]) return;
        weakSelf.waitingForParkingPin = NO;
        [weakSelf stopLocalPinLocationManager];
        [weakSelf showAlertTitle:[weakSelf locVi:@"Chưa lấy được tọa độ GPS" en:@"Could Not Acquire GPS"]
                         message:[weakSelf locVi:@"Không nhận được tín hiệu GPS. Nếu vừa cập nhật HoBang, hãy bấm Respring rồi thử lại ở nơi thoáng." en:@"No GPS fix received. If you just updated HoBang, please Respring and try again outdoors."]];
    });
}

- (BOOL)saveCoordinateFromLocationObj:(id)loc {
    if (!loc) return NO;
    typedef struct { double latitude; double longitude; } HBPinCoord2D;
    SEL coordSel = NSSelectorFromString(@"coordinate");
    if (![loc respondsToSelector:coordSel]) return NO;
    HBPinCoord2D c = ((HBPinCoord2D (*)(id, SEL))objc_msgSend)(loc, coordSel);
    if (fabs(c.latitude) < 0.0001 && fabs(c.longitude) < 0.0001) return NO;

    NSMutableDictionary *dict = [self loadPrefsDictionary];
    dict[kHBPrefParkLat] = @(c.latitude);
    dict[kHBPrefParkLon] = @(c.longitude);
    dict[kHBPrefParkTime] = @([[NSDate date] timeIntervalSince1970]);
    dict[kHBPrefParkStatus] = @"ok";
    dict[kHBPrefParkStatusTime] = dict[kHBPrefParkTime];
    [self savePrefsDictionary:dict];
    [self showAlertTitle:[self locVi:@"Đã ghim vị trí đỗ xe" en:@"Parking Spot Pinned"]
                 message:[NSString stringWithFormat:[self locVi:@"Tọa độ: %.5f, %.5f" en:@"Coordinates: %.5f, %.5f"], c.latitude, c.longitude]];
    return YES;
}

- (void)locationManager:(id)manager didUpdateLocations:(NSArray *)locations {
    if (!self.waitingForParkingPin) return;
    id loc = locations.lastObject;
    if ([self saveCoordinateFromLocationObj:loc]) {
        self.waitingForParkingPin = NO;
        [self stopLocalPinLocationManager];
    }
}

- (void)locationManager:(id)manager didFailWithError:(NSError *)error {
    // Đợi SpringBoard phản hồi hoặc timeout 14 giây sẽ báo trạng thái chính xác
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

- (void)openSavedParking {
    NSDictionary *dict = [self loadPrefsDictionary];
    double lat = [dict[kHBPrefParkLat] doubleValue];
    double lon = [dict[kHBPrefParkLon] doubleValue];
    double ts = [dict[kHBPrefParkTime] doubleValue];

    if (fabs(lat) < 0.0001 && fabs(lon) < 0.0001) {
        [self showAlertTitle:[self locVi:@"Chưa có vị trí đỗ xe" en:@"No Parking Spot Saved"]
                     message:[self locVi:@"Hãy bấm 'Ghim vị trí đỗ xe hiện tại' hoặc HoBang sẽ tự lưu khi ngắt CarPlay." en:@"Tap 'Pin current parking location' or HoBang will auto-save on disconnect."]];
        return;
    }

    NSString *timeStr = @"--";
    if (ts > 1000.0) {
        NSDateFormatter *df = [[NSDateFormatter alloc] init];
        df.dateFormat = @"HH:mm dd/MM/yyyy";
        timeStr = [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:ts]];
    }

    NSURL *appleURL = [NSURL URLWithString:[NSString stringWithFormat:@"http://maps.apple.com/?daddr=%.6f,%.6f&dirflg=w", lat, lon]];
    NSURL *googleURL = [NSURL URLWithString:[NSString stringWithFormat:@"comgooglemaps://?daddr=%.6f,%.6f&directionsmode=walking", lat, lon]];

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[self locVi:@"Vị trí đỗ xe gần nhất" en:@"Last Parked Location"]
                                                                message:[NSString stringWithFormat:[self locVi:@"Tọa độ: %.5f, %.5f\nThời gian: %@" en:@"Coordinates: %.5f, %.5f\nTime: %@"], lat, lon, timeStr]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Mở Apple Maps" en:@"Open Apple Maps"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [[UIApplication sharedApplication] openURL:appleURL options:@{} completionHandler:nil];
    }]];
    if (googleURL && [self isGoogleMapsInstalled]) {
        [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Mở Google Maps" en:@"Open Google Maps"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [[UIApplication sharedApplication] openURL:googleURL options:@{} completionHandler:^(BOOL success) {
                if (!success && appleURL) {
                    [[UIApplication sharedApplication] openURL:appleURL options:@{} completionHandler:nil];
                }
            }];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Hủy" en:@"Cancel"] style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)exportConfigJSON {
    NSDictionary *dict = [self loadPrefsDictionary];
    NSError *err = nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:NSJSONWritingPrettyPrinted error:&err];
    if (!data || err) {
        [self showAlertTitle:[self locVi:@"Lỗi sao lưu" en:@"Export Error"] message:[self locVi:@"Không thể xuất cấu hình hiện tại." en:@"Could not export configuration."]];
        return;
    }
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [UIPasteboard generalPasteboard].string = json;
    [self showAlertTitle:[self locVi:@"Đã sao chép JSON" en:@"Copied JSON"]
                 message:[self locVi:@"Toàn bộ cấu hình HoBang đã được copy vào bộ nhớ tạm." en:@"All HoBang settings copied to clipboard."]];
}

- (void)importConfigJSON {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[self locVi:@"Khôi phục cấu hình JSON" en:@"Restore JSON Config"]
                                                                message:[self locVi:@"Dán chuỗi JSON đã sao lưu vào ô bên dưới (hoặc để trống để lấy từ bộ nhớ tạm):" en:@"Paste backup JSON below (or leave empty to use clipboard):"]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"{ \"enabled\": true, ... }";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Khôi phục" en:@"Restore"] style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *input = ac.textFields.firstObject.text;
        if (input.length == 0) {
            input = [UIPasteboard generalPasteboard].string ?: @"";
        }
        NSData *data = [input dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![parsed isKindOfClass:[NSDictionary class]]) {
            [self showAlertTitle:[self locVi:@"JSON không hợp lệ" en:@"Invalid JSON"] message:[self locVi:@"Vui lòng kiểm tra lại chuỗi JSON sao lưu." en:@"Please check your JSON backup string."]];
            return;
        }
        BOOL ok = [self savePrefsDictionary:(NSDictionary *)parsed];
        [self reloadSpecifiers];
        if (ok) {
            [self showAlertTitle:[self locVi:@"Khôi phục thành công" en:@"Restored"] message:[self locVi:@"Cấu hình HoBang đã được áp dụng." en:@"HoBang configuration applied."]];
        } else {
            [self showAlertTitle:[self locVi:@"Lỗi khôi phục" en:@"Restore Error"] message:[self locVi:@"Không thể ghi cấu hình JSON vào bộ nhớ Preferences." en:@"Could not write JSON settings to Preferences."]];
        }
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Hủy" en:@"Cancel"] style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)respringDevice {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:[self locVi:@"Khởi động lại SpringBoard?" en:@"Restart SpringBoard?"]
                                                                message:[self locVi:@"Màn hình sẽ tải lại trong vài giây để áp dụng danh sách ứng dụng CarPlay mới." en:@"Screen will reload briefly to apply CarPlay changes."]
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Respring ngay" en:@"Respring Now"] style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray<NSString *> *sbreloadCandidates = @[
            @"/var/jb/usr/bin/sbreload",
            @"/var/jb/basebin/sbreload",
            @"/usr/bin/sbreload"
        ];
        for (NSString *path in sbreloadCandidates) {
            if ([fm isExecutableFileAtPath:path]) {
                pid_t pid;
                const char *args[] = { path.UTF8String, NULL };
                if (posix_spawn(&pid, args[0], NULL, NULL, (char *const *)args, environ) == 0) {
                    return;
                }
            }
        }
        NSArray<NSString *> *killallCandidates = @[
            @"/var/jb/usr/bin/killall",
            @"/usr/bin/killall"
        ];
        for (NSString *path in killallCandidates) {
            if ([fm isExecutableFileAtPath:path]) {
                pid_t pid;
                const char *args[] = { path.UTF8String, "-9", "SpringBoard", NULL };
                if (posix_spawn(&pid, args[0], NULL, NULL, (char *const *)args, environ) == 0) {
                    return;
                }
            }
        }
        [self showAlertTitle:[self locVi:@"Không thể tự Respring" en:@"Cannot auto-respring"]
                     message:[self locVi:@"Vui lòng mở ứng dụng Dopamine hoặc Sileo và bấm Respring thủ công." en:@"Please open Dopamine or Sileo and tap Respring manually."]];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:[self locVi:@"Hủy" en:@"Cancel"] style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end
