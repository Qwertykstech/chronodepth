#import "CDShadeDialogs.h"
#import "CDSystemBridge.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

// ============================================================================
// Android 16 Interactive Flashlight Beam Slider (Exact match to Image 2!)
// ============================================================================

@interface CDFlashlightBeamControl : UIControl
@property (nonatomic, assign) CGFloat level; // 0.0 .. 1.0
@property (nonatomic, assign) BOOL warmMode; // YES = warm yellow amber, NO = cool white
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, strong) UIColor *cardBgColor;
@property (nonatomic, copy) void (^onLevelChanged)(CGFloat level);
@property (nonatomic, copy) void (^onWarmModeToggled)(BOOL warmMode);
@property (nonatomic, assign) NSInteger lastHapticNotch;
@property (nonatomic, assign) BOOL touchStartedOnIcon;
@end

@implementation CDFlashlightBeamControl

- (instancetype)initWithAccent:(UIColor *)accent cardBg:(UIColor *)cardBg {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.contentMode = UIViewContentModeRedraw;
        _accentColor = accent;
        _cardBgColor = cardBg;
        _level = 0.75;
        _warmMode = NO;
        _lastHapticNotch = 3;
        [self.heightAnchor constraintEqualToConstant:220.0].active = YES;
    }
    return self;
}

- (void)setLevel:(CGFloat)level {
    _level = MAX(0.0, MIN(1.0, level));
    [self setNeedsDisplay];
}

- (void)setWarmMode:(BOOL)warmMode {
    _warmMode = warmMode;
    [self setNeedsDisplay];
}

- (void)_updateWithTouch:(UITouch *)touch {
    CGFloat y = [touch locationInView:self].y;
    CGFloat minY = 28.0;
    CGFloat maxY = 136.0;
    CGFloat norm = 1.0 - ((y - minY) / (maxY - minY));
    norm = MAX(0.0, MIN(1.0, norm));
    self.level = norm;

    NSInteger notch = (NSInteger)llround(norm * 4.0);
    if (notch != self.lastHapticNotch) {
        self.lastHapticNotch = notch;
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
        [gen impactOccurred];
    }

    if (self.onLevelChanged) self.onLevelChanged(self.level);
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGPoint pt = [touch locationInView:self];
    CGFloat cx = CGRectGetWidth(self.bounds) * 0.5;
    // Tap directly on the flashlight icon at the bottom (y >= 145) switches Warm Yellow <-> Cool White!
    if (pt.y >= 144.0 && fabs(pt.x - cx) <= 44.0) {
        self.touchStartedOnIcon = YES;
        self.warmMode = !self.warmMode;
        UIImpactFeedbackGenerator *gen = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [gen impactOccurred];
        if (self.onWarmModeToggled) self.onWarmModeToggled(self.warmMode);
        return NO;
    }
    self.touchStartedOnIcon = NO;
    [self _updateWithTouch:touch];
    return YES;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (self.touchStartedOnIcon) return NO;
    [self _updateWithTouch:touch];
    return YES;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGFloat W = CGRectGetWidth(self.bounds);
    CGFloat cx = W * 0.5;

    // Beam color reflects active color mode: Warm Golden-Yellow vs Crisp Cool-White!
    UIColor *activeTint = self.warmMode
        ? [UIColor colorWithRed:1.00 green:0.74 blue:0.28 alpha:1.0]
        : [UIColor colorWithRed:0.94 green:0.96 blue:1.00 alpha:1.0];

    CGFloat r = 0.96, g = 0.76, b = 0.62, a = 1.0;
    [activeTint getRed:&r green:&g blue:&b alpha:&a];

    // Coordinates matching Image 2 proportions
    CGFloat torchTopY = 152.0;
    CGFloat beamBaseY = 140.0;
    CGFloat minBarY = 28.0;
    CGFloat maxBarY = 130.0;
    CGFloat barY = maxBarY - (maxBarY - minBarY) * self.level;

    CGFloat baseHalfW = 14.0;
    CGFloat topHalfW = 18.0 + 20.0 * self.level;

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();

    if (self.level > 0.02) {
        // 1. Soft fading light spill cone ABOVE the horizontal bar (just like Image 2!)
        CGFloat spillH = 44.0 * (0.5 + 0.5 * self.level);
        CGFloat spillTopY = MAX(2.0, barY - spillH);
        CGFloat spillTopHalfW = topHalfW + 10.0;

        UIBezierPath *spillPath = [UIBezierPath bezierPath];
        [spillPath moveToPoint:CGPointMake(cx - topHalfW, barY)];
        [spillPath addLineToPoint:CGPointMake(cx - spillTopHalfW, spillTopY)];
        [spillPath addLineToPoint:CGPointMake(cx + spillTopHalfW, spillTopY)];
        [spillPath addLineToPoint:CGPointMake(cx + topHalfW, barY)];
        [spillPath closePath];

        CGContextSaveGState(ctx);
        [spillPath addClip];
        NSArray *spillColors = @[
            (__bridge id)[UIColor colorWithRed:r green:g blue:b alpha:0.32].CGColor,
            (__bridge id)[UIColor colorWithRed:r green:g blue:b alpha:0.0].CGColor
        ];
        CGGradientRef spillGrad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)spillColors, NULL);
        if (spillGrad) {
            CGContextDrawLinearGradient(ctx, spillGrad, CGPointMake(cx, barY), CGPointMake(cx, spillTopY), 0);
            CGGradientRelease(spillGrad);
        }
        CGContextRestoreGState(ctx);

        // 2. Main glowing solid cone beam from flashlight head up to barY
        UIBezierPath *beamPath = [UIBezierPath bezierPath];
        [beamPath moveToPoint:CGPointMake(cx - topHalfW, barY)];
        [beamPath addLineToPoint:CGPointMake(cx + topHalfW, barY)];
        [beamPath addLineToPoint:CGPointMake(cx + baseHalfW, beamBaseY - 12.0)];
        [beamPath addQuadCurveToPoint:CGPointMake(cx, beamBaseY) controlPoint:CGPointMake(cx + baseHalfW, beamBaseY)];
        [beamPath addQuadCurveToPoint:CGPointMake(cx - baseHalfW, beamBaseY - 12.0) controlPoint:CGPointMake(cx - baseHalfW, beamBaseY)];
        [beamPath closePath];

        CGContextSaveGState(ctx);
        [beamPath addClip];
        NSArray *beamColors = @[
            (__bridge id)[UIColor colorWithRed:r green:g blue:b alpha:0.55].CGColor,
            (__bridge id)[UIColor colorWithRed:r green:g blue:b alpha:0.96].CGColor
        ];
        CGGradientRef beamGrad = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)beamColors, NULL);
        if (beamGrad) {
            CGContextDrawLinearGradient(ctx, beamGrad, CGPointMake(cx, barY), CGPointMake(cx, beamBaseY), 0);
            CGGradientRelease(beamGrad);
        }
        CGContextRestoreGState(ctx);
    }

    CGColorSpaceRelease(cs);

    // 3. Horizontal pill slider bar across barY
    CGFloat barW = 104.0;
    CGFloat barH = 5.5;
    UIBezierPath *barPill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - barW * 0.5, barY - barH * 0.5, barW, barH)
                                                       cornerRadius:barH * 0.5];
    [activeTint setFill];
    [barPill fill];

    // 4. Crisp vector flashlight silhouette below beam (tap to switch Yellow <-> White!)
    UIColor *torchColor = (self.level > 0.02)
        ? activeTint
        : [activeTint colorWithAlphaComponent:0.45];
    [torchColor setFill];

    // Top lens rim cap
    UIBezierPath *cap = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - 14.5, torchTopY, 29.0, 7.0) cornerRadius:3.0];
    [cap fill];

    // Tapered collar + handle body
    UIBezierPath *body = [UIBezierPath bezierPath];
    [body moveToPoint:CGPointMake(cx - 14.5, torchTopY + 10.0)];
    [body addLineToPoint:CGPointMake(cx + 14.5, torchTopY + 10.0)];
    [body addLineToPoint:CGPointMake(cx + 10.0, torchTopY + 18.0)];
    [body addLineToPoint:CGPointMake(cx + 10.0, torchTopY + 46.0)];
    [body addArcWithCenter:CGPointMake(cx + 5.0, torchTopY + 46.0) radius:5.0 startAngle:0 endAngle:(CGFloat)M_PI_2 clockwise:YES];
    [body addLineToPoint:CGPointMake(cx - 5.0, torchTopY + 51.0)];
    [body addArcWithCenter:CGPointMake(cx - 5.0, torchTopY + 46.0) radius:5.0 startAngle:(CGFloat)M_PI_2 endAngle:(CGFloat)M_PI clockwise:YES];
    [body addLineToPoint:CGPointMake(cx - 10.0, torchTopY + 18.0)];
    [body closePath];
    [body fill];

    // Dark power button dot in the middle of the flashlight handle
    [self.cardBgColor setFill];
    UIBezierPath *dot = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(cx - 3.5, torchTopY + 26.0, 7.0, 7.0)];
    [dot fill];
}

@end

@interface CDShadeDialogOverlay ()
@property (nonatomic, assign) CDShadeDialogType dialogType;
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, strong) UIColor *cardBgColor;
@property (nonatomic, strong) UIColor *rowCardBgColor;
@property (nonatomic, strong) UIColor *connectedCardColor;
@property (nonatomic, strong) UIColor *darkInkColor;
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UIView *dialogCard;
@property (nonatomic, strong) UIStackView *bodyStack;
@property (nonatomic, strong) UIView *scanBarTrack;
@property (nonatomic, strong) UIView *scanBarThumb;
@property (nonatomic, strong) NSArray<CDBluetoothDeviceInfo *> *btDevices;
@property (nonatomic, strong) CDFlashlightBeamControl *beamControl;
@property (nonatomic, strong) UILabel *flashlightModeLabel;
@property (nonatomic, assign) BOOL wifiShowAllExpanded;
@end

@implementation CDShadeDialogOverlay

+ (instancetype)presentDialogOfType:(CDShadeDialogType)type
                             inView:(UIView *)hostView
                        accentColor:(UIColor *)accentColor
                         isWarmTone:(BOOL)isWarmTone {
    CDShadeDialogOverlay *overlay = [[CDShadeDialogOverlay alloc] initWithFrame:hostView.bounds
                                                                           type:type
                                                                    accentColor:accentColor
                                                                     isWarmTone:isWarmTone];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [hostView addSubview:overlay];
    [overlay _animateIn];
    return overlay;
}

- (instancetype)initWithFrame:(CGRect)frame
                         type:(CDShadeDialogType)type
                  accentColor:(UIColor *)accentColor
                   isWarmTone:(BOOL)isWarmTone {
    self = [super initWithFrame:frame];
    if (self) {
        _dialogType = type;
        _accentColor = accentColor ?: [UIColor colorWithRed:0.96 green:0.76 blue:0.62 alpha:1.0];
        _darkInkColor = [UIColor colorWithRed:0.20 green:0.13 blue:0.09 alpha:1.0];

        if (isWarmTone) {
            _cardBgColor = [UIColor colorWithRed:0.19 green:0.15 blue:0.13 alpha:1.0];
            _rowCardBgColor = [UIColor colorWithRed:0.15 green:0.12 blue:0.10 alpha:1.0];
            _connectedCardColor = [UIColor colorWithRed:0.42 green:0.27 blue:0.16 alpha:1.0];
        } else {
            _cardBgColor = [UIColor colorWithRed:0.15 green:0.16 blue:0.20 alpha:1.0];
            _rowCardBgColor = [UIColor colorWithRed:0.11 green:0.12 blue:0.16 alpha:1.0];
            _connectedCardColor = [UIColor colorWithRed:0.24 green:0.28 blue:0.44 alpha:1.0];
        }

        [self _buildShell];
        [self _populateBody];
    }
    return self;
}

- (void)_buildShell {
    self.dimView = [[UIView alloc] initWithFrame:self.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.58];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissAnimated)];
    [self.dimView addGestureRecognizer:tap];
    [self addSubview:self.dimView];

    self.dialogCard = [[UIView alloc] init];
    self.dialogCard.backgroundColor = self.cardBgColor;
    self.dialogCard.layer.cornerRadius = 28.0;
    self.dialogCard.layer.masksToBounds = YES;
    self.dialogCard.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:self.dialogCard];

    self.bodyStack = [[UIStackView alloc] init];
    self.bodyStack.axis = UILayoutConstraintAxisVertical;
    self.bodyStack.spacing = 12.0;
    self.bodyStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.dialogCard addSubview:self.bodyStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.dialogCard.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [self.dialogCard.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
        [self.dialogCard.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16.0],

        [self.bodyStack.topAnchor constraintEqualToAnchor:self.dialogCard.topAnchor constant:24.0],
        [self.bodyStack.leadingAnchor constraintEqualToAnchor:self.dialogCard.leadingAnchor constant:20.0],
        [self.bodyStack.trailingAnchor constraintEqualToAnchor:self.dialogCard.trailingAnchor constant:-20.0],
        [self.bodyStack.bottomAnchor constraintEqualToAnchor:self.dialogCard.bottomAnchor constant:-20.0]
    ]];
}

#pragma mark - UI Building Helpers (Exact Android 16 Material 3 Style!)

- (void)_addHeaderTitle:(NSString *)title subtitle:(NSString *)subtitle withScanBar:(BOOL)showScan {
    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = title;
    tLbl.textColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    tLbl.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightRegular];
    tLbl.textAlignment = NSTextAlignmentCenter;
    [self.bodyStack addArrangedSubview:tLbl];

    if (subtitle.length > 0) {
        UILabel *sLbl = [[UILabel alloc] init];
        sLbl.text = subtitle;
        sLbl.textColor = [UIColor colorWithWhite:0.74 alpha:1.0];
        sLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
        sLbl.textAlignment = NSTextAlignmentCenter;
        sLbl.numberOfLines = 2;
        [self.bodyStack addArrangedSubview:sLbl];
    }

    if (showScan) {
        UIView *wrap = [[UIView alloc] init];
        wrap.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap.heightAnchor constraintEqualToConstant:10.0].active = YES;

        self.scanBarTrack = [[UIView alloc] init];
        self.scanBarTrack.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.65];
        self.scanBarTrack.layer.cornerRadius = 2.0;
        self.scanBarTrack.clipsToBounds = YES;
        self.scanBarTrack.translatesAutoresizingMaskIntoConstraints = NO;
        [wrap addSubview:self.scanBarTrack];

        self.scanBarThumb = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 56.0, 4.0)];
        self.scanBarThumb.backgroundColor = self.accentColor;
        self.scanBarThumb.layer.cornerRadius = 2.0;
        [self.scanBarTrack addSubview:self.scanBarThumb];

        [NSLayoutConstraint activateConstraints:@[
            [self.scanBarTrack.centerXAnchor constraintEqualToAnchor:wrap.centerXAnchor],
            [self.scanBarTrack.centerYAnchor constraintEqualToAnchor:wrap.centerYAnchor],
            [self.scanBarTrack.widthAnchor constraintEqualToConstant:140.0],
            [self.scanBarTrack.heightAnchor constraintEqualToConstant:4.0]
        ]];
        [self.bodyStack addArrangedSubview:wrap];
        [self _startScanBarAnimation];
    }
}

- (void)_startScanBarAnimation {
    if (!self.scanBarThumb) return;
    self.scanBarThumb.frame = CGRectMake(-56.0, 0, 56.0, 4.0);
    [UIView animateWithDuration:1.35 delay:0.0 options:(UIViewAnimationOptionRepeat | UIViewAnimationOptionCurveEaseInOut) animations:^{
        self.scanBarThumb.frame = CGRectMake(140.0, 0, 56.0, 4.0);
    } completion:nil];
}

- (UIView *)_makeToggleRowWithIcon:(NSString *)iconName
                             title:(NSString *)title
                          subtitle:(NSString *)subtitle
                              isOn:(BOOL)isOn
                           enabled:(BOOL)enabled
                            action:(SEL)action {
    UIView *row = [[UIView alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.alpha = enabled ? 1.0 : 0.45;
    [row.heightAnchor constraintEqualToConstant:52.0].active = YES;

    UIView *leftAnchorView = row;
    if (iconName.length > 0) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:18.0 weight:UIImageSymbolWeightMedium];
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName withConfiguration:cfg]];
        iv.tintColor = [UIColor colorWithWhite:0.75 alpha:1.0];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:iv];
        [NSLayoutConstraint activateConstraints:@[
            [iv.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:4.0],
            [iv.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
            [iv.widthAnchor constraintEqualToConstant:24.0],
            [iv.heightAnchor constraintEqualToConstant:24.0]
        ]];
        leftAnchorView = iv;
    }

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = title;
    tLbl.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
    tLbl.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:tLbl];

    UISwitch *sw = [[UISwitch alloc] init];
    sw.on = isOn;
    sw.enabled = enabled;
    sw.onTintColor = self.accentColor;
    sw.thumbTintColor = isOn ? self.darkInkColor : [UIColor colorWithWhite:0.80 alpha:1.0];
    sw.translatesAutoresizingMaskIntoConstraints = NO;
    [sw addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    [row addSubview:sw];

    NSLayoutConstraint *lead = (leftAnchorView == row)
        ? [tLbl.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:4.0]
        : [tLbl.leadingAnchor constraintEqualToAnchor:leftAnchorView.trailingAnchor constant:16.0];

    [NSLayoutConstraint activateConstraints:@[
        lead,
        [tLbl.trailingAnchor constraintLessThanOrEqualToAnchor:sw.leadingAnchor constant:-12.0],
        [sw.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [sw.centerYAnchor constraintEqualToAnchor:row.centerYAnchor]
    ]];

    if (subtitle.length > 0) {
        UILabel *sLbl = [[UILabel alloc] init];
        sLbl.text = subtitle;
        sLbl.textColor = [UIColor colorWithWhite:0.68 alpha:1.0];
        sLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        sLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [row addSubview:sLbl];
        [NSLayoutConstraint activateConstraints:@[
            [tLbl.bottomAnchor constraintEqualToAnchor:row.centerYAnchor constant:-1.0],
            [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
            [sLbl.topAnchor constraintEqualToAnchor:row.centerYAnchor constant:1.0]
        ]];
    } else {
        [tLbl.centerYAnchor constraintEqualToAnchor:row.centerYAnchor].active = YES;
    }

    return row;
}

- (void)_addFooterWithLeftTitle:(NSString *)leftTitle leftAction:(SEL)leftAction {
    UIView *footer = [[UIView alloc] init];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [footer.heightAnchor constraintEqualToConstant:44.0].active = YES;

    if (leftTitle.length > 0) {
        UIButton *leftBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [leftBtn setTitle:[NSString stringWithFormat:@"   %@   ", leftTitle] forState:UIControlStateNormal];
        [leftBtn setTitleColor:self.accentColor forState:UIControlStateNormal];
        leftBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        leftBtn.layer.cornerRadius = 21.0;
        leftBtn.layer.borderWidth = 1.2;
        leftBtn.layer.borderColor = [self.accentColor colorWithAlphaComponent:0.75].CGColor;
        leftBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [leftBtn addTarget:self action:leftAction forControlEvents:UIControlEventTouchUpInside];
        [footer addSubview:leftBtn];
        [NSLayoutConstraint activateConstraints:@[
            [leftBtn.leadingAnchor constraintEqualToAnchor:footer.leadingAnchor],
            [leftBtn.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
            [leftBtn.heightAnchor constraintEqualToConstant:42.0]
        ]];
    }

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [doneBtn setTitle:@"    Готово    " forState:UIControlStateNormal];
    [doneBtn setTitleColor:self.darkInkColor forState:UIControlStateNormal];
    doneBtn.backgroundColor = self.accentColor;
    doneBtn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
    doneBtn.layer.cornerRadius = 21.0;
    doneBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [doneBtn addTarget:self action:@selector(dismissAnimated) forControlEvents:UIControlEventTouchUpInside];
    [footer addSubview:doneBtn];

    [NSLayoutConstraint activateConstraints:@[
        [doneBtn.trailingAnchor constraintEqualToAnchor:footer.trailingAnchor],
        [doneBtn.centerYAnchor constraintEqualToAnchor:footer.centerYAnchor],
        [doneBtn.heightAnchor constraintEqualToConstant:42.0]
    ]];

    [self.bodyStack addArrangedSubview:footer];
}

#pragma mark - Populate Specific Dialogs (Photos 1, 2, 3!)

- (void)_populateBody {
    for (UIView *v in [self.bodyStack.arrangedSubviews copy]) {
        [self.bodyStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    switch (self.dialogType) {
        case CDShadeDialogTypeInternet:
            [self _buildInternetDialog];
            break;
        case CDShadeDialogTypeBluetooth:
            [self _buildBluetoothDialog];
            break;
        case CDShadeDialogTypeModes:
            [self _buildModesDialog];
            break;
        case CDShadeDialogTypeFlashlight:
            [self _buildFlashlightDialog];
            break;
        case CDShadeDialogTypePower:
            [self _buildPowerDialog];
            break;
    }
}

/// Photo 1: Интернет Dialog (with SIM card check + expandable "Показать все" Wi-Fi list!)
- (void)_buildInternetDialog {
    [self _addHeaderTitle:@"Интернет"
                 subtitle:@"Чтобы подключиться к сети, нажмите на её название."
              withScanBar:YES];

    BOOL hasSIM = [CDSystemBridge hasSIMCard];
    NSString *carrier = hasSIM ? [CDSystemBridge carrierDisplayName] : @"Нет SIM-карты";
    BOOL cellOn = hasSIM && [CDSystemBridge isCellularDataEnabled];
    NSString *cellSub = hasSIM ? (cellOn ? @"LTE" : @"Отключено") : @"Недоступно";
    [self.bodyStack addArrangedSubview:[self _makeToggleRowWithIcon:(hasSIM ? @"cellularbars" : @"simcard")
                                                              title:carrier
                                                           subtitle:cellSub
                                                               isOn:cellOn
                                                            enabled:hasSIM
                                                             action:@selector(_cellSwitchChanged:)]];

    NSString *ssid = nil;
    BOOL wifiOn = [CDSystemBridge isWiFiEnabled:&ssid];
    [self.bodyStack addArrangedSubview:[self _makeToggleRowWithIcon:nil
                                                              title:@"Wi-Fi"
                                                           subtitle:nil
                                                               isOn:wifiOn
                                                            enabled:YES
                                                             action:@selector(_wifiSwitchChanged:)]];

    // Connected Wi-Fi Highlight Capsule
    if (wifiOn && ssid.length > 0) {
        UIControl *connCard = [[UIControl alloc] init];
        connCard.backgroundColor = self.connectedCardColor;
        connCard.layer.cornerRadius = 32.0;
        connCard.translatesAutoresizingMaskIntoConstraints = NO;
        [connCard.heightAnchor constraintEqualToConstant:66.0].active = YES;
        [connCard addTarget:self action:@selector(_openWiFiSettings) forControlEvents:UIControlEventTouchUpInside];

        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightSemibold];
        UIImageView *wifiIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"wifi" withConfiguration:cfg]];
        wifiIv.tintColor = [UIColor colorWithWhite:0.96 alpha:1.0];
        wifiIv.translatesAutoresizingMaskIntoConstraints = NO;
        [connCard addSubview:wifiIv];

        UILabel *nameLbl = [[UILabel alloc] init];
        nameLbl.text = ssid;
        nameLbl.textColor = [UIColor whiteColor];
        nameLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
        nameLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [connCard addSubview:nameLbl];

        UILabel *subLbl = [[UILabel alloc] init];
        subLbl.text = @"Подключено";
        subLbl.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.82];
        subLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        subLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [connCard addSubview:subLbl];

        UIImageView *gearIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"gearshape" withConfiguration:cfg]];
        gearIv.tintColor = [[UIColor whiteColor] colorWithAlphaComponent:0.90];
        gearIv.translatesAutoresizingMaskIntoConstraints = NO;
        [connCard addSubview:gearIv];

        [NSLayoutConstraint activateConstraints:@[
            [wifiIv.leadingAnchor constraintEqualToAnchor:connCard.leadingAnchor constant:20.0],
            [wifiIv.centerYAnchor constraintEqualToAnchor:connCard.centerYAnchor],
            [nameLbl.leadingAnchor constraintEqualToAnchor:wifiIv.trailingAnchor constant:16.0],
            [nameLbl.bottomAnchor constraintEqualToAnchor:connCard.centerYAnchor constant:-1.0],
            [nameLbl.trailingAnchor constraintLessThanOrEqualToAnchor:gearIv.leadingAnchor constant:-10.0],
            [subLbl.leadingAnchor constraintEqualToAnchor:nameLbl.leadingAnchor],
            [subLbl.topAnchor constraintEqualToAnchor:connCard.centerYAnchor constant:1.0],
            [gearIv.trailingAnchor constraintEqualToAnchor:connCard.trailingAnchor constant:-20.0],
            [gearIv.centerYAnchor constraintEqualToAnchor:connCard.centerYAnchor]
        ]];
        [self.bodyStack addArrangedSubview:connCard];
    }

    // Known / saved Wi-Fi networks list — expands into scrollable full list when "Показать все" is tapped!
    if (wifiOn) {
        NSArray<NSString *> *known = [CDSystemBridge knownWiFiNetworkNames];
        if (self.wifiShowAllExpanded && known.count > 0) {
            UIScrollView *netScroll = [[UIScrollView alloc] init];
            netScroll.translatesAutoresizingMaskIntoConstraints = NO;
            CGFloat listH = MIN(220.0, (CGFloat)known.count * 44.0);
            [netScroll.heightAnchor constraintEqualToConstant:listH].active = YES;

            UIStackView *netStack = [[UIStackView alloc] init];
            netStack.axis = UILayoutConstraintAxisVertical;
            netStack.spacing = 2.0;
            netStack.translatesAutoresizingMaskIntoConstraints = NO;
            [netScroll addSubview:netStack];
            [NSLayoutConstraint activateConstraints:@[
                [netStack.topAnchor constraintEqualToAnchor:netScroll.topAnchor],
                [netStack.leadingAnchor constraintEqualToAnchor:netScroll.leadingAnchor],
                [netStack.trailingAnchor constraintEqualToAnchor:netScroll.trailingAnchor],
                [netStack.bottomAnchor constraintEqualToAnchor:netScroll.bottomAnchor],
                [netStack.widthAnchor constraintEqualToAnchor:netScroll.widthAnchor]
            ]];

            for (NSString *netName in known) {
                [netStack addArrangedSubview:[self _makeSimpleActionRowWithLeftIcon:@"wifi"
                                                                              title:netName
                                                                          rightIcon:@"lock"
                                                                             action:@selector(_openWiFiSettings)]];
            }
            [self.bodyStack addArrangedSubview:netScroll];

            [self.bodyStack addArrangedSubview:[self _makeSimpleActionRowWithLeftIcon:@"chevron.up"
                                                                                title:@"Свернуть список"
                                                                            rightIcon:nil
                                                                               action:@selector(_toggleShowAllWiFi)]];
        } else {
            NSUInteger shown = MIN((NSUInteger)2, known.count);
            for (NSUInteger i = 0; i < shown; i++) {
                [self.bodyStack addArrangedSubview:[self _makeSimpleActionRowWithLeftIcon:@"wifi"
                                                                                    title:known[i]
                                                                                rightIcon:@"lock"
                                                                                   action:@selector(_openWiFiSettings)]];
            }
            NSString *showAllTitle = (known.count > 2)
                ? [NSString stringWithFormat:@"Показать все (%lu)", (unsigned long)known.count]
                : @"Показать все";
            SEL showAllSel = (known.count > 2) ? @selector(_toggleShowAllWiFi) : @selector(_openWiFiSettings);
            [self.bodyStack addArrangedSubview:[self _makeSimpleActionRowWithLeftIcon:@"chevron.right"
                                                                                title:showAllTitle
                                                                            rightIcon:nil
                                                                               action:showAllSel]];
        }
    }

    [self _addFooterWithLeftTitle:@"Настройки Wi-Fi" leftAction:@selector(_openWiFiSettings)];
}

- (void)_toggleShowAllWiFi {
    self.wifiShowAllExpanded = !self.wifiShowAllExpanded;
    [UIView animateWithDuration:0.24 animations:^{
        [self _populateBody];
        [self layoutIfNeeded];
    }];
}

/// Photo 2: Bluetooth Dialog (with real paired/connected devices!)
- (void)_buildBluetoothDialog {
    [self _addHeaderTitle:@"Bluetooth"
                 subtitle:@"Нажмите, чтобы подключить или отключить устройство."
              withScanBar:YES];

    BOOL btOn = [CDSystemBridge isBluetoothEnabled];
    [self.bodyStack addArrangedSubview:[self _makeToggleRowWithIcon:nil
                                                              title:@"Использовать Bluetooth"
                                                           subtitle:nil
                                                               isOn:btOn
                                                            enabled:YES
                                                             action:@selector(_btSwitchChanged:)]];

    if (btOn) {
        self.btDevices = [CDSystemBridge pairedBluetoothDevices];
        NSUInteger shown = MIN((NSUInteger)4, self.btDevices.count);
        for (NSUInteger i = 0; i < shown; i++) {
            CDBluetoothDeviceInfo *dev = self.btDevices[i];
            UIControl *devRow = [[UIControl alloc] init];
            devRow.tag = (NSInteger)i;
            devRow.translatesAutoresizingMaskIntoConstraints = NO;
            [devRow.heightAnchor constraintEqualToConstant:58.0].active = YES;
            [devRow addTarget:self action:@selector(_btDeviceRowTapped:) forControlEvents:UIControlEventTouchUpInside];

            UIView *badge = [[UIView alloc] init];
            badge.backgroundColor = dev.connected ? self.accentColor : [UIColor colorWithWhite:0.92 alpha:1.0];
            badge.layer.cornerRadius = 18.0;
            badge.userInteractionEnabled = NO;
            badge.translatesAutoresizingMaskIntoConstraints = NO;
            [devRow addSubview:badge];

            UIImageSymbolConfiguration *icfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
            NSString *sym = [dev.name.lowercaseString containsString:@"buds"] || [dev.name.lowercaseString containsString:@"pods"]
                ? @"airpodspro" : @"wave.3.right";
            UIImageView *devIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:sym withConfiguration:icfg]];
            devIv.tintColor = self.darkInkColor;
            devIv.contentMode = UIViewContentModeScaleAspectFit;
            devIv.translatesAutoresizingMaskIntoConstraints = NO;
            [badge addSubview:devIv];

            UILabel *nLbl = [[UILabel alloc] init];
            nLbl.text = dev.name;
            nLbl.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
            nLbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
            nLbl.userInteractionEnabled = NO;
            nLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [devRow addSubview:nLbl];

            UILabel *sLbl = [[UILabel alloc] init];
            sLbl.text = dev.connected ? @"Подключено" : @"Сохранено";
            sLbl.textColor = dev.connected ? self.accentColor : [UIColor colorWithWhite:0.65 alpha:1.0];
            sLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
            sLbl.userInteractionEnabled = NO;
            sLbl.translatesAutoresizingMaskIntoConstraints = NO;
            [devRow addSubview:sLbl];

            UIButton *gearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
            [gearBtn setImage:[UIImage systemImageNamed:@"gearshape" withConfiguration:icfg] forState:UIControlStateNormal];
            gearBtn.tintColor = [UIColor colorWithWhite:0.80 alpha:1.0];
            gearBtn.translatesAutoresizingMaskIntoConstraints = NO;
            [gearBtn addTarget:self action:@selector(_openBTSettings) forControlEvents:UIControlEventTouchUpInside];
            [devRow addSubview:gearBtn];

            [NSLayoutConstraint activateConstraints:@[
                [badge.leadingAnchor constraintEqualToAnchor:devRow.leadingAnchor constant:2.0],
                [badge.centerYAnchor constraintEqualToAnchor:devRow.centerYAnchor],
                [badge.widthAnchor constraintEqualToConstant:36.0],
                [badge.heightAnchor constraintEqualToConstant:36.0],
                [devIv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
                [devIv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],

                [nLbl.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:14.0],
                [nLbl.bottomAnchor constraintEqualToAnchor:devRow.centerYAnchor constant:-1.0],
                [nLbl.trailingAnchor constraintLessThanOrEqualToAnchor:gearBtn.leadingAnchor constant:-10.0],
                [sLbl.leadingAnchor constraintEqualToAnchor:nLbl.leadingAnchor],
                [sLbl.topAnchor constraintEqualToAnchor:devRow.centerYAnchor constant:1.0],

                [gearBtn.trailingAnchor constraintEqualToAnchor:devRow.trailingAnchor],
                [gearBtn.centerYAnchor constraintEqualToAnchor:devRow.centerYAnchor],
                [gearBtn.widthAnchor constraintEqualToConstant:36.0],
                [gearBtn.heightAnchor constraintEqualToConstant:36.0]
            ]];
            [self.bodyStack addArrangedSubview:devRow];
        }
    }

    [self.bodyStack addArrangedSubview:[self _makeSimpleActionRowWithLeftIcon:@"plus"
                                                                        title:@"Подключить устройство"
                                                                    rightIcon:nil
                                                                       action:@selector(_openBTSettings)]];

    [self _addFooterWithLeftTitle:nil leftAction:NULL];
}

/// Photo 3: Режимы Dialog (4 rounded mode cards!)
- (void)_buildModesDialog {
    [self _addHeaderTitle:@"Режимы" subtitle:nil withScanBar:NO];

    BOOL dndOn = [CDSystemBridge isDoNotDisturbEnabled];
    BOOL nightOn = [CDSystemBridge isNightShiftEnabled];
    BOOL darkOn = [CDSystemBridge isDarkModeEnabled];
    BOOL lpmOn = [CDSystemBridge isLowPowerEnabled];

    [self.bodyStack addArrangedSubview:[self _makeModeCardIcon:@"minus.circle.fill"
                                                         title:@"Не беспокоить"
                                                      subtitle:(dndOn ? @"Включено" : @"Отключено")
                                                        active:dndOn
                                                           tag:0]];
    [self.bodyStack addArrangedSubview:[self _makeModeCardIcon:@"moon.fill"
                                                         title:@"Ночной режим"
                                                      subtitle:(nightOn ? @"Включено" : @"Отключено")
                                                        active:nightOn
                                                           tag:1]];
    [self.bodyStack addArrangedSubview:[self _makeModeCardIcon:@"circle.lefthalf.filled"
                                                         title:@"Тёмная тема"
                                                      subtitle:(darkOn ? @"Включена" : @"Светлая")
                                                        active:darkOn
                                                           tag:2]];
    [self.bodyStack addArrangedSubview:[self _makeModeCardIcon:@"bolt.fill"
                                                         title:@"Энергосбережение"
                                                      subtitle:(lpmOn ? @"Включено" : @"Отключено")
                                                        active:lpmOn
                                                           tag:3]];

    [self _addFooterWithLeftTitle:@"Настройки" leftAction:@selector(_openFocusSettings)];
}

- (UIControl *)_makeModeCardIcon:(NSString *)iconName title:(NSString *)title subtitle:(NSString *)sub active:(BOOL)active tag:(NSInteger)tag {
    UIControl *card = [[UIControl alloc] init];
    card.tag = tag;
    card.backgroundColor = active ? self.connectedCardColor : self.rowCardBgColor;
    card.layer.cornerRadius = 18.0;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [card.heightAnchor constraintEqualToConstant:64.0].active = YES;
    [card addTarget:self action:@selector(_modeCardTapped:) forControlEvents:UIControlEventTouchUpInside];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20.0 weight:UIImageSymbolWeightMedium];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:iconName withConfiguration:cfg]];
    iv.tintColor = active ? self.accentColor : [UIColor colorWithWhite:0.75 alpha:1.0];
    iv.userInteractionEnabled = NO;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:iv];

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = title;
    tLbl.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
    tLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    tLbl.userInteractionEnabled = NO;
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:tLbl];

    UILabel *sLbl = [[UILabel alloc] init];
    sLbl.text = sub;
    sLbl.textColor = active ? self.accentColor : [UIColor colorWithWhite:0.65 alpha:1.0];
    sLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    sLbl.userInteractionEnabled = NO;
    sLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:sLbl];

    [NSLayoutConstraint activateConstraints:@[
        [iv.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18.0],
        [iv.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [tLbl.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:16.0],
        [tLbl.bottomAnchor constraintEqualToAnchor:card.centerYAnchor constant:-1.0],
        [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
        [sLbl.topAnchor constraintEqualToAnchor:card.centerYAnchor constant:1.0]
    ]];
    return card;
}

/// Photo 2 (User Request #2): Android 16 Interactive Flashlight Beam Dialog!
- (void)_buildFlashlightDialog {
    [self _addHeaderTitle:@"Яркость фонарика" subtitle:nil withScanBar:NO];

    // Subtle centered horizontal divider line under title (exact Image 2 look!)
    UIView *divWrap = [[UIView alloc] init];
    divWrap.translatesAutoresizingMaskIntoConstraints = NO;
    [divWrap.heightAnchor constraintEqualToConstant:8.0].active = YES;
    UIView *divLine = [[UIView alloc] init];
    divLine.backgroundColor = [UIColor colorWithWhite:0.72 alpha:0.45];
    divLine.layer.cornerRadius = 1.0;
    divLine.translatesAutoresizingMaskIntoConstraints = NO;
    [divWrap addSubview:divLine];
    [NSLayoutConstraint activateConstraints:@[
        [divLine.centerXAnchor constraintEqualToAnchor:divWrap.centerXAnchor],
        [divLine.centerYAnchor constraintEqualToAnchor:divWrap.centerYAnchor],
        [divLine.widthAnchor constraintEqualToConstant:145.0],
        [divLine.heightAnchor constraintEqualToConstant:1.8]
    ]];
    [self.bodyStack addArrangedSubview:divWrap];

    CDFlashlightBeamControl *beam = [[CDFlashlightBeamControl alloc] initWithAccent:self.accentColor cardBg:self.cardBgColor];
    NSUInteger cur = [CDSystemBridge flashlightLevel];
    beam.level = (cur > 0) ? ((CGFloat)cur / 4.0) : 0.75;
    beam.warmMode = [CDSystemBridge isFlashlightWarmMode];
    if (cur == 0) {
        [CDSystemBridge setFlashlightFloatLevel:0.75];
    }
    __weak typeof(self) weakSelf = self;
    beam.onLevelChanged = ^(CGFloat lvl) {
        [CDSystemBridge setFlashlightFloatLevel:lvl];
        __strong typeof(weakSelf) s = weakSelf;
        if (s && s.onStateChanged) s.onStateChanged();
    };
    beam.onWarmModeToggled = ^(BOOL warm) {
        [CDSystemBridge setFlashlightWarmMode:warm];
        __strong typeof(weakSelf) s = weakSelf;
        if (s) {
            s.flashlightModeLabel.text = warm
                ? @"Жёлтое свечение • Нажмите на фонарик"
                : @"Белое свечение • Нажмите на фонарик";
            s.flashlightModeLabel.textColor = warm
                ? [UIColor colorWithRed:1.0 green:0.78 blue:0.36 alpha:0.95]
                : [UIColor colorWithWhite:0.86 alpha:0.90];
            if (s.onStateChanged) s.onStateChanged();
        }
    };
    self.beamControl = beam;
    [self.bodyStack addArrangedSubview:beam];

    UILabel *modeLbl = [[UILabel alloc] init];
    modeLbl.text = beam.warmMode
        ? @"Жёлтое свечение • Нажмите на фонарик"
        : @"Белое свечение • Нажмите на фонарик";
    modeLbl.textColor = beam.warmMode
        ? [UIColor colorWithRed:1.0 green:0.78 blue:0.36 alpha:0.95]
        : [UIColor colorWithWhite:0.86 alpha:0.90];
    modeLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    modeLbl.textAlignment = NSTextAlignmentCenter;
    self.flashlightModeLabel = modeLbl;
    [self.bodyStack addArrangedSubview:modeLbl];

    [self _addFooterWithLeftTitle:@"Отключить" leftAction:@selector(_turnOffFlashlightTapped)];
}

/// Power / Respring Dialog
- (void)_buildPowerDialog {
    [self _addHeaderTitle:@"Питание" subtitle:@"Быстрые действия SpringBoard" withScanBar:NO];

    UIControl *respringCard = [self _makeModeCardIcon:@"gobackward"
                                                title:@"Respring (Перезапуск UI)"
                                             subtitle:@"Применить изменения ChronoDepth"
                                               active:YES
                                                  tag:100];
    [self.bodyStack addArrangedSubview:respringCard];

    [self _addFooterWithLeftTitle:nil leftAction:NULL];
}

- (UIButton *)_makeSimpleActionRowWithLeftIcon:(NSString *)leftIcon
                                         title:(NSString *)title
                                     rightIcon:(NSString *)rightIcon
                                        action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    [btn.heightAnchor constraintEqualToConstant:44.0].active = YES;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightMedium];
    UIImageView *lIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:leftIcon withConfiguration:cfg]];
    lIv.tintColor = [UIColor colorWithWhite:0.75 alpha:1.0];
    lIv.contentMode = UIViewContentModeScaleAspectFit;
    lIv.userInteractionEnabled = NO;
    lIv.translatesAutoresizingMaskIntoConstraints = NO;
    [btn addSubview:lIv];

    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = title;
    lbl.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    lbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
    lbl.userInteractionEnabled = NO;
    lbl.translatesAutoresizingMaskIntoConstraints = NO;
    [btn addSubview:lbl];

    [NSLayoutConstraint activateConstraints:@[
        [lIv.leadingAnchor constraintEqualToAnchor:btn.leadingAnchor constant:6.0],
        [lIv.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
        [lIv.widthAnchor constraintEqualToConstant:22.0],
        [lbl.leadingAnchor constraintEqualToAnchor:lIv.trailingAnchor constant:16.0],
        [lbl.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor]
    ]];

    if (rightIcon.length > 0) {
        UIImageView *rIv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:rightIcon withConfiguration:cfg]];
        rIv.tintColor = [UIColor colorWithWhite:0.70 alpha:1.0];
        rIv.userInteractionEnabled = NO;
        rIv.translatesAutoresizingMaskIntoConstraints = NO;
        [btn addSubview:rIv];
        [NSLayoutConstraint activateConstraints:@[
            [rIv.trailingAnchor constraintEqualToAnchor:btn.trailingAnchor constant:-6.0],
            [rIv.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
            [lbl.trailingAnchor constraintLessThanOrEqualToAnchor:rIv.leadingAnchor constant:-8.0]
        ]];
    }
    return btn;
}

#pragma mark - Actions

- (void)_notifyChangedAndReload {
    if (self.onStateChanged) self.onStateChanged();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self _populateBody];
        if (self.onStateChanged) self.onStateChanged();
    });
}

- (void)_cellSwitchChanged:(UISwitch *)s {
    [CDSystemBridge setCellularDataEnabled:s.isOn];
    [self _notifyChangedAndReload];
}

- (void)_wifiSwitchChanged:(UISwitch *)s {
    [CDSystemBridge setWiFiEnabled:s.isOn];
    [self _notifyChangedAndReload];
}

- (void)_btSwitchChanged:(UISwitch *)s {
    [CDSystemBridge setBluetoothEnabled:s.isOn];
    [self _notifyChangedAndReload];
}

- (void)_btDeviceRowTapped:(UIControl *)ctrl {
    if (ctrl.tag >= 0 && ctrl.tag < (NSInteger)self.btDevices.count) {
        [CDSystemBridge toggleBluetoothDeviceConnection:self.btDevices[(NSUInteger)ctrl.tag]];
        [self _notifyChangedAndReload];
    }
}

- (void)_modeCardTapped:(UIControl *)ctrl {
    if (ctrl.tag == 100) {
        [CDSystemBridge performRespring];
        return;
    }
    switch (ctrl.tag) {
        case 0: [CDSystemBridge setDoNotDisturbEnabled:![CDSystemBridge isDoNotDisturbEnabled]]; break;
        case 1: [CDSystemBridge setNightShiftEnabled:![CDSystemBridge isNightShiftEnabled]]; break;
        case 2: [CDSystemBridge setDarkModeEnabled:![CDSystemBridge isDarkModeEnabled]]; break;
        case 3: [CDSystemBridge setLowPowerEnabled:![CDSystemBridge isLowPowerEnabled]]; break;
        default: break;
    }
    [self _notifyChangedAndReload];
}

- (void)_turnOffFlashlightTapped {
    [CDSystemBridge setFlashlightLevel:0];
    self.beamControl.level = 0.0;
    if (self.onStateChanged) self.onStateChanged();
    [self dismissAnimated];
}

- (void)_openWiFiSettings {
    [self dismissAnimated];
    if (self.onOpenSettingsURL) self.onOpenSettingsURL(@"App-Prefs:root=WIFI");
}

- (void)_openBTSettings {
    [self dismissAnimated];
    if (self.onOpenSettingsURL) self.onOpenSettingsURL(@"App-Prefs:root=Bluetooth");
}

- (void)_openFocusSettings {
    [self dismissAnimated];
    if (self.onOpenSettingsURL) self.onOpenSettingsURL(@"App-Prefs:root=DO_NOT_DISTURB");
}

#pragma mark - Expressive Spring Present / Dismiss

- (void)_animateIn {
    self.dimView.alpha = 0.0;
    self.dialogCard.alpha = 0.0;
    self.dialogCard.transform = CGAffineTransformMakeScale(0.88, 0.88);

    [UIView animateWithDuration:0.34
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.65
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.dimView.alpha = 1.0;
        self.dialogCard.alpha = 1.0;
        self.dialogCard.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismissAnimated {
    [UIView animateWithDuration:0.20 delay:0.0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.dialogCard.alpha = 0.0;
        self.dialogCard.transform = CGAffineTransformMakeScale(0.92, 0.92);
    } completion:^(BOOL finished) {
        [self removeFromSuperview];
        if (self.onDismissed) self.onDismissed();
    }];
}

@end
