#import <UIKit/UIKit.h>

@interface CDBluetoothDeviceInfo : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *address;
@property (nonatomic, assign) BOOL connected;
@property (nonatomic, strong) id rawDevice;
@end

@interface CDNowPlayingInfo : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, strong) UIImage *artwork;
@property (nonatomic, assign) BOOL isPlaying;
@property (nonatomic, assign) BOOL hasMedia;
@end

@interface CDSystemBridge : NSObject

// Brightness
+ (void)setSystemBrightness:(CGFloat)level;

// Wi-Fi
+ (BOOL)isWiFiEnabled:(NSString **)outSSID;
+ (void)setWiFiEnabled:(BOOL)enabled;
+ (NSArray<NSString *> *)knownWiFiNetworkNames;

// Cellular / Carrier / SIM
+ (BOOL)hasSIMCard;
+ (NSString *)carrierDisplayName;
+ (BOOL)isCellularDataEnabled;
+ (void)setCellularDataEnabled:(BOOL)enabled;

// Bluetooth
+ (BOOL)isBluetoothEnabled;
+ (void)setBluetoothEnabled:(BOOL)enabled;
+ (NSArray<CDBluetoothDeviceInfo *> *)pairedBluetoothDevices;
+ (NSString *)connectedBluetoothDeviceName;
+ (void)toggleBluetoothDeviceConnection:(CDBluetoothDeviceInfo *)device;

// Flashlight (0..4 discrete or 0.0..1.0 continuous + warm yellow / cool white mode)
+ (NSUInteger)flashlightLevel;
+ (void)setFlashlightLevel:(NSUInteger)level;
+ (void)setFlashlightFloatLevel:(CGFloat)normalizedLevel;
+ (BOOL)isFlashlightWarmMode;
+ (void)setFlashlightWarmMode:(BOOL)warm;

// Dark Mode, Low Power, Airplane, Rotation Lock, Night Shift, DND
+ (BOOL)isDarkModeEnabled;
+ (void)setDarkModeEnabled:(BOOL)enabled;

+ (BOOL)isLowPowerEnabled;
+ (void)setLowPowerEnabled:(BOOL)enabled;

+ (BOOL)isAirplaneModeEnabled;
+ (void)setAirplaneModeEnabled:(BOOL)enabled;

+ (BOOL)isRotationLockEnabled;
+ (void)setRotationLockEnabled:(BOOL)enabled;

+ (BOOL)isNightShiftEnabled;
+ (void)setNightShiftEnabled:(BOOL)enabled;

+ (BOOL)isDoNotDisturbEnabled;
+ (void)setDoNotDisturbEnabled:(BOOL)enabled;

// MediaRemote (Apple Music, Spotify, YouTube Music, Telegram, etc.)
+ (void)fetchNowPlayingWithCompletion:(void (^)(CDNowPlayingInfo *info))completion;
+ (void)sendMediaTogglePlayPause;
+ (void)sendMediaNextTrack;
+ (void)sendMediaPreviousTrack;

// Navigation / System
+ (void)openAppWithBundleID:(NSString *)bundleID;
+ (void)openSystemURLString:(NSString *)urlString;
+ (void)performRespring;

@end
