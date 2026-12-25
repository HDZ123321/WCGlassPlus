#import "WGPBackdropEngine.h"
#import "WGPCommon.h"
#import "WGPBubbleEngine.h"
#import "WGPBackupManager.h"
#import "WGPWeChatBridge.h"
#import <QuartzCore/QuartzCore.h>

static NSInteger const kWGPBackdropTag = 0x57475042;

typedef struct {
    const char *name;
    uint32_t l1, l2, l3; // Light mode gradient
    uint32_t d1, d2, d3; // Dark mode gradient
    uint32_t orbA, orbB; // Floating aurora mesh orbs
} WGPAuroraPreset;

static const WGPAuroraPreset kAuroraPresets[7] = {
    { "iOS 26 冰透液态", 0xe6f1ff, 0xf2ebff, 0xe4f7f6,  0x0e1729, 0x1a1530, 0x0c212c,  0x84c5ff, 0xd8a8ff },
    { "果冻樱花晨雾",   0xfff0f5, 0xf5ecff, 0xfff3e8,  0x26131c, 0x1e1429, 0x261b18,  0xffb2cc, 0xd9c2ff },
    { "极夜蓝紫极光",   0xdce8fa, 0xe2dcf7, 0xd2eef5,  0x081326, 0x161133, 0x072636,  0x4895ef, 0x9b5de5 },
    { "翡翠薄荷涟漪",   0xe5f7ee, 0xe5f4fb, 0xf1faea,  0x0b211b, 0x0c1e26, 0x122619,  0x66d4b3, 0x89d6f2 },
    { "落日焦糖琥珀",   0xfff1e6, 0xffe8e5, 0xfaf0dc,  0x291a10, 0x291416, 0x241d11,  0xffb784, 0xff94a1 },
    { "黑曜流体玻璃",   0xe8eaef, 0xdce1ea, 0xedf0f5,  0x0b0c10, 0x161922, 0x0d1017,  0x6b7c93, 0x9aa7b8 },
    { "莫兰迪烟灰紫",   0xefe9f2, 0xe7ecf2, 0xf2e9ee,  0x1d1624, 0x151a24, 0x21171f,  0xb8a4d4, 0x9ab0c7 },
};

static UIColor *wgpHexColor(uint32_t hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 0xFF) / 255.0
                           green:((hex >> 8)  & 0xFF) / 255.0
                            blue:( hex        & 0xFF) / 255.0
                           alpha:alpha];
}

@interface WGPAuroraContainerView : UIView
@property (nonatomic, strong) CAGradientLayer *baseGradient;
@property (nonatomic, strong) UIImageView *wallpaperView;
@property (nonatomic, strong) CALayer *orbLayerA;
@property (nonatomic, strong) CALayer *orbLayerB;
@property (nonatomic, strong) UIVisualEffectView *blurOverlay;
@property (nonatomic, strong) UIView *dimOverlay;
@property (nonatomic, assign) NSInteger presetIdx;
@property (nonatomic, assign) BOOL animateFlag;
@property (nonatomic, assign) BOOL forceDarkFlag;
@property (nonatomic, assign) BOOL useForcedDark;
- (void)applyVisualsWithBlur:(CGFloat)blur dim:(CGFloat)dim customImage:(nullable UIImage *)customImg;
- (void)setAnimationsPaused:(BOOL)paused;
@end

@implementation WGPAuroraContainerView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;

        _baseGradient = [CAGradientLayer layer];
        _baseGradient.startPoint = CGPointMake(0.0, 0.0);
        _baseGradient.endPoint = CGPointMake(1.0, 1.0);
        [self.layer addSublayer:_baseGradient];

        _orbLayerA = [CALayer layer];
        _orbLayerB = [CALayer layer];
        [self.layer addSublayer:_orbLayerA];
        [self.layer addSublayer:_orbLayerB];

        _wallpaperView = [[UIImageView alloc] initWithFrame:self.bounds];
        _wallpaperView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
        _wallpaperView.hidden = YES;
        [self addSubview:_wallpaperView];

        _blurOverlay = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial]];
        _blurOverlay.frame = self.bounds;
        _blurOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_blurOverlay];

        _dimOverlay = [[UIView alloc] initWithFrame:self.bounds];
        _dimOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dimOverlay.backgroundColor = [UIColor blackColor];
        [self addSubview:_dimOverlay];
    }
    return self;
}

- (UIImage *)radialOrbImageWithColor:(UIColor *)color {
    CGSize sz = CGSizeMake(240, 240);
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = NO;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGFloat cr = 0, cg = 0, cb = 0, ca = 0;
        [color getRed:&cr green:&cg blue:&cb alpha:&ca];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGFloat comps[] = { cr, cg, cb, ca, cr, cg, cb, ca * 0.35, cr, cg, cb, 0.0 };
        CGFloat locs[] = { 0.0, 0.48, 1.0 };
        CGGradientRef g = CGGradientCreateWithColorComponents(cs, comps, locs, 3);
        CGPoint center = CGPointMake(120, 120);
        CGContextDrawRadialGradient(ctx.CGContext, g, center, 0, center, 120, 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(cs);
    }];
}

- (void)applyVisualsWithBlur:(CGFloat)blur dim:(CGFloat)dim customImage:(nullable UIImage *)customImg {
    BOOL isDark = self.useForcedDark ? self.forceDarkFlag : (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL isCustomMode = (self.presetIdx == 7 && customImg != nil);

    if (isCustomMode) {
        self.wallpaperView.hidden = NO;
        self.wallpaperView.image = customImg;
        self.orbLayerA.hidden = YES;
        self.orbLayerB.hidden = YES;
        self.baseGradient.hidden = YES;
    } else {
        self.wallpaperView.hidden = YES;
        self.baseGradient.hidden = NO;
        self.orbLayerA.hidden = NO;
        self.orbLayerB.hidden = NO;

        NSInteger idx = MAX(0, MIN(6, self.presetIdx));
        WGPAuroraPreset p = kAuroraPresets[idx];
        UIColor *c1 = wgpHexColor(isDark ? p.d1 : p.l1, 1.0);
        UIColor *c2 = wgpHexColor(isDark ? p.d2 : p.l2, 1.0);
        UIColor *c3 = wgpHexColor(isDark ? p.d3 : p.l3, 1.0);
        self.baseGradient.colors = @[(id)c1.CGColor, (id)c2.CGColor, (id)c3.CGColor];
        self.baseGradient.locations = @[@0.0, @0.52, @1.0];

        CGFloat orbAlpha = isDark ? 0.36 : 0.42;
        self.orbLayerA.contents = (id)[self radialOrbImageWithColor:wgpHexColor(p.orbA, orbAlpha)].CGImage;
        self.orbLayerB.contents = (id)[self radialOrbImageWithColor:wgpHexColor(p.orbB, orbAlpha)].CGImage;
    }

    self.blurOverlay.alpha = MAX(0.0, MIN(1.0, blur));
    self.dimOverlay.alpha  = MAX(0.0, MIN(0.70, dim));
    [self updateOrbGeometryAndAnimation];
}

- (void)updateOrbGeometryAndAnimation {
    CGRect b = self.bounds;
    if (b.size.width < 10 || b.size.height < 10) return;

    self.baseGradient.frame = b;
    CGFloat szA = MAX(b.size.width * 0.85, 220.0);
    CGFloat szB = MAX(b.size.width * 0.78, 200.0);
    self.orbLayerA.bounds = CGRectMake(0, 0, szA, szA);
    self.orbLayerB.bounds = CGRectMake(0, 0, szB, szB);
    self.orbLayerA.position = CGPointMake(b.size.width * 0.22, b.size.height * 0.26);
    self.orbLayerB.position = CGPointMake(b.size.width * 0.78, b.size.height * 0.74);

    [self.orbLayerA removeAnimationForKey:@"wgp_driftA"];
    [self.orbLayerB removeAnimationForKey:@"wgp_driftB"];

    BOOL lowPower = [WGPCommon isLowPowerMode];
    NSProcessInfoThermalState th = [WGPCommon currentThermalState];
    BOOL canAnimate = self.animateFlag && !lowPower && th != NSProcessInfoThermalStateSerious && th != NSProcessInfoThermalStateCritical;

    if (canAnimate && !self.orbLayerA.hidden) {
        CAKeyframeAnimation *a1 = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        a1.values = @[
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.18, b.size.height * 0.24)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.76, b.size.height * 0.34)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.36, b.size.height * 0.68)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.18, b.size.height * 0.24)],
        ];
        a1.duration = 16.0;
        a1.repeatCount = HUGE_VALF;
        a1.calculationMode = kCAAnimationCubic;
        a1.removedOnCompletion = NO;
        [self.orbLayerA addAnimation:a1 forKey:@"wgp_driftA"];

        CAKeyframeAnimation *a2 = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        a2.values = @[
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.80, b.size.height * 0.74)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.24, b.size.height * 0.62)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.66, b.size.height * 0.26)],
            [NSValue valueWithCGPoint:CGPointMake(b.size.width * 0.80, b.size.height * 0.74)],
        ];
        a2.duration = 20.0;
        a2.repeatCount = HUGE_VALF;
        a2.calculationMode = kCAAnimationCubic;
        a2.removedOnCompletion = NO;
        [self.orbLayerB addAnimation:a2 forKey:@"wgp_driftB"];
    }
}

- (void)setAnimationsPaused:(BOOL)paused {
    if (paused) {
        [self.orbLayerA removeAnimationForKey:@"wgp_driftA"];
        [self.orbLayerB removeAnimationForKey:@"wgp_driftB"];
    } else {
        [self updateOrbGeometryAndAnimation];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateOrbGeometryAndAnimation];
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!self.useForcedDark && previousTraitCollection && previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
        [self applyVisualsWithBlur:self.blurOverlay.alpha dim:self.dimOverlay.alpha customImage:self.wallpaperView.image];
    }
}
#pragma clang diagnostic pop

@end

@interface WGPBackdropEngine ()
@property (nonatomic, weak, nullable) UIViewController *activeChatVC;
@property (nonatomic, strong, nullable) UIImage *cachedWallpaper;
@property (nonatomic, assign) BOOL wallpaperLoaded;
@end

@implementation WGPBackdropEngine

+ (instancetype)shared {
    static WGPBackdropEngine *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPBackdropEngine alloc] init];
    });
    return inst;
}

+ (NSArray<NSString *> *)presetNames {
    NSMutableArray<NSString *> *arr = [NSMutableArray arrayWithCapacity:8];
    for (int i = 0; i < 7; i++) {
        [arr addObject:[NSString stringWithUTF8String:kAuroraPresets[i].name]];
    }
    [arr addObject:@"本地自定义壁纸"];
    return arr;
}

+ (UIView *)createAuroraPreviewViewWithPresetIndex:(NSInteger)presetIdx
                                            isDark:(BOOL)isDark
                                           animate:(BOOL)animate
                                              blur:(CGFloat)blurAlpha
                                               dim:(CGFloat)dimAlpha {
    WGPAuroraContainerView *v = [[WGPAuroraContainerView alloc] initWithFrame:CGRectMake(0, 0, 300, 160)];
    v.presetIdx = presetIdx;
    v.animateFlag = animate;
    v.useForcedDark = YES;
    v.forceDarkFlag = isDark;
    [v applyVisualsWithBlur:blurAlpha dim:dimAlpha customImage:[[WGPBackdropEngine shared] customWallpaperImage]];
    return v;
}

#pragma mark - Custom Wallpaper Storage

- (NSString *)wallpaperPath {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"WCGlassPlus_Backdrop"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:@"wallpaper.jpg"];
}

- (BOOL)hasCustomWallpaper {
    return [[NSFileManager defaultManager] fileExistsAtPath:[self wallpaperPath]];
}

- (nullable UIImage *)customWallpaperImage {
    if (!self.wallpaperLoaded) {
        self.wallpaperLoaded = YES;
        NSData *d = [NSData dataWithContentsOfFile:[self wallpaperPath]];
        if (d.length > 0) self.cachedWallpaper = [UIImage imageWithData:d];
    }
    return self.cachedWallpaper;
}

- (BOOL)saveCustomWallpaper:(UIImage *)image error:(NSError * _Nullable * _Nullable)error {
    if (!image) return NO;
    CGFloat maxSide = 1600.0;
    CGFloat pxW = image.size.width * image.scale;
    CGFloat pxH = image.size.height * image.scale;
    UIImage *outImg = image;
    if (pxW > maxSide || pxH > maxSide || image.imageOrientation != UIImageOrientationUp) {
        CGFloat ratio = MIN(1.0, maxSide / MAX(pxW, pxH));
        CGSize sz = CGSizeMake(floor(pxW * ratio / 2.0), floor(pxH * ratio / 2.0));
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 2.0;
        fmt.opaque = YES;
        outImg = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [image drawInRect:CGRectMake(0, 0, sz.width, sz.height)];
        }];
    }
    NSData *jpg = UIImageJPEGRepresentation(outImg, 0.88);
    if (jpg.length == 0) return NO;
    BOOL ok = [jpg writeToFile:[self wallpaperPath] options:NSDataWritingAtomic error:error];
    if (ok) {
        self.cachedWallpaper = [UIImage imageWithData:jpg];
        self.wallpaperLoaded = YES;
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setInteger:7 forKey:kWGPPrefBackdropPresetIdx];
        [ud setBool:YES forKey:kWGPPrefBackdropEnabled];
        [ud synchronize];
        [self refreshActiveBackdrop];
    }
    return ok;
}

- (BOOL)importCustomWallpaperFromURL:(NSURL *)fileURL error:(NSError * _Nullable * _Nullable)error {
    BOOL acc = [fileURL startAccessingSecurityScopedResource];
    NSData *d = [NSData dataWithContentsOfURL:fileURL options:0 error:error];
    if (acc) [fileURL stopAccessingSecurityScopedResource];
    if (d.length == 0) return NO;
    UIImage *img = [UIImage imageWithData:d];
    if (!img) return NO;
    return [self saveCustomWallpaper:img error:error];
}

- (void)removeCustomWallpaper {
    [[NSFileManager defaultManager] removeItemAtPath:[self wallpaperPath] error:nil];
    self.cachedWallpaper = nil;
    if ([WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0] == 7) {
        [[NSUserDefaults standardUserDefaults] setInteger:0 forKey:kWGPPrefBackdropPresetIdx];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
    [self refreshActiveBackdrop];
}

#pragma mark - Attach to Chat VC

static void wgpMakeChatTableTransparent(UIView *root, BOOL transparent) {
    for (UIView *sub in root.subviews) {
        if ([sub isKindOfClass:[UITableView class]]) {
            UITableView *tv = (UITableView *)sub;
            if (transparent) {
                tv.backgroundColor = [UIColor clearColor];
                if (tv.backgroundView) tv.backgroundView.hidden = YES;
            } else {
                if (tv.backgroundView) tv.backgroundView.hidden = NO;
            }
            return;
        }
        wgpMakeChatTableTransparent(sub, transparent);
    }
}

- (void)attachToChatViewController:(nullable UIViewController *)chatVC {
    if (!chatVC || !chatVC.isViewLoaded) return;
    self.activeChatVC = chatVC;

    BOOL globalEnabled = [WGPCommon boolForKey:kWGPPrefBackdropEnabled defaultValue:NO];
    BOOL stealth = [[WGPBackupManager shared] isStealthModeActive];
    NSString *chatID = [WGPWeChatBridge chatIDForViewController:chatVC];
    NSDictionary *ovr = [[WGPBubbleEngine shared] themeOverrideForChatID:chatID];
    BOOL forceNative = [ovr[@"forceNative"] boolValue];

    NSInteger presetIdx = [WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0];
    BOOL hasPerChatBackdrop = (ovr && !forceNative && [ovr[@"backdropPresetIdx"] isKindOfClass:[NSNumber class]] && [ovr[@"backdropPresetIdx"] integerValue] >= 0);
    if (hasPerChatBackdrop) {
        presetIdx = [ovr[@"backdropPresetIdx"] integerValue];
    }

    UIView *existing = [chatVC.view viewWithTag:kWGPBackdropTag];
    if (stealth || forceNative || (!globalEnabled && !hasPerChatBackdrop)) {
        if (existing) [existing removeFromSuperview];
        wgpMakeChatTableTransparent(chatVC.view, NO);
        return;
    }

    WGPAuroraContainerView *aurora = [existing isKindOfClass:[WGPAuroraContainerView class]]
        ? (WGPAuroraContainerView *)existing
        : nil;
    if (!aurora) {
        aurora = [[WGPAuroraContainerView alloc] initWithFrame:chatVC.view.bounds];
        aurora.tag = kWGPBackdropTag;
        aurora.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [chatVC.view insertSubview:aurora atIndex:0];
    }
    aurora.frame = chatVC.view.bounds;
    aurora.presetIdx = presetIdx;
    aurora.animateFlag = [WGPCommon boolForKey:kWGPPrefBackdropAnimate defaultValue:YES];
    aurora.useForcedDark = NO;
    CGFloat blur = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBackdropBlur defaultValue:0.25];
    CGFloat dim  = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBackdropDim defaultValue:0.12];
    [aurora applyVisualsWithBlur:blur dim:dim customImage:[self customWallpaperImage]];

    wgpMakeChatTableTransparent(chatVC.view, YES);
}

- (void)detachFromChatViewController:(nullable UIViewController *)chatVC {
    if (!chatVC || !chatVC.isViewLoaded) return;
    UIView *v = [chatVC.view viewWithTag:kWGPBackdropTag];
    if ([v isKindOfClass:[WGPAuroraContainerView class]]) {
        [(WGPAuroraContainerView *)v setAnimationsPaused:YES];
    }
}

- (void)refreshActiveBackdrop {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = self.activeChatVC ?: [WGPWeChatBridge currentChatViewController];
        if (vc) [self attachToChatViewController:vc];
    });
}

- (void)updateThermalOrPowerState {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *vc = self.activeChatVC;
        if (!vc || !vc.isViewLoaded) return;
        UIView *v = [vc.view viewWithTag:kWGPBackdropTag];
        if ([v isKindOfClass:[WGPAuroraContainerView class]]) {
            BOOL pause = [WGPCommon isLowPowerMode]
                || [WGPCommon currentThermalState] == NSProcessInfoThermalStateSerious
                || [WGPCommon currentThermalState] == NSProcessInfoThermalStateCritical;
            [(WGPAuroraContainerView *)v setAnimationsPaused:pause];
        }
    });
}

- (NSString *)briefStatusSummary {
    if (![WGPCommon boolForKey:kWGPPrefBackdropEnabled defaultValue:NO]) return @"未开启";
    NSInteger idx = [WGPCommon integerForKey:kWGPPrefBackdropPresetIdx defaultValue:0];
    NSArray<NSString *> *names = [WGPBackdropEngine presetNames];
    return (idx >= 0 && idx < (NSInteger)names.count) ? names[idx] : @"极光背景";
}

@end
