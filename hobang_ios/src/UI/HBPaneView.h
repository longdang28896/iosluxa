#import <UIKit/UIKit.h>
#import "HBTypes.h"
#import "Core/HBPreferences.h"
#import "Core/HBDriverAssist.h"

NS_ASSUME_NONNULL_BEGIN

@class HBPaneView;

@protocol HBPaneViewDelegate <NSObject>
- (void)paneViewDidRequestAppPicker:(HBPaneView *)paneView;
- (void)paneViewDidRequestCloseApp:(HBPaneView *)paneView;
- (void)paneViewDidRequestFullscreenToggle:(HBPaneView *)paneView;
- (void)paneViewDidRequestCycleScale:(HBPaneView *)paneView;
@optional
- (void)paneViewDidRequestSwapWithMain:(HBPaneView *)paneView;
- (void)paneView:(HBPaneView *)paneView didTriggerMediaCommand:(HBMediaCommand)command;
@end

@interface HBPaneView : UIView

@property (nonatomic, assign, readonly) NSInteger paneIndex;
@property (nonatomic, weak, nullable) id<HBPaneViewDelegate> delegate;
@property (nonatomic, copy, nullable) NSString *currentBundleID;
@property (nonatomic, strong, readonly) UIView *sceneContainerView;
@property (nonatomic, assign) BOOL headerVisible;
@property (nonatomic, assign) BOOL locked;
@property (nonatomic, assign) BOOL canSwapToMain;
@property (nonatomic, assign) BOOL isExpandedFullscreen;
@property (nonatomic, assign) BOOL fullScreenSplit;
@property (nonatomic, assign) BOOL isPip;
@property (nonatomic, assign) BOOL lowRAMMode;
@property (nonatomic, assign) BOOL autoFadeHeaders;
@property (nonatomic, assign) CGFloat customCornerRadius;

- (instancetype)initWithPaneIndex:(NSInteger)paneIndex;
- (void)applyPalette:(HBThemePalette *)palette;
- (void)bumpHeaderActivity;
- (void)setAssignedBundleID:(nullable NSString *)bundleID displayName:(nullable NSString *)displayName;
- (void)setScalePercent:(NSInteger)percent;
- (void)setLoading:(BOOL)loading;
- (void)setStatusMessage:(nullable NSString *)message;
- (void)updateMediaWidgetMetadata:(nullable NSDictionary *)metadata;
- (void)setClockPaused:(BOOL)paused;
- (CGRect)sceneHostingFrame;

@end

NS_ASSUME_NONNULL_END
