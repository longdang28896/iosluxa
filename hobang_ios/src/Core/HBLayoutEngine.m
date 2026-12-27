#import "HBLayoutEngine.h"
#import "HBPreferences.h"

@implementation HBLayoutResult
@end

@implementation HBLayoutEngine

+ (NSInteger)paneCountForLayout:(HBLayoutMode)mode {
    switch (mode) {
        case HBLayoutModeSingleFull:       return 1;
        case HBLayoutModeSplitHorizontal:  return 2;
        case HBLayoutModeSplitTopBottom:   return 2;
        case HBLayoutModeTripleLeftMain:   return 3;
        case HBLayoutModeTripleTopMain:    return 3;
        case HBLayoutModeQuadGrid:         return 4;
        case HBLayoutModePictureInPicture: return 2;
        case HBLayoutModeTripleColumns:    return 3;
        case HBLayoutModeTripleRightMain:  return 3;
        case HBLayoutModeTripleBottomMain: return 3;
    }
    return 2;
}

+ (NSString *)displayNameForLayout:(HBLayoutMode)mode {
    switch (mode) {
        case HBLayoutModeSingleFull:       return HBStr(@"Toàn màn hình (1 App)", @"Full Screen (1 App)");
        case HBLayoutModeSplitHorizontal:  return HBStr(@"Chia đôi (Ngang)", @"Split Left / Right");
        case HBLayoutModeSplitTopBottom:   return HBStr(@"Chia trên/dưới (Dọc)", @"Split Top / Bottom");
        case HBLayoutModeTripleLeftMain:   return HBStr(@"3 App (1 Trái + 2 Phải)", @"3 Apps (1 Left + 2 Right)");
        case HBLayoutModeTripleTopMain:    return HBStr(@"3 App (1 Trên + 2 Dưới)", @"3 Apps (1 Top + 2 Bottom)");
        case HBLayoutModeQuadGrid:         return HBStr(@"Chia 4 ô (2x2)", @"Quad Grid (2x2)");
        case HBLayoutModePictureInPicture: return HBStr(@"Hình trong Hình (PiP)", @"Picture in Picture (PiP)");
        case HBLayoutModeTripleColumns:    return HBStr(@"3 Cột ngang (Màn rộng)", @"3 Columns (Widescreen)");
        case HBLayoutModeTripleRightMain:  return HBStr(@"3 App (2 Trái + 1 Phải)", @"3 Apps (2 Left + 1 Right)");
        case HBLayoutModeTripleBottomMain: return HBStr(@"3 App (2 Trên + 1 Dưới)", @"3 Apps (2 Top + 1 Bottom)");
    }
    return HBStr(@"Chia đôi (Ngang)", @"Split Left / Right");
}

+ (NSString *)shortIconLabelForLayout:(HBLayoutMode)mode {
    switch (mode) {
        case HBLayoutModeSingleFull:       return @"[1]";
        case HBLayoutModeSplitHorizontal:  return @"[1|2]";
        case HBLayoutModeSplitTopBottom:   return @"[1/2]";
        case HBLayoutModeTripleLeftMain:   return @"[1|2:3]";
        case HBLayoutModeTripleTopMain:    return @"[1/2|3]";
        case HBLayoutModeQuadGrid:         return @"[2x2]";
        case HBLayoutModePictureInPicture: return @"[1+PiP]";
        case HBLayoutModeTripleColumns:    return @"[1|2|3]";
        case HBLayoutModeTripleRightMain:  return @"[1:2|3]";
        case HBLayoutModeTripleBottomMain: return @"[1|2/3]";
    }
    return @"[1|2]";
}

+ (CGFloat)defaultPrimaryRatioForLayout:(HBLayoutMode)mode {
    switch (mode) {
        case HBLayoutModeTripleLeftMain:   return 0.60;
        case HBLayoutModeTripleTopMain:    return 0.55;
        case HBLayoutModePictureInPicture: return 0.36;
        case HBLayoutModeTripleColumns:    return 0.34;
        case HBLayoutModeTripleRightMain:  return 0.40;
        case HBLayoutModeTripleBottomMain: return 0.42;
        default:                           return 0.50;
    }
}

+ (HBLayoutResult *)computeLayout:(HBLayoutMode)mode
                    contentBounds:(CGRect)bounds
                     primaryRatio:(CGFloat)primaryRatio
                   secondaryRatio:(CGFloat)secondaryRatio
                          spacing:(CGFloat)gap {
    HBLayoutResult *result = [[HBLayoutResult alloc] init];
    CGFloat x = bounds.origin.x;
    CGFloat y = bounds.origin.y;
    CGFloat w = MAX(1.0, bounds.size.width);
    CGFloat h = MAX(1.0, bounds.size.height);

    CGFloat pRatio = MIN(0.80, MAX(0.20, primaryRatio));
    CGFloat sRatio = MIN(0.80, MAX(0.20, secondaryRatio));

    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    result.hasPrimaryDivider = NO;
    result.primaryDividerFrame = CGRectZero;
    result.primaryDividerIsVertical = YES;
    result.hasSecondaryDivider = NO;
    result.secondaryDividerFrame = CGRectZero;
    result.secondaryDividerIsVertical = NO;

    CGFloat hitThick = MAX(14.0, gap + 14.0);

    switch (mode) {
        case HBLayoutModeSingleFull:
            [frames addObject:[NSValue valueWithCGRect:bounds]];
            break;

        case HBLayoutModeSplitHorizontal: {
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat leftW = floor(usableW * pRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, leftW, h)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y, usableW - leftW, h)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = YES;
            result.primaryDividerFrame = CGRectMake(x + leftW + gap * 0.5 - hitThick * 0.5, y, hitThick, h);
            break;
        }

        case HBLayoutModeSplitTopBottom: {
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat topH = floor(usableH * pRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, w, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y + topH + gap, w, usableH - topH)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = NO;
            result.primaryDividerFrame = CGRectMake(x, y + topH + gap * 0.5 - hitThick * 0.5, w, hitThick);
            break;
        }

        case HBLayoutModeTripleLeftMain: {
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat leftW = floor(usableW * pRatio);
            CGFloat rightW = usableW - leftW;
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat rightTopH = floor(usableH * sRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, leftW, h)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y, rightW, rightTopH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y + rightTopH + gap, rightW, usableH - rightTopH)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = YES;
            result.primaryDividerFrame = CGRectMake(x + leftW + gap * 0.5 - hitThick * 0.5, y, hitThick, h);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = NO;
            result.secondaryDividerFrame = CGRectMake(x + leftW + gap, y + rightTopH + gap * 0.5 - hitThick * 0.5, rightW, hitThick);
            break;
        }

        case HBLayoutModeTripleTopMain: {
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat topH = floor(usableH * pRatio);
            CGFloat botH = usableH - topH;
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat leftW = floor(usableW * sRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, w, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y + topH + gap, leftW, botH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y + topH + gap, usableW - leftW, botH)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = NO;
            result.primaryDividerFrame = CGRectMake(x, y + topH + gap * 0.5 - hitThick * 0.5, w, hitThick);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = YES;
            result.secondaryDividerFrame = CGRectMake(x + leftW + gap * 0.5 - hitThick * 0.5, y + topH + gap, hitThick, botH);
            break;
        }

        case HBLayoutModeQuadGrid: {
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat leftW = floor(usableW * pRatio);
            CGFloat rightW = usableW - leftW;
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat topH = floor(usableH * sRatio);
            CGFloat botH = usableH - topH;
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, leftW, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y, rightW, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y + topH + gap, leftW, botH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y + topH + gap, rightW, botH)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = YES;
            result.primaryDividerFrame = CGRectMake(x + leftW + gap * 0.5 - hitThick * 0.5, y, hitThick, h);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = NO;
            result.secondaryDividerFrame = CGRectMake(x, y + topH + gap * 0.5 - hitThick * 0.5, w, hitThick);
            break;
        }

        case HBLayoutModePictureInPicture: {
            CGFloat pipW = floor(MIN(w * 0.46, MAX(180.0, w * 0.36)));
            CGFloat pipH = floor(MIN(h * 0.56, MAX(124.0, h * 0.46)));
            CGFloat inset = 10.0;
            CGRect pipRect = CGRectMake(x + w - pipW - inset, y + h - pipH - inset, pipW, pipH);
            [frames addObject:[NSValue valueWithCGRect:bounds]];
            [frames addObject:[NSValue valueWithCGRect:pipRect]];
            break;
        }

        case HBLayoutModeTripleColumns: {
            // 3 cột dọc đứng cạnh nhau song song — cả 2 vách ngăn đều kéo chỉnh kích thước tự do!
            CGFloat usableW = MAX(3.0, w - gap * 2.0);
            CGFloat col1W = floor(usableW * MIN(0.68, MAX(0.18, pRatio)));
            CGFloat remW = MAX(2.0, usableW - col1W);
            CGFloat col2W = floor(remW * MIN(0.80, MAX(0.20, sRatio)));
            CGFloat col3W = MAX(1.0, remW - col2W);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, col1W, h)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + col1W + gap, y, col2W, h)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + col1W + gap + col2W + gap, y, col3W, h)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = YES;
            result.primaryDividerFrame = CGRectMake(x + col1W + gap * 0.5 - hitThick * 0.5, y, hitThick, h);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = YES;
            result.secondaryDividerFrame = CGRectMake(x + col1W + gap + col2W + gap * 0.5 - hitThick * 0.5, y, hitThick, h);
            break;
        }

        case HBLayoutModeTripleRightMain: {
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat leftW = floor(usableW * pRatio);
            CGFloat rightW = usableW - leftW;
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat leftTopH = floor(usableH * sRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, leftW, leftTopH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y + leftTopH + gap, leftW, usableH - leftTopH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + leftW + gap, y, rightW, h)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = YES;
            result.primaryDividerFrame = CGRectMake(x + leftW + gap * 0.5 - hitThick * 0.5, y, hitThick, h);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = NO;
            result.secondaryDividerFrame = CGRectMake(x, y + leftTopH + gap * 0.5 - hitThick * 0.5, leftW, hitThick);
            break;
        }

        case HBLayoutModeTripleBottomMain: {
            CGFloat usableH = MAX(1.0, h - gap);
            CGFloat topH = floor(usableH * pRatio);
            CGFloat botH = usableH - topH;
            CGFloat usableW = MAX(1.0, w - gap);
            CGFloat topLeftW = floor(usableW * sRatio);
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y, topLeftW, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x + topLeftW + gap, y, usableW - topLeftW, topH)]];
            [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, y + topH + gap, w, botH)]];
            result.hasPrimaryDivider = YES;
            result.primaryDividerIsVertical = NO;
            result.primaryDividerFrame = CGRectMake(x, y + topH + gap * 0.5 - hitThick * 0.5, w, hitThick);

            result.hasSecondaryDivider = YES;
            result.secondaryDividerIsVertical = YES;
            result.secondaryDividerFrame = CGRectMake(x + topLeftW + gap * 0.5 - hitThick * 0.5, y, hitThick, topH);
            break;
        }
    }

    result.paneFrames = [frames copy];
    return result;
}

@end
