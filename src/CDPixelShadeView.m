#import "CDPixelShadeView.h"
#import "CDPrefs.h"
#import "CDWallpaperAnalyzer.h"
#import "CDSystemBridge.h"
#import "CDShadeDialogs.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static void CDHapticImpact(UIImpactFeedbackStyle style) {
    UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:style];
    [gen prepare];
    [gen impactOccurred];
}

// ============================================================================
// Android 16 Expressive Brightness Slider (Vertical Bar Handle + Gap!)
// ============================================================================

@interface CDExpressiveBrightnessBar : UIControl
@property (nonatomic, assign) CGFloat value;
@property (nonatomic, strong) UIView *leftFillView;
@property (nonatomic, strong) UIView *rightTrackView;
@property (nonatomic, strong) UIView *handlePillView;
@property (nonatomic, strong) UIImageView *sunIconView;
@property (nonatomic, copy) void (^onBrightnessChanged)(CGFloat value);
- (void)applyAccentColor:(UIColor *)accent trackColor:(UIColor *)track;
@end

@implementation CDExpressiveBrightnessBar

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        [self.heightAnchor constraintEqualToConstant:46.0].active = YES;

        _leftFillView = [[UIView alloc] init];
        _leftFillView.layer.cornerRadius = 14.0;
        _leftFillView.userInteractionEnabled = NO;
        [self addSubview:_leftFillView];

        _rightTrackView = [[UIView alloc] init];
        _rightTrackView.layer.cornerRadius = 14.0;
        _rightTrackView.userInteractionEnabled = NO;
        [self addSubview:_rightTrackView];

        _handlePillView = [[UIView alloc] init];
        _handlePillView.layer.cornerRadius = 2.5;
        _handlePillView.userInteractionEnabled = NO;
        [self addSubview:_handlePillView];

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightMedium];
        _sunIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sun.max.circle" withConfiguration:cfg]];
        _sunIconView.userInteractionEnabled = NO;
        _sunIconView.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_sunIconView];
    }
    return self;
}

- (void)setValue:(CGFloat)value {
    _value = MAX(0.05, MIN(1.0, value));
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.bounds);
    CGFloat H = CGRectGetHeight(self.bounds);
    if (W <= 20.0) return;

    CGFloat barH = 34.0;
    CGFloat barY = (H - barH) * 0.5;
    CGFloat handleW = 4.5;
    CGFloat handleH = 44.0;
    CGFloat gap = 6.0;

    CGFloat usableW = W - handleW - gap * 2.0;
    CGFloat handleX = gap + usableW * self.value;
    handleX = MAX(18.0, MIN(W - 22.0, handleX));

    CGFloat leftW = MAX(12.0, handleX - gap);
    CGFloat rightX = handleX + handleW + gap;
    CGFloat rightW = MAX(0.0, W - rightX);

    self.leftFillView.frame = CGRectMake(0.0, barY, leftW, barH);
    self.handlePillView.frame = CGRectMake(handleX, (H - handleH) * 0.5, handleW, handleH);
    self.rightTrackView.frame = CGRectMake(rightX, barY, rightW, barH);
    self.rightTrackView.hidden = (rightW < 8.0);

    self.sunIconView.frame = CGRectMake(W - 32.0, (H - 22.0) * 0.5, 22.0, 22.0);
}

- (void)applyAccentColor:(UIColor *)accent trackColor:(UIColor *)track {
    self.leftFillView.backgroundColor = accent;
    self.handlePillView.backgroundColor = accent;
    self.rightTrackView.backgroundColor = track;
    self.sunIconView.tintColor = (self.value > 0.88)
        ? [UIColor colorWithRed:0.20 green:0.13 blue:0.09 alpha:1.0]
        : [UIColor colorWithWhite:0.90 alpha:0.92];
}

- (void)_updateWithTouch:(UITouch *)touch {
    CGFloat x = [touch locationInView:self].x;
    CGFloat W = MAX(1.0, CGRectGetWidth(self.bounds));
    self.value = MAX(0.05, MIN(1.0, x / W));
    if (self.onBrightnessChanged) self.onBrightnessChanged(self.value);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self _updateWithTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    [self _updateWithTouch:touch];
    return YES;
}

@end

// ============================================================================
// Android 16 Expressive Tile (Supports Split-Squircle Badge AND Full-Fill Pill + Long-Press!)
// ============================================================================

@interface CDExpressiveTile : UIControl
@property (nonatomic, assign) BOOL splitBadgeStyle; // Photo 4: left glowing squircle badge vs full accent fill
@property (nonatomic, strong) UIView *iconBadgeView;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, copy) NSString *iconOn;
@property (nonatomic, copy) NSString *iconOff;
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onLongPress)(void);
- (void)applyActive:(BOOL)active
              title:(NSString *)title
           subtitle:(NSString *)subtitle
        accentColor:(UIColor *)accent
      inactiveColor:(UIColor *)inactive;
@end

@implementation CDExpressiveTile

- (instancetype)initWithTitle:(NSString *)title
                       iconOn:(NSString *)iconOn
                      iconOff:(NSString *)iconOff
              splitBadgeStyle:(BOOL)splitStyle {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _splitBadgeStyle = splitStyle;
        _iconOn = [iconOn copy];
        _iconOff = [iconOff copy] ?: [iconOn copy];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 28.0;
        self.clipsToBounds = YES;

        _iconBadgeView = [[UIView alloc] init];
        _iconBadgeView.layer.cornerRadius = splitStyle ? 16.0 : 0.0;
        _iconBadgeView.userInteractionEnabled = NO;
        _iconBadgeView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_iconBadgeView];

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.userInteractionEnabled = NO;
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [_iconBadgeView addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = title;
        _titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.userInteractionEnabled = NO;
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _subtitleLabel.userInteractionEnabled = NO;
        _subtitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_subtitleLabel];

        CGFloat badgeSize = splitStyle ? 48.0 : 28.0;
        CGFloat leadPad = splitStyle ? 9.0 : 14.0;

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:64.0],

            [_iconBadgeView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:leadPad],
            [_iconBadgeView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_iconBadgeView.widthAnchor constraintEqualToConstant:badgeSize],
            [_iconBadgeView.heightAnchor constraintEqualToConstant:badgeSize],

            [_iconView.centerXAnchor constraintEqualToAnchor:_iconBadgeView.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:_iconBadgeView.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:21.0],
            [_iconView.heightAnchor constraintEqualToConstant:21.0],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_iconBadgeView.trailingAnchor constant:(splitStyle ? 10.0 : 10.0)],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12.0],
            [_titleLabel.bottomAnchor constraintEqualToAnchor:self.centerYAnchor constant:-1.0],

            [_subtitleLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_subtitleLabel.trailingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor],
            [_subtitleLabel.topAnchor constraintEqualToAnchor:self.centerYAnchor constant:1.0]
        ]];

        [self addTarget:self action:@selector(_handleTap) forControlEvents:UIControlEventTouchUpInside];

        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(_handleLongPress:)];
        lp.minimumPressDuration = 0.34;
        [self addGestureRecognizer:lp];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.16 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.6 options:0 animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.95, 0.95) : CGAffineTransformIdentity;
    } completion:nil];
}

- (void)_handleTap {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    if (self.onTap) self.onTap();
}

- (void)_handleLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateBegan) {
        CDHapticImpact(UIImpactFeedbackStyleMedium);
        if (self.onLongPress) {
            self.onLongPress();
        } else if (self.onTap) {
            self.onTap();
        }
    }
}

- (void)applyActive:(BOOL)active
              title:(NSString *)title
           subtitle:(NSString *)subtitle
        accentColor:(UIColor *)accent
      inactiveColor:(UIColor *)inactive {
    if (title.length > 0) self.titleLabel.text = title;
    self.subtitleLabel.text = subtitle ?: (active ? @"Вкл." : @"Выкл.");

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightSemibold];
    self.iconView.image = [UIImage systemImageNamed:(active ? self.iconOn : self.iconOff) withConfiguration:cfg];

    UIColor *darkInk = [UIColor colorWithRed:0.20 green:0.13 blue:0.09 alpha:1.0];
    UIColor *lightInk = [UIColor colorWithWhite:0.94 alpha:1.0];

    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0.4 options:0 animations:^{
        if (self.splitBadgeStyle) {
            // Photo 4 split-badge look: dark pill container + glowing squircle left icon when ON (or subtle round icon when OFF)!
            self.backgroundColor = inactive;
            self.layer.cornerRadius = active ? 22.0 : 32.0;
            self.iconBadgeView.backgroundColor = active ? accent : [UIColor colorWithWhite:1.0 alpha:0.08];
            self.iconBadgeView.layer.cornerRadius = active ? 15.0 : 24.0;
            self.iconView.tintColor = active ? darkInk : lightInk;
            self.titleLabel.textColor = lightInk;
            self.subtitleLabel.textColor = [lightInk colorWithAlphaComponent:0.68];
        } else {
            // Photo 4 full-fill expressive pill when ON!
            self.backgroundColor = active ? accent : inactive;
            self.layer.cornerRadius = active ? 20.0 : 32.0;
            self.iconBadgeView.backgroundColor = [UIColor clearColor];
            self.iconView.tintColor = active ? darkInk : lightInk;
            self.titleLabel.textColor = active ? darkInk : lightInk;
            self.subtitleLabel.textColor = active ? [darkInk colorWithAlphaComponent:0.75] : [lightInk colorWithAlphaComponent:0.65];
        }
    } completion:nil];
}

@end

// ============================================================================
// Expressive Circle-to-Squircle Icon Tile (Row of 4 below main pills — Photo 4!)
// ============================================================================

@interface CDExpressiveCircleTile : UIControl
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, copy) NSString *iconOn;
@property (nonatomic, copy) NSString *iconOff;
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onLongPress)(void);
- (void)applyActive:(BOOL)active accentColor:(UIColor *)accent inactiveColor:(UIColor *)inactive;
@end

@implementation CDExpressiveCircleTile

- (instancetype)initWithIconOn:(NSString *)iconOn iconOff:(NSString *)iconOff {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _iconOn = [iconOn copy];
        _iconOff = [iconOff copy] ?: [iconOn copy];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 29.0;
        self.clipsToBounds = YES;

        _iconView = [[UIImageView alloc] init];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;
        _iconView.userInteractionEnabled = NO;
        _iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_iconView];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:58.0],
            [_iconView.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_iconView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_iconView.widthAnchor constraintEqualToConstant:23.0],
            [_iconView.heightAnchor constraintEqualToConstant:23.0]
        ]];

        [self addTarget:self action:@selector(_tapped) forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(_longPressed:)];
        lp.minimumPressDuration = 0.34;
        [self addGestureRecognizer:lp];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.92, 0.92) : CGAffineTransformIdentity;
    }];
}

- (void)_tapped {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    if (self.onTap) self.onTap();
}

- (void)_longPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state == UIGestureRecognizerStateBegan) {
        CDHapticImpact(UIImpactFeedbackStyleMedium);
        if (self.onLongPress) self.onLongPress();
    }
}

- (void)applyActive:(BOOL)active accentColor:(UIColor *)accent inactiveColor:(UIColor *)inactive {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightSemibold];
    self.iconView.image = [UIImage systemImageNamed:(active ? self.iconOn : self.iconOff) withConfiguration:cfg];

    UIColor *darkInk = [UIColor colorWithRed:0.20 green:0.13 blue:0.09 alpha:1.0];
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.5 options:0 animations:^{
        self.backgroundColor = active ? accent : inactive;
        self.layer.cornerRadius = active ? 18.0 : 29.0;
        self.iconView.tintColor = active ? darkInk : [UIColor colorWithWhite:0.94 alpha:1.0];
    } completion:nil];
}

@end

// ============================================================================
// Android 16 Live Media Player Card (Photo 4!)
// ============================================================================

@interface CDExpressiveMediaCard : UIView
@property (nonatomic, strong) UIImageView *artworkBgView;
@property (nonatomic, strong) UIView *scrimView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *artistLabel;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *prevBtn;
@property (nonatomic, strong) UIButton *nextBtn;
@property (nonatomic, copy) void (^onControlTapped)(void);
- (void)applyNowPlaying:(CDNowPlayingInfo *)info accentColor:(UIColor *)accent inactiveColor:(UIColor *)inactive;
@end

@implementation CDExpressiveMediaCard

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 24.0;
        self.clipsToBounds = YES;
        [self.heightAnchor constraintEqualToConstant:118.0].active = YES;

        _artworkBgView = [[UIImageView alloc] init];
        _artworkBgView.contentMode = UIViewContentModeScaleAspectFill;
        _artworkBgView.clipsToBounds = YES;
        _artworkBgView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_artworkBgView];

        _scrimView = [[UIView alloc] init];
        _scrimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.52];
        _scrimView.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_scrimView];

        UIImageSymbolConfiguration *topCfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold];
        UIImageView *musicBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note" withConfiguration:topCfg]];
        musicBadge.tintColor = [UIColor colorWithWhite:0.92 alpha:0.9];
        musicBadge.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:musicBadge];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = @"Нет воспроизведения";
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_titleLabel];

        _artistLabel = [[UILabel alloc] init];
        _artistLabel.text = @"Включите музыку на iPhone";
        _artistLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.78];
        _artistLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
        _artistLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_artistLabel];

        _playPauseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        _playPauseBtn.layer.cornerRadius = 20.0;
        _playPauseBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [_playPauseBtn addTarget:self action:@selector(_playTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_playPauseBtn];

        UIImageSymbolConfiguration *skipCfg = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
        _prevBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_prevBtn setImage:[UIImage systemImageNamed:@"backward.fill" withConfiguration:skipCfg] forState:UIControlStateNormal];
        _prevBtn.tintColor = [[UIColor whiteColor] colorWithAlphaComponent:0.85];
        _prevBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [_prevBtn addTarget:self action:@selector(_prevTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_prevBtn];

        _nextBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [_nextBtn setImage:[UIImage systemImageNamed:@"forward.fill" withConfiguration:skipCfg] forState:UIControlStateNormal];
        _nextBtn.tintColor = [[UIColor whiteColor] colorWithAlphaComponent:0.85];
        _nextBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [_nextBtn addTarget:self action:@selector(_nextTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_nextBtn];

        [NSLayoutConstraint activateConstraints:@[
            [_artworkBgView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_artworkBgView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_artworkBgView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_artworkBgView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [_scrimView.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_scrimView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_scrimView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_scrimView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [musicBadge.topAnchor constraintEqualToAnchor:self.topAnchor constant:14.0],
            [musicBadge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],

            [_playPauseBtn.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16.0],
            [_playPauseBtn.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:2.0],
            [_playPauseBtn.widthAnchor constraintEqualToConstant:58.0],
            [_playPauseBtn.heightAnchor constraintEqualToConstant:46.0],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:_playPauseBtn.leadingAnchor constant:-12.0],
            [_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor constant:-8.0],

            [_artistLabel.leadingAnchor constraintEqualToAnchor:_titleLabel.leadingAnchor],
            [_artistLabel.trailingAnchor constraintEqualToAnchor:_titleLabel.trailingAnchor],
            [_artistLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:2.0],

            [_prevBtn.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14.0],
            [_prevBtn.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10.0],
            [_prevBtn.widthAnchor constraintEqualToConstant:34.0],
            [_prevBtn.heightAnchor constraintEqualToConstant:28.0],

            [_nextBtn.leadingAnchor constraintEqualToAnchor:_prevBtn.trailingAnchor constant:10.0],
            [_nextBtn.centerYAnchor constraintEqualToAnchor:_prevBtn.centerYAnchor],
            [_nextBtn.widthAnchor constraintEqualToConstant:34.0],
            [_nextBtn.heightAnchor constraintEqualToConstant:28.0]
        ]];
    }
    return self;
}

- (void)_playTapped {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    [CDSystemBridge sendMediaTogglePlayPause];
    if (self.onControlTapped) self.onControlTapped();
}

- (void)_prevTapped {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    [CDSystemBridge sendMediaPreviousTrack];
    if (self.onControlTapped) self.onControlTapped();
}

- (void)_nextTapped {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    [CDSystemBridge sendMediaNextTrack];
    if (self.onControlTapped) self.onControlTapped();
}

- (void)applyNowPlaying:(CDNowPlayingInfo *)info accentColor:(UIColor *)accent inactiveColor:(UIColor *)inactive {
    self.backgroundColor = inactive;
    self.artworkBgView.image = info.artwork;
    self.scrimView.backgroundColor = info.artwork
        ? [[UIColor blackColor] colorWithAlphaComponent:0.50]
        : [UIColor clearColor];

    self.titleLabel.text = (info.hasMedia && info.title.length > 0) ? info.title : @"Нет воспроизведения";
    self.artistLabel.text = (info.hasMedia && info.artist.length > 0) ? info.artist : @"Включите музыку на iPhone";

    UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightBold];
    NSString *sym = info.isPlaying ? @"pause.fill" : @"play.fill";
    [self.playPauseBtn setImage:[UIImage systemImageNamed:sym withConfiguration:pCfg] forState:UIControlStateNormal];
    self.playPauseBtn.backgroundColor = info.hasMedia ? [UIColor colorWithWhite:0.96 alpha:1.0] : accent;
    self.playPauseBtn.tintColor = [UIColor colorWithRed:0.16 green:0.11 blue:0.09 alpha:1.0];
}

@end

// ============================================================================
// Main Android 16 Material 3 Expressive Shade View (Photo 4!)
// ============================================================================

@interface CDPixelShadeView () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIView *dimBackdrop;
@property (nonatomic, strong) UIView *shadeCard;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIStackView *rootStack;

@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UILabel *carrierLabel;
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UILabel *statusIconsLabel;
@property (nonatomic, strong) UILabel *batteryPillLabel;

@property (nonatomic, strong) CDExpressiveBrightnessBar *brightnessBar;

@property (nonatomic, strong) CDExpressiveTile *wifiTile;
@property (nonatomic, strong) CDExpressiveTile *btTile;
@property (nonatomic, strong) CDExpressiveTile *cellTile;
@property (nonatomic, strong) CDExpressiveTile *darkTile;
@property (nonatomic, strong) CDExpressiveTile *modesTile;
@property (nonatomic, strong) CDExpressiveTile *nightTile;

@property (nonatomic, strong) CDExpressiveCircleTile *airplaneCircle;
@property (nonatomic, strong) CDExpressiveCircleTile *rotCircle;
@property (nonatomic, strong) CDExpressiveCircleTile *torchCircle;
@property (nonatomic, strong) CDExpressiveCircleTile *lpmCircle;

@property (nonatomic, strong) CDExpressiveMediaCard *mediaCard;
@property (nonatomic, strong) UIView *footerInfoPill;
@property (nonatomic, strong) UIButton *settingsCircleBtn;
@property (nonatomic, strong) UIButton *powerCircleBtn;

@property (nonatomic, weak) CDShadeDialogOverlay *activeDialog;
@property (nonatomic, strong) NSArray<UIView *> *cascadeRows;
@property (nonatomic, assign) BOOL isDismissing;

@property (nonatomic, strong) NSDateFormatter *timeFmt;
@property (nonatomic, strong) NSDateFormatter *dateFmt;
@end

@implementation CDPixelShadeView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        _timeFmt = [[NSDateFormatter alloc] init];
        _timeFmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        _timeFmt.dateFormat = @"HH:mm";

        _dateFmt = [[NSDateFormatter alloc] init];
        _dateFmt.locale = [NSLocale autoupdatingCurrentLocale];
        _dateFmt.dateFormat = @"EEE, d MMM";

        [UIDevice currentDevice].batteryMonitoringEnabled = YES;

        [self _buildLayout];
        [self refreshState];
    }
    return self;
}

- (void)_buildLayout {
    self.dimBackdrop = [[UIView alloc] init];
    self.dimBackdrop.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.50];
    self.dimBackdrop.translatesAutoresizingMaskIntoConstraints = NO;
    UITapGestureRecognizer *bgTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissAnimated)];
    [self.dimBackdrop addGestureRecognizer:bgTap];
    [self addSubview:self.dimBackdrop];

    self.shadeCard = [[UIView alloc] init];
    self.shadeCard.layer.cornerRadius = 32.0;
    self.shadeCard.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    self.shadeCard.clipsToBounds = YES;
    self.shadeCard.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:self.shadeCard];

    // Interactive pan-up gesture to drag & flick dismiss smoothly (never steals touches from brightness slider!)
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(_handlePanGesture:)];
    pan.delegate = self;
    [self.shadeCard addGestureRecognizer:pan];

    self.blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    self.blurView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.shadeCard addSubview:self.blurView];

    self.rootStack = [[UIStackView alloc] init];
    self.rootStack.axis = UILayoutConstraintAxisVertical;
    self.rootStack.spacing = 12.0;
    self.rootStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.shadeCard addSubview:self.rootStack];

    NSMutableArray<UIView *> *rows = [NSMutableArray array];

    // === 1. Two-Line Expressive Header (Photo 4!) ===
    UIView *header = [[UIView alloc] init];
    header.translatesAutoresizingMaskIntoConstraints = NO;

    self.timeLabel = [[UILabel alloc] init];
    self.timeLabel.textColor = [UIColor whiteColor];
    self.timeLabel.font = [UIFont systemFontOfSize:26.0 weight:UIFontWeightBold];
    self.timeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.timeLabel];

    self.carrierLabel = [[UILabel alloc] init];
    self.carrierLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.carrierLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.carrierLabel.textAlignment = NSTextAlignmentRight;
    self.carrierLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.carrierLabel];

    self.dateLabel = [[UILabel alloc] init];
    self.dateLabel.textColor = [UIColor colorWithWhite:0.86 alpha:1.0];
    self.dateLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    self.dateLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.dateLabel];

    self.batteryPillLabel = [[UILabel alloc] init];
    self.batteryPillLabel.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.batteryPillLabel.textColor = [UIColor colorWithRed:0.14 green:0.10 blue:0.08 alpha:1.0];
    self.batteryPillLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightBold];
    self.batteryPillLabel.textAlignment = NSTextAlignmentCenter;
    self.batteryPillLabel.layer.cornerRadius = 5.0;
    self.batteryPillLabel.clipsToBounds = YES;
    self.batteryPillLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.batteryPillLabel];

    self.statusIconsLabel = [[UILabel alloc] init];
    self.statusIconsLabel.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];
    self.statusIconsLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    self.statusIconsLabel.textAlignment = NSTextAlignmentRight;
    self.statusIconsLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.statusIconsLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.timeLabel.topAnchor constraintEqualToAnchor:header.topAnchor],
        [self.timeLabel.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [self.carrierLabel.centerYAnchor constraintEqualToAnchor:self.timeLabel.centerYAnchor],
        [self.carrierLabel.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],

        [self.dateLabel.topAnchor constraintEqualToAnchor:self.timeLabel.bottomAnchor constant:6.0],
        [self.dateLabel.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [self.dateLabel.bottomAnchor constraintEqualToAnchor:header.bottomAnchor],

        [self.batteryPillLabel.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [self.batteryPillLabel.centerYAnchor constraintEqualToAnchor:self.dateLabel.centerYAnchor],
        [self.batteryPillLabel.widthAnchor constraintGreaterThanOrEqualToConstant:30.0],
        [self.batteryPillLabel.heightAnchor constraintEqualToConstant:17.0],

        [self.statusIconsLabel.trailingAnchor constraintEqualToAnchor:self.batteryPillLabel.leadingAnchor constant:-6.0],
        [self.statusIconsLabel.centerYAnchor constraintEqualToAnchor:self.dateLabel.centerYAnchor]
    ]];
    [self.rootStack addArrangedSubview:header];
    [rows addObject:header];

    // === 2. Android 16 Expressive Brightness Slider ===
    self.brightnessBar = [[CDExpressiveBrightnessBar alloc] init];
    __weak typeof(self) weakSelf = self;
    self.brightnessBar.onBrightnessChanged = ^(CGFloat val) {
        [CDSystemBridge setSystemBrightness:val];
        __strong typeof(weakSelf) s = weakSelf;
        if (s) {
            CDPrefs *p = [CDPrefs sharedPrefs];
            UIColor *accent = [p resolvedShadeAccentWithAdaptiveAccent:[CDWallpaperAnalyzer sharedAnalyzer].latestResult.adaptiveAccentColor];
            [s.brightnessBar applyAccentColor:accent trackColor:[p resolvedShadeInactiveTileColor]];
        }
    };
    [self.rootStack addArrangedSubview:self.brightnessBar];
    [rows addObject:self.brightnessBar];

    // === 3. 3x2 Expressive Tiles (Split-Badge + Full-Fill, with Long-Press Material 3 Sheets!) ===
    self.wifiTile  = [[CDExpressiveTile alloc] initWithTitle:@"Wi-Fi" iconOn:@"wifi" iconOff:@"wifi.slash" splitBadgeStyle:YES];
    self.btTile    = [[CDExpressiveTile alloc] initWithTitle:@"Bluetooth" iconOn:@"dot.radiowaves.left.and.right" iconOff:@"dot.radiowaves.left.and.right" splitBadgeStyle:YES];
    self.cellTile  = [[CDExpressiveTile alloc] initWithTitle:@"Мобильный интернет" iconOn:@"arrow.up.arrow.down" iconOff:@"arrow.up.arrow.down" splitBadgeStyle:YES];
    self.darkTile  = [[CDExpressiveTile alloc] initWithTitle:@"Тёмная тема" iconOn:@"circle.lefthalf.filled" iconOff:@"circle.lefthalf.filled" splitBadgeStyle:NO];
    self.modesTile = [[CDExpressiveTile alloc] initWithTitle:@"Режимы" iconOn:@"minus.circle.fill" iconOff:@"minus.circle" splitBadgeStyle:YES];
    self.nightTile = [[CDExpressiveTile alloc] initWithTitle:@"Ночной свет" iconOn:@"moon.stars.fill" iconOff:@"moon" splitBadgeStyle:NO];

    // Tap = instant toggle; Long-Press = Material 3 Expressive Floating Dialog!
    self.wifiTile.onTap       = ^{ [CDSystemBridge setWiFiEnabled:![CDSystemBridge isWiFiEnabled:NULL]]; [weakSelf _delayedRefresh]; };
    self.wifiTile.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeInternet]; };

    self.btTile.onTap         = ^{ [CDSystemBridge setBluetoothEnabled:![CDSystemBridge isBluetoothEnabled]]; [weakSelf _delayedRefresh]; };
    self.btTile.onLongPress   = ^{ [weakSelf _presentDialog:CDShadeDialogTypeBluetooth]; };

    self.cellTile.onTap       = ^{
        if (![CDSystemBridge hasSIMCard]) {
            UINotificationFeedbackGenerator *errGen = [[UINotificationFeedbackGenerator alloc] init];
            [errGen notificationOccurred:UINotificationFeedbackTypeWarning];
            return;
        }
        [CDSystemBridge setCellularDataEnabled:![CDSystemBridge isCellularDataEnabled]];
        [weakSelf _delayedRefresh];
    };
    self.cellTile.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeInternet]; };

    self.darkTile.onTap       = ^{ [CDSystemBridge setDarkModeEnabled:![CDSystemBridge isDarkModeEnabled]]; [weakSelf _delayedRefresh]; };
    self.darkTile.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeModes]; };

    self.modesTile.onTap       = ^{ [weakSelf _presentDialog:CDShadeDialogTypeModes]; };
    self.modesTile.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeModes]; };

    self.nightTile.onTap       = ^{ [CDSystemBridge setNightShiftEnabled:![CDSystemBridge isNightShiftEnabled]]; [weakSelf _delayedRefresh]; };
    self.nightTile.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeModes]; };

    NSArray *tileRows = @[
        @[ self.wifiTile, self.btTile ],
        @[ self.cellTile, self.darkTile ],
        @[ self.modesTile, self.nightTile ]
    ];
    for (NSArray<UIView *> *pair in tileRows) {
        UIStackView *r = [[UIStackView alloc] initWithArrangedSubviews:pair];
        r.axis = UILayoutConstraintAxisHorizontal;
        r.distribution = UIStackViewDistributionFillEqually;
        r.spacing = 10.0;
        [self.rootStack addArrangedSubview:r];
        [rows addObject:r];
    }

    // === 4. Expressive 4-Circle Icon Row (Photo 4!) ===
    self.airplaneCircle = [[CDExpressiveCircleTile alloc] initWithIconOn:@"airplane" iconOff:@"airplane"];
    self.rotCircle      = [[CDExpressiveCircleTile alloc] initWithIconOn:@"lock.rotation" iconOff:@"arrow.triangle.2.circlepath"];
    self.torchCircle    = [[CDExpressiveCircleTile alloc] initWithIconOn:@"flashlight.on.fill" iconOff:@"flashlight.off.fill"];
    self.lpmCircle      = [[CDExpressiveCircleTile alloc] initWithIconOn:@"bolt.fill" iconOff:@"battery.75"];

    self.airplaneCircle.onTap    = ^{ [CDSystemBridge setAirplaneModeEnabled:![CDSystemBridge isAirplaneModeEnabled]]; [weakSelf _delayedRefresh]; };
    self.rotCircle.onTap         = ^{ [CDSystemBridge setRotationLockEnabled:![CDSystemBridge isRotationLockEnabled]]; [weakSelf _delayedRefresh]; };
    self.torchCircle.onTap       = ^{ [CDSystemBridge setFlashlightLevel:([CDSystemBridge flashlightLevel] > 0 ? 0 : 3)]; [weakSelf _delayedRefresh]; };
    self.torchCircle.onLongPress = ^{ [weakSelf _presentDialog:CDShadeDialogTypeFlashlight]; };
    self.lpmCircle.onTap         = ^{ [CDSystemBridge setLowPowerEnabled:![CDSystemBridge isLowPowerEnabled]]; [weakSelf _delayedRefresh]; };
    self.lpmCircle.onLongPress   = ^{ [weakSelf _presentDialog:CDShadeDialogTypeModes]; };

    UIStackView *circleRow = [[UIStackView alloc] initWithArrangedSubviews:@[
        self.airplaneCircle, self.rotCircle, self.torchCircle, self.lpmCircle
    ]];
    circleRow.axis = UILayoutConstraintAxisHorizontal;
    circleRow.distribution = UIStackViewDistributionFillEqually;
    circleRow.spacing = 10.0;
    [self.rootStack addArrangedSubview:circleRow];
    [rows addObject:circleRow];

    // === 5. Subtle Meta Line (ChronoDepth 0.5  • •  ⊞) ===
    UIView *metaRow = [[UIView alloc] init];
    metaRow.translatesAutoresizingMaskIntoConstraints = NO;
    [metaRow.heightAnchor constraintEqualToConstant:18.0].active = YES;

    UILabel *verLbl = [[UILabel alloc] init];
    verLbl.text = @"ChronoDepth 0.9 • Удерживайте плитку";
    verLbl.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    verLbl.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightMedium];
    verLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [metaRow addSubview:verLbl];
    [NSLayoutConstraint activateConstraints:@[
        [verLbl.leadingAnchor constraintEqualToAnchor:metaRow.leadingAnchor constant:4.0],
        [verLbl.centerYAnchor constraintEqualToAnchor:metaRow.centerYAnchor]
    ]];
    [self.rootStack addArrangedSubview:metaRow];
    [rows addObject:metaRow];

    // === 6. Live Media Player Card (Photo 4!) ===
    self.mediaCard = [[CDExpressiveMediaCard alloc] init];
    self.mediaCard.onControlTapped = ^{ [weakSelf _delayedRefresh]; };
    [self.rootStack addArrangedSubview:self.mediaCard];
    [rows addObject:self.mediaCard];

    // === 7. Bottom Utility Bar (Info Pill + Settings Circle + Glowing Power Circle — Photo 4!) ===
    UIView *footer = [[UIView alloc] init];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [footer.heightAnchor constraintEqualToConstant:44.0].active = YES;

    self.footerInfoPill = [[UIView alloc] init];
    self.footerInfoPill.layer.cornerRadius = 21.0;
    self.footerInfoPill.translatesAutoresizingMaskIntoConstraints = NO;
    UITapGestureRecognizer *infoTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(_openChronoDepthSettings)];
    [self.footerInfoPill addGestureRecognizer:infoTap];
    [footer addSubview:self.footerInfoPill];

    UILabel *infoLbl = [[UILabel alloc] init];
    infoLbl.text = @"ⓘ   Настройки ChronoDepth   ›";
    infoLbl.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];
    infoLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    infoLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [self.footerInfoPill addSubview:infoLbl];

    UIImageSymbolConfiguration *fCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
    self.settingsCircleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.settingsCircleBtn setImage:[UIImage systemImageNamed:@"gearshape.fill" withConfiguration:fCfg] forState:UIControlStateNormal];
    self.settingsCircleBtn.tintColor = [UIColor colorWithWhite:0.90 alpha:1.0];
    self.settingsCircleBtn.layer.cornerRadius = 21.0;
    self.settingsCircleBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.settingsCircleBtn addTarget:self action:@selector(_openSettingsApp) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:self.settingsCircleBtn];

    self.powerCircleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.powerCircleBtn setImage:[UIImage systemImageNamed:@"power" withConfiguration:fCfg] forState:UIControlStateNormal];
    self.powerCircleBtn.layer.cornerRadius = 21.0;
    self.powerCircleBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.powerCircleBtn addTarget:self action:@selector(_openPowerDialog) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:self.powerCircleBtn];

    [NSLayoutConstraint activateConstraints:@[
        [self.footerInfoPill.leadingAnchor constraintEqualToAnchor:footer.leadingAnchor],
        [self.footerInfoPill.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.footerInfoPill.heightAnchor constraintEqualToConstant:42.0],
        [self.footerInfoPill.trailingAnchor constraintLessThanOrEqualToAnchor:self.settingsCircleBtn.leadingAnchor constant:-10.0],

        [infoLbl.leadingAnchor constraintEqualToAnchor:self.footerInfoPill.leadingAnchor constant:14.0],
        [infoLbl.trailingAnchor constraintEqualToAnchor:self.footerInfoPill.trailingAnchor constant:-14.0],
        [infoLbl.centerYAnchor constraintEqualToAnchor:self.footerInfoPill.centerYAnchor],

        [self.powerCircleBtn.trailingAnchor constraintEqualToAnchor:footer.trailingAnchor],
        [self.powerCircleBtn.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.powerCircleBtn.widthAnchor constraintEqualToConstant:42.0],
        [self.powerCircleBtn.heightAnchor constraintEqualToConstant:42.0],

        [self.settingsCircleBtn.trailingAnchor constraintEqualToAnchor:self.powerCircleBtn.leadingAnchor constant:-10.0],
        [self.settingsCircleBtn.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [self.settingsCircleBtn.widthAnchor constraintEqualToConstant:42.0],
        [self.settingsCircleBtn.heightAnchor constraintEqualToConstant:42.0]
    ]];
    [self.rootStack addArrangedSubview:footer];
    [rows addObject:footer];

    self.cascadeRows = [rows copy];

    [NSLayoutConstraint activateConstraints:@[
        [self.dimBackdrop.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.dimBackdrop.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.dimBackdrop.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.dimBackdrop.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

        [self.shadeCard.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.shadeCard.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.shadeCard.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],

        [self.blurView.topAnchor constraintEqualToAnchor:self.shadeCard.topAnchor],
        [self.blurView.leadingAnchor constraintEqualToAnchor:self.shadeCard.leadingAnchor],
        [self.blurView.trailingAnchor constraintEqualToAnchor:self.shadeCard.trailingAnchor],
        [self.blurView.bottomAnchor constraintEqualToAnchor:self.shadeCard.bottomAnchor],

        [self.rootStack.topAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.topAnchor constant:8.0],
        [self.rootStack.leadingAnchor constraintEqualToAnchor:self.shadeCard.leadingAnchor constant:14.0],
        [self.rootStack.trailingAnchor constraintEqualToAnchor:self.shadeCard.trailingAnchor constant:-14.0],
        [self.rootStack.bottomAnchor constraintEqualToAnchor:self.shadeCard.bottomAnchor constant:-16.0]
    ]];
}

#pragma mark - Long-Press Floating Dialogs

- (void)_presentDialog:(CDShadeDialogType)type {
    if (self.activeDialog) {
        [self.activeDialog dismissAnimated];
    }

    CDPrefs *prefs = [CDPrefs sharedPrefs];
    UIColor *adaptive = [CDWallpaperAnalyzer sharedAnalyzer].latestResult.adaptiveAccentColor;
    UIColor *accent = [prefs resolvedShadeAccentWithAdaptiveAccent:adaptive];
    BOOL isWarm = (prefs.shadeTheme == CDShadeThemePeach || prefs.shadeTheme == CDShadeThemeSand);

    CDShadeDialogOverlay *dlg = [CDShadeDialogOverlay presentDialogOfType:type
                                                                   inView:self
                                                              accentColor:accent
                                                               isWarmTone:isWarm];
    __weak typeof(self) weakSelf = self;
    dlg.onStateChanged = ^{
        [weakSelf refreshState];
    };
    dlg.onOpenSettingsURL = ^(NSString *urlStr) {
        [weakSelf dismissAnimated];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.24 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [CDSystemBridge openSystemURLString:urlStr];
        });
    };
    self.activeDialog = dlg;
}

- (void)_openChronoDepthSettings {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    [self dismissAnimated];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [CDSystemBridge openSystemURLString:@"App-Prefs:root=ChronoDepth"];
    });
}

- (void)_openSettingsApp {
    CDHapticImpact(UIImpactFeedbackStyleLight);
    [self dismissAnimated];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.28 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [CDSystemBridge openAppWithBundleID:@"com.apple.Preferences"];
    });
}

- (void)_openPowerDialog {
    CDHapticImpact(UIImpactFeedbackStyleMedium);
    [self _presentDialog:CDShadeDialogTypePower];
}

#pragma mark - Gesture Delegate (Protect Brightness Slider & Horizontal Drags!)

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    UIView *v = touch.view;
    while (v && v != self.shadeCard) {
        if (v == self.brightnessBar || [v isKindOfClass:[UISlider class]]) {
            return NO;
        }
        v = v.superview;
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if ([gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) {
        UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
        CGPoint vel = [pan velocityInView:self.shadeCard];
        // Only begin dismiss pan on vertical gestures (never hijack horizontal swipes)
        return fabs(vel.y) > fabs(vel.x) * 1.15;
    }
    return YES;
}

#pragma mark - Animations (Expressive Cascade Open + Reverse-Cascade Close + Interactive Pan)

- (void)playOpenAnimation {
    self.isDismissing = NO;
    [UIDevice currentDevice].batteryMonitoringEnabled = YES;
    [self refreshState];

    self.dimBackdrop.alpha = 0.0;
    self.shadeCard.alpha = 0.0;
    self.shadeCard.transform = CGAffineTransformConcat(
        CGAffineTransformMakeScale(0.96, 0.96),
        CGAffineTransformMakeTranslation(0.0, -48.0)
    );

    [UIView animateWithDuration:0.36
                          delay:0.0
         usingSpringWithDamping:0.85
          initialSpringVelocity:0.65
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.dimBackdrop.alpha = 1.0;
        self.shadeCard.alpha = 1.0;
        self.shadeCard.transform = CGAffineTransformIdentity;
    } completion:nil];

    for (NSUInteger i = 0; i < self.cascadeRows.count; i++) {
        UIView *row = self.cascadeRows[i];
        row.alpha = 0.0;
        row.transform = CGAffineTransformMakeTranslation(0.0, -14.0);
        [UIView animateWithDuration:0.38
                              delay:0.022 * (double)i
             usingSpringWithDamping:0.84
              initialSpringVelocity:0.55
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            row.alpha = 1.0;
            row.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (void)dismissAnimated {
    if (self.isDismissing) return;
    self.isDismissing = YES;

    if (self.activeDialog) {
        [self.activeDialog dismissAnimated];
    }

    // Reverse cascade: bottom rows tuck upward first, followed by the whole shade gliding smoothly up!
    NSUInteger count = self.cascadeRows.count;
    for (NSUInteger i = 0; i < count; i++) {
        UIView *row = self.cascadeRows[count - 1 - i];
        [UIView animateWithDuration:0.20
                              delay:0.015 * (double)i
                            options:UIViewAnimationOptionCurveEaseIn
                         animations:^{
            row.alpha = 0.0;
            row.transform = CGAffineTransformMakeTranslation(0.0, -18.0);
        } completion:nil];
    }

    CGFloat slideUp = MAX(220.0, CGRectGetHeight(self.shadeCard.bounds) * 0.42);
    [UIView animateWithDuration:0.27
                          delay:0.02
                        options:UIViewAnimationOptionCurveEaseInOut
                     animations:^{
        self.dimBackdrop.alpha = 0.0;
        self.shadeCard.alpha = 0.0;
        self.shadeCard.transform = CGAffineTransformConcat(
            CGAffineTransformMakeScale(0.95, 0.95),
            CGAffineTransformMakeTranslation(0.0, -slideUp)
        );
    } completion:^(BOOL finished) {
        if (self.onRequestDismiss) self.onRequestDismiss(NO);
        [self resetAfterDismiss];
    }];
}

- (void)playQuickCloseAnimation {
    if (self.isDismissing) return;
    self.isDismissing = YES;

    if (self.activeDialog) {
        [self.activeDialog dismissAnimated];
    }

    [UIView animateWithDuration:0.20
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseIn
                     animations:^{
        self.dimBackdrop.alpha = 0.0;
        self.shadeCard.alpha = 0.0;
        self.shadeCard.transform = CGAffineTransformConcat(
            CGAffineTransformMakeScale(0.95, 0.95),
            CGAffineTransformMakeTranslation(0.0, -120.0)
        );
    } completion:nil];
}

- (void)resetAfterDismiss {
    self.isDismissing = NO;
    self.dimBackdrop.alpha = 1.0;
    self.shadeCard.alpha = 1.0;
    self.shadeCard.transform = CGAffineTransformIdentity;
    for (UIView *row in self.cascadeRows) {
        row.alpha = 1.0;
        row.transform = CGAffineTransformIdentity;
    }
    [UIDevice currentDevice].batteryMonitoringEnabled = NO;
}

- (void)_handlePanGesture:(UIPanGestureRecognizer *)pan {
    if (self.activeDialog) return;
    CGPoint trans = [pan translationInView:self];
    CGPoint vel = [pan velocityInView:self];

    if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = MIN(18.0, trans.y); // Allow upward drag freely, slight rubberband down
        if (dy > 0) dy *= 0.25;
        self.shadeCard.transform = CGAffineTransformMakeTranslation(0.0, dy);
        CGFloat progress = MAX(0.0, MIN(1.0, -dy / 160.0));
        self.dimBackdrop.alpha = 1.0 - progress * 0.7;
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (trans.y < -75.0 || vel.y < -550.0) {
            [self dismissAnimated];
        } else {
            [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.5 options:0 animations:^{
                self.shadeCard.transform = CGAffineTransformIdentity;
                self.dimBackdrop.alpha = 1.0;
            } completion:nil];
        }
    }
}

#pragma mark - State Refresh

- (void)_delayedRefresh {
    [self refreshState];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self refreshState];
    });
}

- (void)refreshState {
    CDPrefs *prefs = [CDPrefs sharedPrefs];
    UIColor *adaptive = [CDWallpaperAnalyzer sharedAnalyzer].latestResult.adaptiveAccentColor;
    UIColor *accent = [prefs resolvedShadeAccentWithAdaptiveAccent:adaptive];
    UIColor *inactive = [prefs resolvedShadeInactiveTileColor];
    BOOL isWarm = (prefs.shadeTheme == CDShadeThemePeach || prefs.shadeTheme == CDShadeThemeSand);

    // Backdrop look (matching Photo 4's warm translucent espresso dark surface!)
    if (prefs.shadeBackdrop == CDShadeBackdropGlass) {
        self.blurView.hidden = NO;
        self.shadeCard.backgroundColor = isWarm
            ? [UIColor colorWithRed:0.12 green:0.08 blue:0.06 alpha:0.68]
            : [UIColor colorWithRed:0.07 green:0.08 blue:0.11 alpha:0.68];
    } else if (prefs.shadeBackdrop == CDShadeBackdropGraphite) {
        self.blurView.hidden = YES;
        self.shadeCard.backgroundColor = isWarm
            ? [UIColor colorWithRed:0.11 green:0.08 blue:0.06 alpha:0.97]
            : [UIColor colorWithRed:0.09 green:0.095 blue:0.12 alpha:0.97];
    } else {
        self.blurView.hidden = YES;
        self.shadeCard.backgroundColor = isWarm
            ? [UIColor colorWithRed:0.07 green:0.05 blue:0.04 alpha:0.98]
            : [UIColor colorWithRed:0.03 green:0.03 blue:0.04 alpha:0.98];
    }

    // Header live time, carrier, date, battery pill
    NSDate *now = [NSDate date];
    self.timeLabel.text = [self.timeFmt stringFromDate:now];
    self.carrierLabel.text = [CDSystemBridge carrierDisplayName];

    NSString *dStr = [self.dateFmt stringFromDate:now];
    if (dStr.length > 0) {
        dStr = [NSString stringWithFormat:@"%@%@", [[dStr substringToIndex:1] uppercaseString], [dStr substringFromIndex:1]];
    }
    self.dateLabel.text = dStr;

    float batt = [UIDevice currentDevice].batteryLevel;
    int pct = (batt >= 0.0f) ? (int)llroundf(batt * 100.0f) : 100;
    BOOL charging = ([UIDevice currentDevice].batteryState == UIDeviceBatteryStateCharging ||
                     [UIDevice currentDevice].batteryState == UIDeviceBatteryStateFull);
    self.batteryPillLabel.text = charging ? [NSString stringWithFormat:@"⚡%d", pct] : [NSString stringWithFormat:@"%d", pct];

    // Brightness bar
    self.brightnessBar.value = [UIScreen mainScreen].brightness;
    [self.brightnessBar applyAccentColor:accent trackColor:inactive];

    // 3x2 Expressive Tiles
    NSString *ssid = nil;
    BOOL wifiOn = [CDSystemBridge isWiFiEnabled:&ssid];
    [self.wifiTile applyActive:wifiOn
                         title:@"Wi-Fi"
                      subtitle:(wifiOn ? (ssid.length ? ssid : @"Вкл.") : @"Выкл.")
                   accentColor:accent
                 inactiveColor:inactive];

    BOOL btOn = [CDSystemBridge isBluetoothEnabled];
    NSString *btDev = btOn ? [CDSystemBridge connectedBluetoothDeviceName] : nil;
    [self.btTile applyActive:btOn
                       title:(btDev.length ? btDev : @"Bluetooth")
                    subtitle:(btOn ? (btDev.length ? @"Подключено" : @"Вкл.") : @"Выкл.")
                 accentColor:accent
               inactiveColor:inactive];

    BOOL hasSIM = [CDSystemBridge hasSIMCard];
    BOOL cellOn = hasSIM && [CDSystemBridge isCellularDataEnabled];
    NSString *carrier = [CDSystemBridge carrierDisplayName];
    NSString *cellSub = hasSIM ? (cellOn ? [NSString stringWithFormat:@"%@, LTE", carrier] : @"Отключено") : @"Нет SIM-карты";
    [self.cellTile applyActive:cellOn
                         title:@"Мобильный интернет"
                      subtitle:cellSub
                   accentColor:accent
                 inactiveColor:inactive];
    self.cellTile.alpha = hasSIM ? 1.0 : 0.45;

    BOOL darkOn = [CDSystemBridge isDarkModeEnabled];
    [self.darkTile applyActive:darkOn
                         title:@"Тёмная тема"
                      subtitle:(darkOn ? @"Включена" : @"Светлая")
                   accentColor:accent
                 inactiveColor:inactive];

    BOOL dndOn = [CDSystemBridge isDoNotDisturbEnabled];
    [self.modesTile applyActive:dndOn
                          title:@"Режимы"
                       subtitle:(dndOn ? @"Не беспокоить" : @"Отключено")
                    accentColor:accent
                  inactiveColor:inactive];

    BOOL nightOn = [CDSystemBridge isNightShiftEnabled];
    [self.nightTile applyActive:nightOn
                          title:@"Ночной свет"
                       subtitle:(nightOn ? @"Включён" : @"Выкл.")
                    accentColor:accent
                  inactiveColor:inactive];

    self.statusIconsLabel.text = [NSString stringWithFormat:@"%@%@",
                                  btOn ? @"∗ " : @"",
                                  wifiOn ? @"Wi-Fi" : (cellOn ? @"LTE" : @"")];

    // 4-Circle Icon Row
    [self.airplaneCircle applyActive:[CDSystemBridge isAirplaneModeEnabled] accentColor:accent inactiveColor:inactive];
    [self.rotCircle applyActive:[CDSystemBridge isRotationLockEnabled] accentColor:accent inactiveColor:inactive];
    [self.torchCircle applyActive:([CDSystemBridge flashlightLevel] > 0) accentColor:accent inactiveColor:inactive];
    [self.lpmCircle applyActive:[CDSystemBridge isLowPowerEnabled] accentColor:accent inactiveColor:inactive];

    // Footer styling
    self.footerInfoPill.backgroundColor = inactive;
    self.settingsCircleBtn.backgroundColor = inactive;
    self.powerCircleBtn.backgroundColor = accent;
    self.powerCircleBtn.tintColor = [UIColor colorWithRed:0.20 green:0.13 blue:0.09 alpha:1.0];

    // Live Media Player Card (async via MediaRemote)
    self.mediaCard.hidden = !prefs.shadeShowQuickRow;
    __weak typeof(self) weakSelf = self;
    [CDSystemBridge fetchNowPlayingWithCompletion:^(CDNowPlayingInfo *info) {
        __strong typeof(weakSelf) s = weakSelf;
        if (s) {
            [s.mediaCard applyNowPlaying:info accentColor:accent inactiveColor:inactive];
        }
    }];
}

@end
