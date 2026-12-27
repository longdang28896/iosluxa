#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, HBMediaCommand) {
    HBMediaCommandTogglePlayPause = 2,
    HBMediaCommandNextTrack = 4,
    HBMediaCommandPreviousTrack = 5
};

@interface HBDriverAssist : NSObject

+ (instancetype)sharedInstance;

@property (nonatomic, assign, readonly) BOOL hasLocationFix;
@property (nonatomic, assign, readonly) double lastLatitude;
@property (nonatomic, assign, readonly) double lastLongitude;
@property (nonatomic, assign, readonly) double lastHorizontalAccuracy;
@property (nonatomic, copy, readonly, nullable) NSString *activeLocationSourceLabel;

// MediaRemote (Prev / Play-Pause / Next + Now Playing title/artist/metadata)
- (void)sendMediaCommand:(HBMediaCommand)command;
- (void)fetchNowPlayingTitle:(void (^)(NSString * _Nullable displayText))completion;
- (void)fetchNowPlayingMetadata:(void (^)(NSDictionary * _Nullable metadata))completion;

// Siri / Voice Assistant 1-tap
- (void)activateVoiceAssistant;

// Brightness & System Volume (for blind edge gestures)
- (void)setScreenBrightness:(CGFloat)brightness;
- (CGFloat)currentScreenBrightness;
- (void)setSystemVolume:(float)volume;
- (float)currentSystemVolume;

// GPS Speed (km/h) & Auto Parking Pin
- (void)startSpeedMonitoringWithUpdate:(void (^)(NSInteger speedKmh))onSpeedUpdate;
- (void)stopSpeedMonitoring;
- (void)stopSpeedMonitoringWithAutoParkingPin:(BOOL)shouldPin;
- (BOOL)fetchCurrentCoordinatesLat:(double *)outLat lon:(double *)outLon;
- (void)requestOneShotParkingPinWithCompletion:(void (^ _Nullable)(BOOL success, double lat, double lon, NSString * _Nullable errorCode))completion;
- (void)openParkingDirectionsForLat:(double)lat lon:(double)lon;

// Watchdog RAM & Deep Sleep
- (NSUInteger)availableMemoryMB;
- (BOOL)isDeviceOverheating;
- (void)enterDeepSleep;
- (void)exitDeepSleep;

@end

NS_ASSUME_NONNULL_END
