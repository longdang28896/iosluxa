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
@property (nonatomic, assign) BOOL didCheckFirstTimeIntro;
@property (nonatomic, assign) BOOL hasAppearedOnce;
@property (nonatomic, strong, nullable) UILabel *headerSubLabel;
@property (nonatomic, strong, nullable) UIButton *headerAboutBtn;
@end

@implementation HBRootListController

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
            @"LuxACarPlay • Louhoang288": @"LuxACarPlay • Louhoang288",
            @"Bản cá nhân hóa cho VinFast Lux A2.0 (Tác giả: Louhoang288). Ưu tiên 3 ô & Hình trong Hình (PiP), giao diện sạch sẽ không icon thừa.": @"Personalized for VinFast Lux A2.0 by Louhoang288. Prioritizes 3-pane & PiP with clean minimal UI.",
            @"Bật LuxACarPlay trên xe": @"Enable LuxACarPlay",
            @"Tự mở khi cắm cáp / CarPlay không dây": @"Auto-launch when CarPlay connects",
            @"Vuốt từ phải sang trái để mở tất cả ứng dụng": @"Swipe right-to-left to open All Apps drawer",
            @"Ngôn ngữ / Language": @"Language / Ngôn ngữ",
            @"Ứng dụng iPhone trên CarPlay": @"iPhone Apps on CarPlay",
            @"Chọn ứng dụng bạn muốn đưa lên màn hình Lux A2.0 (Vietmap, Google Maps, YouTube, Zalo, Spotify...).": @"Choose apps to display on Lux A2.0 (Vietmap, Maps, YouTube, Zalo, Spotify...).",
            @"Chọn ứng dụng hiển thị trên CarPlay": @"Select CarPlay apps",
            @"Mở khóa tất cả ứng dụng iPhone": @"Unlock all iPhone apps",
            @"Bố cục 3 ô, PiP & Giao diện": @"3-Pane, PiP & Appearance",
            @"Ưu tiên dạng 3 ô (1 Chính + 2 Phụ) và Hình trong Hình (PiP).": @"Prioritizes 3-pane (1 Main + 2 Side) and Picture-in-Picture.",
            @"Kiểu chia ưu tiên": @"Preferred split layout",
            @"Giao diện Sáng / Tối": @"Light / Dark theme",
            @"Độ bo góc thẻ chia màn": @"Card corner radius",
            @"Giữ bố cục gốc iPhone (co giãn khít 100% ô)": @"Keep native iPhone layout (stretch 100% to fill)",
            @"Hiện thanh tiêu đề ô (trong suốt)": @"Show pane title bar (transparent)",
            @"Tự mờ tiêu đề ô sau 4 giây (chạm để hiện lại)": @"Auto-fade pane headers after 4s",
            @"Vị trí thanh Dock": @"Dock position",
            @"Hiện 3 ứng dụng trên Dock": @"Show 3 apps on Dock",
            @"Thu nhỏ màn hình (tránh nút điều hòa / nút xe)": @"Shrink screen (avoid car AC / OEM buttons)",
            @"Tùy chỉnh kích thước màn hình thu nhỏ": @"Customize shrink screen margins",
            @"Thao tác nhanh": @"Quick Actions",
            @"Bật / Ẩn LuxACarPlay ngay": @"Show / Hide LuxACarPlay now",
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
    if ([key isEqualToString:kHBPrefLayoutMode]) {
        vals = @[@4, @3, @6, @2, @0];
        td = @{
            @4: @"1 Main Top + 2 Bottom (LuxA Default)",
            @3: @"1 Main Left + 2 Right (3 Panes)",
            @6: @"Picture in Picture (PiP 16:9)",
            @2: @"Split Top / Bottom (2 Panes)",
            @0: @"Full Screen (1 Pane)"
        };
    } else if ([key isEqualToString:kHBPrefThemeMode]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Auto (06:00 Light / 18:00 Dark)", @1: @"Always Dark", @2: @"Always Light" };
    } else if ([key isEqualToString:kHBPrefDockPosition]) {
        vals = @[@0, @1, @2];
        td = @{ @0: @"Left Edge", @1: @"Bottom Edge (LuxA Default)", @2: @"Right Edge" };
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
    self.title = @"LuxACarPlay";

    // Biểu tượng Logo Cài đặt riêng của Louhoang288 ở góc phải
    NSData *navIconData = [NSData dataWithBytesNoCopy:(void *)kHBSettingsIconPNGBytes length:kHBSettingsIconPNGSize freeWhenDone:NO];
    UIImage *navImg = [[UIImage imageWithData:navIconData] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    UIButton *cornerAboutBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    cornerAboutBtn.frame = CGRectMake(0, 0, 32, 32);
    if (navImg) {
        [cornerAboutBtn setImage:navImg forState:UIControlStateNormal];
        cornerAboutBtn.imageView.contentMode = UIViewContentModeScaleAspectFit;
        cornerAboutBtn.imageEdgeInsets = UIEdgeInsetsMake(1, 1, 1, 1);
    } else {
        [cornerAboutBtn setTitle:@"ⓘ" forState:UIControlStateNormal];
    }
    cornerAboutBtn.backgroundColor = [UIColor colorWithRed:0.04 green:0.07 blue:0.15 alpha:0.92];
    cornerAboutBtn.layer.cornerRadius = 9.0;
    cornerAboutBtn.layer.borderWidth = 0.8;
    cornerAboutBtn.layer.borderColor = [UIColor colorWithRed:0.35 green:0.78 blue:1.00 alpha:0.70].CGColor;
    cornerAboutBtn.clipsToBounds = YES;
    [cornerAboutBtn addTarget:self action:@selector(showAboutIntroModal) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:cornerAboutBtn];

    // Header banner cá nhân hóa của Louhoang288
    NSUInteger ramMB = (NSUInteger)([NSProcessInfo processInfo].physicalMemory / (1024ULL * 1024ULL));

    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 112)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.backgroundColor = [UIColor clearColor];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithRed:0.04 green:0.07 blue:0.15 alpha:1.0];
    card.layer.cornerRadius = 16.0;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithRed:0.32 green:0.74 blue:1.00 alpha:0.45].CGColor;
    card.clipsToBounds = YES;
    [header addSubview:card];

    UIView *iconTile = [[UIView alloc] init];
    iconTile.translatesAutoresizingMaskIntoConstraints = NO;
    iconTile.backgroundColor = [UIColor colorWithRed:0.03 green:0.05 blue:0.11 alpha:1.0];
    iconTile.layer.cornerRadius = 15.0;
    iconTile.layer.borderWidth = 1.0;
    iconTile.layer.borderColor = [UIColor colorWithRed:0.40 green:0.78 blue:1.00 alpha:0.65].CGColor;
    iconTile.clipsToBounds = YES;
    [card addSubview:iconTile];

    NSData *iconData = [NSData dataWithBytesNoCopy:(void *)kHBSettingsIconPNGBytes length:kHBSettingsIconPNGSize freeWhenDone:NO];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage imageWithData:iconData]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconTile addSubview:iconView];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"LuxACarPlay";
    titleLbl.textColor = [UIColor whiteColor];
    titleLbl.font = [UIFont systemFontOfSize:22 weight:UIFontWeightHeavy];
    [card addSubview:titleLbl];

    UIButton *aboutPill = [UIButton buttonWithType:UIButtonTypeSystem];
    aboutPill.translatesAutoresizingMaskIntoConstraints = NO;
    [aboutPill setTitle:[self locVi:@"ⓘ Louhoang288" en:@"ⓘ Louhoang288"] forState:UIControlStateNormal];
    [aboutPill setTitleColor:[UIColor colorWithRed:0.68 green:0.90 blue:1.00 alpha:1.0] forState:UIControlStateNormal];
    aboutPill.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    aboutPill.backgroundColor = [UIColor colorWithRed:0.22 green:0.62 blue:1.00 alpha:0.20];
    aboutPill.layer.cornerRadius = 11.0;
    aboutPill.layer.borderWidth = 0.8;
    aboutPill.layer.borderColor = [UIColor colorWithRed:0.35 green:0.78 blue:1.00 alpha:0.55].CGColor;
    aboutPill.contentEdgeInsets = UIEdgeInsetsMake(3, 8, 3, 8);
    [aboutPill addTarget:self action:@selector(showAboutIntroModal) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:aboutPill];
    self.headerAboutBtn = aboutPill;

    UILabel *subLbl = [[UILabel alloc] init];
    subLbl.translatesAutoresizingMaskIntoConstraints = NO;
    subLbl.text = [NSString stringWithFormat:@"by Louhoang288 • VinFast Lux A2.0 • %lu MB", (unsigned long)ramMB];
    subLbl.textColor = [UIColor colorWithRed:0.55 green:0.82 blue:1.00 alpha:1.0];
    subLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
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
        [self.headerAboutBtn setTitle:@"ⓘ Louhoang288" forState:UIControlStateNormal];
        [self reloadSpecifiers];
    }
}

#pragma mark - Personal Louhoang288 Info Modal

- (void)showAboutIntroModal {
    BOOL en = [self isEnglishMode];
    NSString *title = en ? @"LuxACarPlay • Louhoang288" : @"Thông tin LuxACarPlay";
    NSString *body = en
        ? @"Author: Louhoang288\n"
          @"Car Target: VinFast Lux A2.0 (10.4\" Portrait 768×786)\n"
          @"Repository: github.com/longdang28896/iosluxa\n\n"
          @"Personalized Features:\n"
          @"• Prioritizes 3-Pane Split Layouts (1 Main Top + 2 Bottom, 1 Main Left + 2 Right) and Picture-in-Picture (PiP).\n"
          @"• Freely drag split dividers & corner-snap PiP with S/M/L presets.\n"
          @"• Frosted Media Glass Widget & VinFast Midnight Cobalt backdrop.\n"
          @"• Minimalist CarPlay Dock with glowing active app dots & auto-fade clean pane headers.\n\n"
          @"Personalized Edition for Louhoang288 — Drive Safe!"
        : @"Tác giả: Louhoang288\n"
          @"Dòng xe: VinFast Lux A2.0 (Màn zin 10.4\" Full Dọc 768×786)\n"
          @"Kho mã nguồn: github.com/longdang28896/iosluxa\n\n"
          @"Tính năng phiên bản cá nhân hóa:\n"
          @"• Ưu tiên bố cục 3 ô (1 Chính Trên + 2 Phụ Dưới, 1 Chính Trái + 2 Phụ Phải) và Hình trong Hình (PiP).\n"
          @"• Kéo thả vách ngăn tự do, kéo góc PiP linh hoạt S / M / L.\n"
          @"• Thẻ Nhạc Kính Mờ + Nền VinFast Midnight Cobalt đồng bộ dải LED xe.\n"
          @"• Dock CarPlay tối giản, chấm phát sáng app đang mở & tự mờ tiêu đề giữ mặt app sạch sẽ.\n\n"
          @"Bản tinh gọn dành riêng cho Louhoang288 — Chúc bạn vạn dặm bình an!";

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

    NSData *logoData = [NSData dataWithBytesNoCopy:(void *)kHBIconPNGBytes length:kHBIconPNGSize freeWhenDone:NO];
    UIImage *logoImg = [UIImage imageWithData:logoData];
    if (logoImg) {
        UIImageView *iv = [[UIImageView alloc] initWithImage:logoImg];
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [stack addArrangedSubview:iv];
        [NSLayoutConstraint activateConstraints:@[
            [iv.widthAnchor constraintEqualToConstant:92.0],
            [iv.heightAnchor constraintEqualToConstant:92.0]
        ]];
    }

    UILabel *greetingLbl = [[UILabel alloc] init];
    greetingLbl.translatesAutoresizingMaskIntoConstraints = NO;
    greetingLbl.text = en ? @"Hello Louhoang288!" : @"Xin chào Louhoang288!";
    greetingLbl.textAlignment = NSTextAlignmentCenter;
    greetingLbl.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightBold];
    greetingLbl.textColor = [UIColor colorWithRed:0.15 green:0.55 blue:0.98 alpha:1.0];
    [stack addArrangedSubview:greetingLbl];

    UILabel *bodyLbl = [[UILabel alloc] init];
    bodyLbl.translatesAutoresizingMaskIntoConstraints = NO;
    bodyLbl.text = body;
    bodyLbl.numberOfLines = 0;
    bodyLbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightRegular];
    bodyLbl.textColor = [UIColor labelColor];
    [stack addArrangedSubview:bodyLbl];

    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor],

        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:18.0],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-18.0],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:20.0],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-24.0],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-36.0],

        [greetingLbl.widthAnchor constraintEqualToAnchor:stack.widthAnchor],
        [bodyLbl.widthAnchor constraintEqualToAnchor:stack.widthAnchor]
    ]];

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)dismissAboutIntroModal {
    [self dismissViewControllerAnimated:YES completion:nil];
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

- (void)toggleCarPlayOverlay {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)kHBToggleDashboardNotification,
        NULL,
        NULL,
        YES
    );
    [self showAlertTitle:@"LuxACarPlay" message:[self locVi:@"Đã gửi lệnh Bật / Ẩn giao diện LuxACarPlay lên màn hình CarPlay." en:@"Sent Show / Hide command to CarPlay."]];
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
