#import "WGPBubbleEngine.h"
#import "WGPCommon.h"
#import "WGPBackupManager.h"
#import "WGPWeChatBridge.h"
#import "WGPMotionHaptics.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <cmath>

static NSString * const kWGPBubblesDirName      = @"WCGlassPlus_Bubbles";
static NSString * const kWGPBubbleSenderFile    = @"sender_custom.png";
static NSString * const kWGPBubbleReceiverFile  = @"receiver_custom.png";

// Associated object keys
static const void *kWGPRenderedImageTagKey = &kWGPRenderedImageTagKey;
static const void *kWGPOrigImageBackupKey  = &kWGPOrigImageBackupKey;
static const void *kWGPOrigHLBackupKey     = &kWGPOrigHLBackupKey;
static const void *kWGPLastSigKey          = &kWGPLastSigKey;
static const void *kWGPCellHighlightedKey  = &kWGPCellHighlightedKey;

// 25 exact JellyDot Bubble colors sampled from the user's palette chart
static const WGPJellyDotColorSpec kJellyDotPalette[25] = {
    {  0, "01 曜石灰",   0x848484, 0x686868, 0x454545 },
    {  1, "02 深海蓝",   0x6c8eb3, 0x4d77a1, 0x255788 },
    {  2, "03 冰川青蓝", 0x7598ac, 0x54819e, 0x34698b },
    {  3, "04 暮光靛紫", 0x958eb7, 0x7d74a9, 0x645898 },
    {  4, "05 葡萄紫",   0xa883ae, 0x996aa0, 0x80498a },

    {  5, "06 玫瑰莓粉", 0xc8899e, 0xb86e87, 0xae5170 },
    {  6, "07 酒红樱桃", 0xb77d8b, 0xa86171, 0x923b4c },
    {  7, "08 松石翠绿", 0x6da097, 0x4c8a7d, 0x257365 },
    {  8, "09 翡翠薄荷", 0x7baaa0, 0x5b9485, 0x3c816f },
    {  9, "10 焦糖琥珀", 0xb59876, 0xa38153, 0x916633 },

    { 10, "11 雾霾蓝灰", 0x8b959e, 0x737985, 0x57616d },
    { 11, "12 深潭蓝绿", 0x7693a3, 0x56798d, 0x345e76 },
    { 12, "13 樱花奶粉", 0xf8dbe0, 0xf5d2d9, 0xf5cbd5 },
    { 13, "14 云朵丁香", 0xf1edfe, 0xeee6fd, 0xebe3fb },
    { 14, "15 蜜桃紫粉", 0xf0d1e0, 0xefc7e2, 0xe7bcd8 },

    { 15, "16 黑曜液态", 0x707072, 0x4e4e50, 0x2a2a2c },
    { 16, "17 奶油杏桃", 0xf7dac8, 0xf6d2ba, 0xf6c8ae },
    { 17, "18 香芋紫雾", 0xd3c8f0, 0xcabae9, 0xbeace6 },
    { 18, "19 青提奶绿", 0xd5ecd0, 0xcde9c3, 0xc7e3ba },
    { 19, "20 晴空淡蓝", 0xc9cff1, 0xbac3ea, 0xadb7e8 },

    { 20, "21 珊瑚蜜瓜", 0xf7c7c3, 0xf5bbb7, 0xf4b0a7 },
    { 21, "22 藕粉香芋", 0xe6d0e5, 0xe3c6e2, 0xdabbdb },
    { 22, "23 草莓牛奶", 0xf5d2d9, 0xf6c8d2, 0xf3bac9 },
    { 23, "24 冰透海盐", 0xc8dee9, 0xbad5e6, 0xadcde2 },
    { 24, "25 柔雾桃花", 0xfbdde5, 0xf9d6dd, 0xf5cdd5 },
};

static inline CGFloat wgpClamp(CGFloat v, CGFloat lo, CGFloat hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline void wgpUnpackRGB(uint32_t hex, CGFloat *r, CGFloat *g, CGFloat *b) {
    *r = ((hex >> 16) & 0xFF) / 255.0;
    *g = ((hex >> 8)  & 0xFF) / 255.0;
    *b = ( hex        & 0xFF) / 255.0;
}

static inline void wgpBoostSaturation(CGFloat *r, CGFloat *g, CGFloat *b, CGFloat satFactor, CGFloat darkShift) {
    CGFloat gray = 0.299 * (*r) + 0.587 * (*g) + 0.114 * (*b);
    *r = wgpClamp(gray + (*r - gray) * satFactor, 0.0, 1.0);
    *g = wgpClamp(gray + (*g - gray) * satFactor, 0.0, 1.0);
    *b = wgpClamp(gray + (*b - gray) * satFactor, 0.0, 1.0);
    if (darkShift != 0.0) {
        // Gently lower excessive brightness on light pastel tones when in Dark Mode
        *r = wgpClamp(*r * (1.0 - darkShift), 0.0, 1.0);
        *g = wgpClamp(*g * (1.0 - darkShift), 0.0, 1.0);
        *b = wgpClamp(*b * (1.0 - darkShift), 0.0, 1.0);
    }
}

static BOOL wgpIsExcludedBubbleCell(UIView *cell) {
    NSString *clsName = NSStringFromClass([cell class]);
    if (clsName.length == 0) return YES;
    // Never replace non-bubble media / financial / system cards
    static NSArray<NSString *> *excludedTokens = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        excludedTokens = @[
            @"ImageMessage", @"VideoMessage", @"SightMessage",
            @"EmoticonMessage", @"GameMessage", @"LocationMessage",
            @"WCPay", @"RedEnvelopes", @"Transfer", @"AAOperation",
            @"SystemMessage", @"ChatRoomTool", @"Voip", @"PatMessage",
            @"FinderFeed", @"FinderLive", @"MiniProgram", @"AppBrand",
            @"OpenIM", @"NewYear", @"Solitaire"
        ];
    });
    for (NSString *tok in excludedTokens) {
        if ([clsName rangeOfString:tok options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static Ivar wgpFindIvarInHierarchy(Class cls, const char *name) {
    Class cur = cls;
    while (cur && cur != [NSObject class]) {
        Ivar iv = class_getInstanceVariable(cur, name);
        if (iv) return iv;
        cur = class_getSuperclass(cur);
    }
    return NULL;
}

static id _Nullable wgpSafeObjectIvar(id obj, Ivar iv) {
    if (!obj || !iv) return nil;
    const char *enc = ivar_getTypeEncoding(iv);
    if (!enc || enc[0] != '@') return nil;
    return object_getIvar(obj, iv);
}

static UIImageView * _Nullable wgpLocateBubbleImageView(UIView *cell) {
    // 1. Primary: WeChat CommonMessageCellView ivar m_bgImageView / bgImageView
    static const char *kIvarNames[] = { "m_bgImageView", "_bgImageView", "bgImageView" };
    Class cls = [cell class];
    for (size_t i = 0; i < 3; i++) {
        Ivar iv = wgpFindIvarInHierarchy(cls, kIvarNames[i]);
        if (iv) {
            id obj = wgpSafeObjectIvar(cell, iv);
            if ([obj isKindOfClass:[UIImageView class]]) {
                return (UIImageView *)obj;
            }
        }
    }

    // 2. Property getter fallback
    SEL getter = NSSelectorFromString(@"bgImageView");
    if ([cell respondsToSelector:getter]) {
        id obj = ((id (*)(id, SEL))objc_msgSend)(cell, getter);
        if ([obj isKindOfClass:[UIImageView class]]) {
            return (UIImageView *)obj;
        }
    }

    // 3. Structural fallback: stretchable 9-patch UIImageView inside contentView / cell
    UIView *container = cell;
    Ivar cvIv = wgpFindIvarInHierarchy(cls, "m_contentView");
    if (cvIv) {
        id cv = wgpSafeObjectIvar(cell, cvIv);
        if ([cv isKindOfClass:[UIView class]]) container = (UIView *)cv;
    }
    for (UIView *sub in container.subviews) {
        if (![sub isKindOfClass:[UIImageView class]]) continue;
        UIImageView *iv = (UIImageView *)sub;
        if (iv.hidden || iv.alpha < 0.02) continue;
        CGSize sz = iv.bounds.size;
        if (sz.width < 28.0 || sz.height < 26.0) continue;
        UIImage *img = iv.image;
        if (!img) continue;
        if (objc_getAssociatedObject(img, kWGPRenderedImageTagKey) != nil) {
            return iv;
        }
        UIEdgeInsets cap = img.capInsets;
        if (cap.left > 1.0 || cap.top > 1.0 || cap.right > 1.0 || cap.bottom > 1.0) {
            return iv;
        }
    }
    return nil;
}

static BOOL wgpDetermineIsSender(UIView *cell, UIImageView *bgView) {
    // 1. Check cell.viewModel.isSender (most accurate)
    id vm = nil;
    SEL vmSel = NSSelectorFromString(@"viewModel");
    if ([cell respondsToSelector:vmSel]) {
        vm = ((id (*)(id, SEL))objc_msgSend)(cell, vmSel);
    }
    if (!vm) {
        Ivar vmIv = wgpFindIvarInHierarchy([cell class], "m_viewModel");
        if (vmIv) vm = wgpSafeObjectIvar(cell, vmIv);
    }
    if (vm) {
        SEL isSenderSel = NSSelectorFromString(@"isSender");
        if ([vm respondsToSelector:isSenderSel]) {
            return ((BOOL (*)(id, SEL))objc_msgSend)(vm, isSenderSel);
        }
        SEL isSelfSel = NSSelectorFromString(@"isSelf");
        if ([vm respondsToSelector:isSelfSel]) {
            return ((BOOL (*)(id, SEL))objc_msgSend)(vm, isSelfSel);
        }
    }

    // 2. Geometry fallback: compare bubble midpoint against cell width
    if (cell.bounds.size.width > 60.0) {
        CGRect rectInCell = [bgView convertRect:bgView.bounds toView:cell];
        return CGRectGetMidX(rectInCell) > (cell.bounds.size.width * 0.5);
    }
    return NO;
}

static void wgpApplyOptionalTextContrast(UIView *cell, BOOL isSender, BOOL isDark) {
    NSInteger textMode = [WGPCommon integerForKey:kWGPPrefBubbleTextMode defaultValue:WGPBubbleTextColorModeWeChatDefault];
    if (textMode == WGPBubbleTextColorModeWeChatDefault) return;

    UIColor *targetColor = nil;
    if (textMode == WGPBubbleTextColorModeForceDark) {
        targetColor = [UIColor colorWithRed:0.09 green:0.10 blue:0.12 alpha:0.96];
    } else if (textMode == WGPBubbleTextColorModeForceLight) {
        targetColor = [UIColor colorWithWhite:1.0 alpha:0.97];
    } else if (textMode == WGPBubbleTextColorModeAutoContrast) {
        NSInteger roleMode = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode) defaultValue:0];
        if (roleMode == WGPBubbleRoleModeJellyDot) {
            NSInteger idx = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderColorIdx : kWGPPrefBubbleReceiverColorIdx)
                                        defaultValue:(isSender ? 23 : 13)];
            BOOL pastel = [WGPBubbleEngine isPastelColorAtIndex:idx];
            if (isDark && [WGPCommon boolForKey:kWGPPrefBubbleDarkAdapt defaultValue:YES] && pastel) {
                // Softened dark-mode pastel still reads best with dark ink
                targetColor = [UIColor colorWithRed:0.08 green:0.09 blue:0.12 alpha:0.95];
            } else {
                targetColor = pastel
                    ? [UIColor colorWithRed:0.09 green:0.10 blue:0.13 alpha:0.96]
                    : [UIColor colorWithWhite:1.0 alpha:0.97];
            }
        }
    }
    if (!targetColor) return;

    // Gently update UILabels & RichTextView text color inside cell contentView (skip tiny metadata/nickname/time labels)
    NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:cell];
    while (stack.count > 0) {
        UIView *v = stack.lastObject;
        [stack removeLastObject];
        NSString *cn = NSStringFromClass([v class]);
        if ([cn containsString:@"RichTextView"] || [cn containsString:@"MMTextView"]) {
            SEL setColorSel = @selector(setTextColor:);
            if ([v respondsToSelector:setColorSel]) {
                ((void (*)(id, SEL, UIColor *))objc_msgSend)(v, setColorSel, targetColor);
            }
        } else if ([v isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)v;
            if (lbl.font.pointSize >= 14.0 && lbl.bounds.size.height >= 16.0) {
                lbl.textColor = targetColor;
            }
        }
        for (UIView *sub in v.subviews) {
            if (!sub.hidden) [stack addObject:sub];
        }
    }
}

@interface WGPBubbleEngine ()
@property (nonatomic, strong) NSCache<NSString *, UIImage *> *renderCache;
@property (nonatomic, strong, nullable) UIImage *cachedSenderCustom;
@property (nonatomic, strong, nullable) UIImage *cachedReceiverCustom;
@property (nonatomic, assign) BOOL customCacheLoaded;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, copy, nullable) NSString *currentChatID;
@end

@implementation WGPBubbleEngine

+ (instancetype)shared {
    static WGPBubbleEngine *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPBubbleEngine alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _renderCache = [[NSCache alloc] init];
        _renderCache.countLimit = 240;
        _renderCache.totalCostLimit = 10 * 1024 * 1024; // ~10 MB cap
        _generation = 1;

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onMemoryWarning)
                                                     name:UIApplicationDidReceiveMemoryWarningNotification
                                                   object:nil];
    }
    return self;
}

- (void)onMemoryWarning {
    [self.renderCache removeAllObjects];
}

#pragma mark - Palette

+ (NSInteger)paletteCount {
    return 25;
}

+ (WGPJellyDotColorSpec)colorSpecAtIndex:(NSInteger)index {
    if (index < 0 || index >= 25) index = 23;
    return kJellyDotPalette[index];
}

+ (NSString *)colorNameAtIndex:(NSInteger)index {
    WGPJellyDotColorSpec spec = [self colorSpecAtIndex:index];
    return [NSString stringWithUTF8String:spec.name];
}

+ (BOOL)isPastelColorAtIndex:(NSInteger)index {
    WGPJellyDotColorSpec spec = [self colorSpecAtIndex:index];
    CGFloat r, g, b;
    wgpUnpackRGB(spec.midRGB, &r, &g, &b);
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    return lum > 0.65;
}

#pragma mark - Storage for Custom PNGs

- (NSString *)bubblesDirectory {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:kWGPBubblesDirName];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)pathForCustomSender:(BOOL)isSender {
    return [[self bubblesDirectory] stringByAppendingPathComponent:(isSender ? kWGPBubbleSenderFile : kWGPBubbleReceiverFile)];
}

- (void)ensureCustomImagesLoaded {
    if (self.customCacheLoaded) return;
    self.customCacheLoaded = YES;
    NSData *sd = [NSData dataWithContentsOfFile:[self pathForCustomSender:YES]];
    if (sd.length > 0) self.cachedSenderCustom = [UIImage imageWithData:sd scale:2.0];
    NSData *rd = [NSData dataWithContentsOfFile:[self pathForCustomSender:NO]];
    if (rd.length > 0) self.cachedReceiverCustom = [UIImage imageWithData:rd scale:2.0];
}

- (BOOL)hasCustomImageForSender:(BOOL)isSender {
    return [[NSFileManager defaultManager] fileExistsAtPath:[self pathForCustomSender:isSender]];
}

- (nullable UIImage *)customImageForSender:(BOOL)isSender {
    [self ensureCustomImagesLoaded];
    return isSender ? self.cachedSenderCustom : self.cachedReceiverCustom;
}

- (BOOL)saveCustomImage:(UIImage *)image forSender:(BOOL)isSender error:(NSError * _Nullable * _Nullable)error {
    if (!image) return NO;
    // Normalize orientation & limit max dimension to 720px so memory stays ultra-light
    CGFloat maxSide = 720.0;
    CGSize origSz = image.size;
    CGFloat scale = image.scale > 0 ? image.scale : 2.0;
    CGFloat pxW = origSz.width * scale;
    CGFloat pxH = origSz.height * scale;
    UIImage *normalized = image;

    if (pxW > maxSide || pxH > maxSide || image.imageOrientation != UIImageOrientationUp) {
        CGFloat ratio = MIN(1.0, maxSide / MAX(pxW, pxH));
        CGSize targetPt = CGSizeMake(MAX(16.0, floor(pxW * ratio / 2.0)), MAX(16.0, floor(pxH * ratio / 2.0)));
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 2.0;
        fmt.opaque = NO;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:targetPt format:fmt];
        normalized = [r imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [image drawInRect:CGRectMake(0, 0, targetPt.width, targetPt.height)];
        }];
    }

    NSData *png = UIImagePNGRepresentation(normalized);
    if (png.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:@"WGPBubble" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"无法编码为 PNG 图片"}];
        }
        return NO;
    }
    BOOL ok = [png writeToFile:[self pathForCustomSender:isSender] options:NSDataWritingAtomic error:error];
    if (ok) {
        UIImage *loaded = [UIImage imageWithData:png scale:2.0];
        if (isSender) self.cachedSenderCustom = loaded;
        else self.cachedReceiverCustom = loaded;
        self.customCacheLoaded = YES;
        [[NSUserDefaults standardUserDefaults] setInteger:WGPBubbleRoleModeCustom
                                                   forKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)];
        [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kWGPPrefBubbleEnabled];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self invalidateCachesAndBumpGeneration];
    }
    return ok;
}

- (BOOL)importCustomImageFromURL:(NSURL *)fileURL forSender:(BOOL)isSender error:(NSError * _Nullable * _Nullable)error {
    BOOL access = [fileURL startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:fileURL options:0 error:error];
    if (access) [fileURL stopAccessingSecurityScopedResource];
    if (data.length == 0) return NO;
    UIImage *img = [UIImage imageWithData:data];
    if (!img) {
        if (error) {
            *error = [NSError errorWithDomain:@"WGPBubble" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"所选文件不是有效的图片（支持 PNG / JPG / WebP）"}];
        }
        return NO;
    }
    return [self saveCustomImage:img forSender:isSender error:error];
}

- (void)removeCustomImageForSender:(BOOL)isSender {
    [[NSFileManager defaultManager] removeItemAtPath:[self pathForCustomSender:isSender] error:nil];
    if (isSender) self.cachedSenderCustom = nil;
    else self.cachedReceiverCustom = nil;
    if ([WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode) defaultValue:0] == WGPBubbleRoleModeCustom) {
        [[NSUserDefaults standardUserDefaults] setInteger:WGPBubbleRoleModeJellyDot
                                                   forKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
    [self invalidateCachesAndBumpGeneration];
}

#pragma mark - Vector Liquid Glass + JellyDot Renderer

- (void)drawLiquidGlassOverlayInContext:(CGContextRef)cg
                             bubbleRect:(CGRect)rect
                           cornerRadius:(CGFloat)radius
                               isPastel:(BOOL)isPastel
                                  gloss:(CGFloat)gloss
                           showJellyDot:(BOOL)showJellyDot
                               isSender:(BOOL)isSender
                             topColorR:(CGFloat)tr g:(CGFloat)tg b:(CGFloat)tb {
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    UIBezierPath *bubblePath = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];

    // 1. Top soft glass dome sheen (wide translucent refraction arch)
    if (gloss > 0.02) {
        CGContextSaveGState(cg);
        [bubblePath addClip];

        CGFloat domeStrength = wgpClamp((isPastel ? 0.28 : 0.34) * gloss, 0.0, 0.65);
        CGFloat domeComps[] = {
            1.0, 1.0, 1.0, domeStrength,
            1.0, 1.0, 1.0, domeStrength * 0.28,
            1.0, 1.0, 1.0, 0.0
        };
        CGFloat domeLocs[] = { 0.0, 0.42, 1.0 };
        CGGradientRef domeGrad = CGGradientCreateWithColorComponents(cs, domeComps, domeLocs, 3);
        CGFloat domeH = MIN(rect.size.height * 0.52, 34.0);
        CGContextDrawLinearGradient(cg, domeGrad,
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect) + domeH),
                                    0);
        CGGradientRelease(domeGrad);

        // 2. Bottom caustic bounce glow (light refracted through liquid glass pooling at bottom curve)
        CGFloat cr = wgpClamp(tr * 0.55 + 0.45, 0.0, 1.0);
        CGFloat cgCol = wgpClamp(tg * 0.55 + 0.45, 0.0, 1.0);
        CGFloat cb = wgpClamp(tb * 0.55 + 0.45, 0.0, 1.0);
        CGFloat caustAlpha = wgpClamp((isPastel ? 0.38 : 0.34) * gloss, 0.0, 0.60);
        CGFloat caustComps[] = {
            cr, cgCol, cb, 0.0,
            cr, cgCol, cb, caustAlpha * 0.45,
            cr, cgCol, cb, caustAlpha
        };
        CGFloat caustLocs[] = { 0.0, 0.58, 1.0 };
        CGGradientRef caustGrad = CGGradientCreateWithColorComponents(cs, caustComps, caustLocs, 3);
        CGFloat caustH = MIN(rect.size.height * 0.34, 20.0);
        CGContextDrawLinearGradient(cg, caustGrad,
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect) - caustH),
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)),
                                    0);
        CGGradientRelease(caustGrad);

        // 3. Subtle inner refraction bevel groove just inside the rim
        CGRect grooveRect = CGRectInset(rect, 2.0, 2.0);
        if (grooveRect.size.width > 8 && grooveRect.size.height > 8) {
            UIBezierPath *groovePath = [UIBezierPath bezierPathWithRoundedRect:grooveRect
                                                                  cornerRadius:MAX(2.0, radius - 2.0)];
            CGContextSetStrokeColorWithColor(cg, [UIColor colorWithWhite:0.0 alpha:(isPastel ? 0.06 : 0.11)].CGColor);
            CGContextSetLineWidth(cg, 1.1);
            CGContextAddPath(cg, groovePath.CGPath);
            CGContextStrokePath(cg);
        }

        // 4. 360-degree directional Fresnel specular glass rim (strongest top-left, crisp secondary bottom-right)
        CGRect rimRect = CGRectInset(rect, 0.75, 0.75);
        UIBezierPath *rimPath = [UIBezierPath bezierPathWithRoundedRect:rimRect
                                                           cornerRadius:MAX(2.0, radius - 0.75)];
        CGContextSaveGState(cg);
        CGContextAddPath(cg, rimPath.CGPath);
        CGContextSetLineWidth(cg, 1.45);
        CGContextReplacePathWithStrokedPath(cg);
        CGContextClip(cg);

        CGFloat rimHi = wgpClamp(0.92 * gloss, 0.0, 0.98);
        CGFloat rimMid = wgpClamp(0.26 * gloss, 0.0, 0.45);
        CGFloat rimBot = wgpClamp(0.62 * gloss, 0.0, 0.85);
        CGFloat rimComps[] = {
            1.0, 1.0, 1.0, rimHi,
            1.0, 1.0, 1.0, rimMid,
            1.0, 1.0, 1.0, rimMid * 0.75,
            1.0, 1.0, 1.0, rimBot
        };
        CGFloat rimLocs[] = { 0.0, 0.38, 0.68, 1.0 };
        CGGradientRef rimGrad = CGGradientCreateWithColorComponents(cs, rimComps, rimLocs, 4);
        CGContextDrawLinearGradient(cg, rimGrad,
                                    CGPointMake(CGRectGetMinX(rect), CGRectGetMinY(rect)),
                                    CGPointMake(CGRectGetMaxX(rect), CGRectGetMaxY(rect)),
                                    0);
        CGGradientRelease(rimGrad);
        CGContextRestoreGState(cg);

        // 5. Signature JellyDot fixed-size water-droplet specular highlight (NEVER stretches on long messages!)
        if (showJellyDot && rect.size.width >= 34.0 && rect.size.height >= 26.0) {
            CGFloat dotW = MIN(13.5, rect.size.width * 0.24);
            CGFloat dotH = 5.2;
            CGFloat insetX = MAX(8.5, MIN(12.0, radius * 0.58));
            CGFloat insetY = 5.4;
            CGFloat dotX = CGRectGetMinX(rect) + insetX;
            CGFloat dotY = CGRectGetMinY(rect) + insetY;

            // Soft radial halo under droplet
            CGPoint haloCenter = CGPointMake(dotX + dotW * 0.5, dotY + dotH * 0.5);
            CGFloat haloComps[] = {
                1.0, 1.0, 1.0, wgpClamp(0.38 * gloss, 0.0, 0.55),
                1.0, 1.0, 1.0, 0.0
            };
            CGGradientRef haloGrad = CGGradientCreateWithColorComponents(cs, haloComps, NULL, 2);
            CGContextDrawRadialGradient(cg, haloGrad, haloCenter, 0.5, haloCenter, dotW * 0.88, 0);
            CGGradientRelease(haloGrad);

            // Crisp pill droplet core
            CGRect dotRect = CGRectMake(dotX, dotY, dotW, dotH);
            UIBezierPath *dotPath = [UIBezierPath bezierPathWithRoundedRect:dotRect cornerRadius:dotH * 0.5];
            CGContextSetFillColorWithColor(cg, [UIColor colorWithWhite:1.0 alpha:wgpClamp(0.92 * gloss, 0.0, 0.96)].CGColor);
            CGContextAddPath(cg, dotPath.CGPath);
            CGContextFillPath(cg);

            // Secondary wet micro-glint bead right next to main JellyDot
            if (rect.size.width >= 52.0) {
                CGFloat glintD = 3.2;
                CGRect g2 = CGRectMake(dotX + dotW + 3.0, dotY + 0.9, glintD, glintD);
                CGContextSetFillColorWithColor(cg, [UIColor colorWithWhite:1.0 alpha:wgpClamp(0.76 * gloss, 0.0, 0.86)].CGColor);
                CGContextFillEllipseInRect(cg, g2);
            }
        }

        CGContextRestoreGState(cg);
    }

    CGColorSpaceRelease(cs);
    (void)isSender;
}

- (UIImage *)renderJellyDotVectorWithSize:(CGSize)size
                               colorIndex:(NSInteger)colorIndex
                                 isSender:(BOOL)isSender
                                   isDark:(BOOL)isDark
                            isHighlighted:(BOOL)isHighlighted
                                  opacity:(CGFloat)opacity
                                    gloss:(CGFloat)gloss
                             cornerRadius:(CGFloat)cornerRadius
                             showJellyDot:(BOOL)showJellyDot {
    CGFloat w = MAX(32.0, ceil(size.width));
    CGFloat h = MAX(28.0, ceil(size.height));
    WGPJellyDotColorSpec spec = [WGPBubbleEngine colorSpecAtIndex:colorIndex];

    CGFloat tr, tg, tb, mr, mg, mb, br, bg, bb;
    wgpUnpackRGB(spec.topRGB, &tr, &tg, &tb);
    wgpUnpackRGB(spec.midRGB, &mr, &mg, &mb);
    wgpUnpackRGB(spec.botRGB, &br, &bg, &bb);

    CGFloat lum = 0.299 * mr + 0.587 * mg + 0.114 * mb;
    BOOL isPastel = (lum > 0.65);

    BOOL darkAdapt = [WGPCommon boolForKey:kWGPPrefBubbleDarkAdapt defaultValue:YES];
    CGFloat darkShift = (isDark && darkAdapt) ? (isPastel ? 0.10 : 0.04) : 0.0;
    wgpBoostSaturation(&tr, &tg, &tb, 1.12, darkShift);
    wgpBoostSaturation(&mr, &mg, &mb, 1.12, darkShift);
    wgpBoostSaturation(&br, &bg, &bb, 1.12, darkShift);

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = NO;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();

        // Preserve slight outer transparent margin so colored caustic shadow & Fresnel rim never clip
        CGFloat padX = 2.0;
        CGFloat padTop = 1.5;
        CGFloat padBot = 3.0;
        CGRect bubbleRect = CGRectMake(padX, padTop, MAX(18.0, w - padX * 2.0), MAX(18.0, h - padTop - padBot));
        CGFloat maxR = MIN(bubbleRect.size.width, bubbleRect.size.height) * 0.48;
        CGFloat r = MIN(cornerRadius, maxR);
        UIBezierPath *bubblePath = [UIBezierPath bezierPathWithRoundedRect:bubbleRect cornerRadius:r];

        // 1. Subtle colored caustic shadow beneath bubble
        CGContextSaveGState(cg);
        CGFloat shadowAlpha = isPastel ? 0.16 : 0.24;
        UIColor *shadowCol = [UIColor colorWithRed:br * 0.65 green:bg * 0.65 blue:bb * 0.65 alpha:shadowAlpha];
        CGContextSetShadowWithColor(cg, CGSizeMake(0, 1.6), 3.2, shadowCol.CGColor);
        CGContextSetFillColorWithColor(cg, [UIColor colorWithRed:mr green:mg blue:mb alpha:wgpClamp(opacity * 0.55, 0.25, 0.85)].CGColor);
        CGContextAddPath(cg, bubblePath.CGPath);
        CGContextFillPath(cg);
        CGContextRestoreGState(cg);

        // 2. Main translucent Liquid Glass 3-stop body gradient
        CGContextSaveGState(cg);
        [bubblePath addClip];

        CGFloat baseA = wgpClamp(opacity * (isPastel ? 0.94 : 1.0), 0.35, 0.98);
        CGFloat bodyComps[] = {
            tr, tg, tb, wgpClamp(baseA * 0.92, 0.30, 0.96),
            mr, mg, mb, wgpClamp(baseA * 0.86, 0.28, 0.95),
            br, bg, bb, wgpClamp(baseA * 1.04, 0.38, 0.98)
        };
        CGFloat bodyLocs[] = { 0.0, 0.50, 1.0 };
        CGGradientRef bodyGrad = CGGradientCreateWithColorComponents(cs, bodyComps, bodyLocs, 3);
        CGContextDrawLinearGradient(cg, bodyGrad,
                                    CGPointMake(CGRectGetMinX(bubbleRect) + bubbleRect.size.width * 0.12, CGRectGetMinY(bubbleRect)),
                                    CGPointMake(CGRectGetMaxX(bubbleRect) - bubbleRect.size.width * 0.12, CGRectGetMaxY(bubbleRect)),
                                    0);
        CGGradientRelease(bodyGrad);

        // 3. Beer-Lambert edge thickness: inner stroke gives thicker colored glass edges while center stays crystal clear
        CGContextSetStrokeColorWithColor(cg, [UIColor colorWithRed:br green:bg blue:bb alpha:wgpClamp(baseA * 0.34, 0.10, 0.45)].CGColor);
        CGContextSetLineWidth(cg, 5.0);
        CGContextAddPath(cg, bubblePath.CGPath);
        CGContextStrokePath(cg);

        // 4. Highlighted press feedback tint
        if (isHighlighted) {
            CGContextSetFillColorWithColor(cg, [UIColor colorWithWhite:(isPastel ? 0.0 : 1.0) alpha:0.12].CGColor);
            CGContextFillRect(cg, bubbleRect);
        }

        CGContextRestoreGState(cg);

        // 5. Liquid Glass Fresnel rim + dome sheen + bottom caustic + fixed-size JellyDot highlight
        [self drawLiquidGlassOverlayInContext:cg
                                   bubbleRect:bubbleRect
                                 cornerRadius:r
                                     isPastel:isPastel
                                        gloss:gloss
                                 showJellyDot:showJellyDot
                                     isSender:isSender
                                    topColorR:tr g:tg b:tb];

        CGColorSpaceRelease(cs);
    }];

    objc_setAssociatedObject(img, kWGPRenderedImageTagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return img;
}

- (UIImage *)renderCustomImageBubbleWithSize:(CGSize)size
                                 sourceImage:(UIImage *)source
                                    isSender:(BOOL)isSender
                                      isDark:(BOOL)isDark
                               isHighlighted:(BOOL)isHighlighted
                                     opacity:(CGFloat)opacity
                                       gloss:(CGFloat)gloss
                                cornerRadius:(CGFloat)cornerRadius
                                       flipX:(BOOL)flipX
                                    capRatio:(CGFloat)capRatio
                                     fitMode:(WGPBubbleCustomFitMode)fitMode
                                glassOverlay:(BOOL)glassOverlay
                                showJellyDot:(BOOL)showJellyDot {
    CGFloat w = MAX(32.0, ceil(size.width));
    CGFloat h = MAX(28.0, ceil(size.height));

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = [UIScreen mainScreen].scale;
    fmt.opaque = NO;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef cg = ctx.CGContext;
        CGRect fullRect = CGRectMake(0, 0, w, h);

        CGContextSaveGState(cg);
        if (flipX) {
            CGContextTranslateCTM(cg, w, 0);
            CGContextScaleCTM(cg, -1.0, 1.0);
        }

        if (fitMode == WGPBubbleCustomFitModeAspectFill) {
            CGRect clipRect = CGRectInset(fullRect, 1.5, 1.5);
            CGFloat r = MIN(cornerRadius, MIN(clipRect.size.width, clipRect.size.height) * 0.48);
            UIBezierPath *clipPath = [UIBezierPath bezierPathWithRoundedRect:clipRect cornerRadius:r];
            [clipPath addClip];

            CGSize srcSz = source.size;
            CGFloat scaleX = clipRect.size.width / MAX(1.0, srcSz.width);
            CGFloat scaleY = clipRect.size.height / MAX(1.0, srcSz.height);
            CGFloat s = MAX(scaleX, scaleY);
            CGFloat dw = srcSz.width * s;
            CGFloat dh = srcSz.height * s;
            CGRect drawRect = CGRectMake(CGRectGetMidX(clipRect) - dw * 0.5,
                                         CGRectGetMidY(clipRect) - dh * 0.5, dw, dh);
            [source drawInRect:drawRect blendMode:kCGBlendModeNormal alpha:opacity];
        } else {
            // Smart 9-patch stretch preserving corners
            CGFloat ratio = wgpClamp(capRatio, 0.10, 0.48);
            CGFloat capH = floor(source.size.width * ratio);
            CGFloat capV = floor(source.size.height * ratio);
            UIImage *stretched = [source resizableImageWithCapInsets:UIEdgeInsetsMake(capV, capH, capV, capH)
                                                        resizingMode:UIImageResizingModeStretch];
            [stretched drawInRect:fullRect blendMode:kCGBlendModeNormal alpha:opacity];
        }

        if (isHighlighted) {
            CGContextSetFillColorWithColor(cg, [UIColor colorWithWhite:(isDark ? 1.0 : 0.0) alpha:0.12].CGColor);
            CGContextFillRect(cg, fullRect);
        }
        CGContextRestoreGState(cg);

        // Optional iOS 26 Liquid Glass highlight film over custom imported image
        if (glassOverlay) {
            CGRect bRect = CGRectInset(fullRect, 2.0, 2.0);
            CGFloat r = MIN(cornerRadius, MIN(bRect.size.width, bRect.size.height) * 0.48);
            [self drawLiquidGlassOverlayInContext:cg
                                       bubbleRect:bRect
                                     cornerRadius:r
                                         isPastel:NO
                                            gloss:gloss
                                     showJellyDot:showJellyDot
                                         isSender:isSender
                                        topColorR:0.88 g:0.92 b:1.0];
        }
    }];

    objc_setAssociatedObject(img, kWGPRenderedImageTagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return img;
}

- (UIImage *)renderBubbleForSize:(CGSize)size
                        isSender:(BOOL)isSender
                          isDark:(BOOL)isDark
                   isHighlighted:(BOOL)isHighlighted {
    NSDictionary<NSString *, id> *ovr = [self themeOverrideForChatID:self.currentChatID];
    NSInteger mode = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)
                                 defaultValue:WGPBubbleRoleModeJellyDot];
    NSInteger colorIdx = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderColorIdx : kWGPPrefBubbleReceiverColorIdx)
                                     defaultValue:(isSender ? 23 : 13)];
    if (ovr) {
        NSNumber *ovrCol = isSender ? ovr[@"senderColorIdx"] : ovr[@"receiverColorIdx"];
        if ([ovrCol isKindOfClass:[NSNumber class]] && ovrCol.integerValue >= 0) {
            mode = WGPBubbleRoleModeJellyDot;
            colorIdx = ovrCol.integerValue;
        }
    }
    CGFloat opacity = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleOpacity defaultValue:0.78];
    CGFloat gloss   = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleGloss defaultValue:1.0];
    CGFloat radius  = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleCornerRadius defaultValue:18.0];
    BOOL showDot    = [WGPCommon boolForKey:kWGPPrefBubbleShowJellyDot defaultValue:YES];

    NSInteger rw = (NSInteger)llround(MAX(32.0, size.width));
    NSInteger rh = (NSInteger)llround(MAX(28.0, size.height));

    NSString *cacheKey = [NSString stringWithFormat:@"g%lu_%ldx%ld_s%d_d%d_h%d_m%ld_c%ld",
                          (unsigned long)self.generation, (long)rw, (long)rh,
                          isSender ? 1 : 0, isDark ? 1 : 0, isHighlighted ? 1 : 0, (long)mode, (long)colorIdx];
    UIImage *cached = [self.renderCache objectForKey:cacheKey];
    if (cached) return cached;

    UIImage *result = nil;
    if (mode == WGPBubbleRoleModeCustom) {
        UIImage *src = [self customImageForSender:isSender];
        if (src) {
            BOOL flipX = [WGPCommon boolForKey:(isSender ? kWGPPrefBubbleSenderFlipX : kWGPPrefBubbleReceiverFlipX) defaultValue:NO];
            CGFloat capRatio = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleCustomCapRatio defaultValue:0.42];
            WGPBubbleCustomFitMode fitMode = (WGPBubbleCustomFitMode)[WGPCommon integerForKey:kWGPPrefBubbleCustomFitMode defaultValue:0];
            BOOL glassOverlay = [WGPCommon boolForKey:kWGPPrefBubbleCustomGlassOverlay defaultValue:NO];
            result = [self renderCustomImageBubbleWithSize:CGSizeMake(rw, rh)
                                               sourceImage:src
                                                  isSender:isSender
                                                    isDark:isDark
                                             isHighlighted:isHighlighted
                                                   opacity:opacity
                                                     gloss:gloss
                                              cornerRadius:radius
                                                     flipX:flipX
                                                  capRatio:capRatio
                                                   fitMode:fitMode
                                              glassOverlay:glassOverlay
                                              showJellyDot:showDot];
        }
    }

    if (!result) {
        result = [self renderJellyDotVectorWithSize:CGSizeMake(rw, rh)
                                         colorIndex:colorIdx
                                           isSender:isSender
                                             isDark:isDark
                                      isHighlighted:isHighlighted
                                            opacity:opacity
                                              gloss:gloss
                                       cornerRadius:radius
                                       showJellyDot:showDot];
    }

    if (result) {
        NSUInteger cost = (NSUInteger)(rw * rh * 12);
        [self.renderCache setObject:result forKey:cacheKey cost:cost];
    }
    return result;
}

- (UIImage *)renderJellyDotPreviewWithColorIndex:(NSInteger)colorIndex
                                            size:(CGSize)size
                                          isDark:(BOOL)isDark {
    CGFloat opacity = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleOpacity defaultValue:0.78];
    CGFloat gloss   = (CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleGloss defaultValue:1.0];
    CGFloat radius  = MIN((CGFloat)[WGPCommon doubleForKey:kWGPPrefBubbleCornerRadius defaultValue:18.0], size.height * 0.38);
    BOOL showDot    = [WGPCommon boolForKey:kWGPPrefBubbleShowJellyDot defaultValue:YES];
    return [self renderJellyDotVectorWithSize:size
                                   colorIndex:colorIndex
                                     isSender:YES
                                       isDark:isDark
                                isHighlighted:NO
                                      opacity:opacity
                                        gloss:gloss
                                 cornerRadius:radius
                                 showJellyDot:showDot];
}

#pragma mark - Live Bubble Application to Cell

- (void)applyBubbleIfNeededToCell:(UIView *)cell {
    if (!cell) return;
    if (wgpIsExcludedBubbleCell(cell)) return;

    UIImageView *bgView = wgpLocateBubbleImageView(cell);
    if (!bgView) return;

    BOOL enabled = [WGPCommon boolForKey:kWGPPrefBubbleEnabled defaultValue:NO];
    BOOL stealth = [[WGPBackupManager shared] isStealthModeActive];
    NSDictionary<NSString *, id> *ovr = [self themeOverrideForChatID:self.currentChatID];
    BOOL forceNativeForChat = [ovr[@"forceNative"] boolValue];
    BOOL hasChatColorOverride = (ovr != nil && !forceNativeForChat && (ovr[@"senderColorIdx"] != nil || ovr[@"receiverColorIdx"] != nil));

    // If disabled (without per-chat override), forceNative, or in stealth mode, restore original WeChat bubble
    if ((!enabled && !hasChatColorOverride) || forceNativeForChat || stealth) {
        if (bgView.image && objc_getAssociatedObject(bgView.image, kWGPRenderedImageTagKey) != nil) {
            UIImage *orig = objc_getAssociatedObject(bgView, kWGPOrigImageBackupKey);
            UIImage *origHL = objc_getAssociatedObject(bgView, kWGPOrigHLBackupKey);
            if (orig) bgView.image = orig;
            if (origHL) bgView.highlightedImage = origHL;
            objc_setAssociatedObject(bgView, kWGPLastSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    if (bgView.hidden || bgView.alpha < 0.02) return;
    CGSize sz = bgView.bounds.size;
    if (sz.width < 28.0 || sz.height < 26.0) return;

    // Only touch cells that actually carry a bubble background image
    if (!bgView.image) return;

    BOOL isSender = wgpDetermineIsSender(cell, bgView);
    NSInteger roleMode = [WGPCommon integerForKey:(isSender ? kWGPPrefBubbleSenderMode : kWGPPrefBubbleReceiverMode)
                                     defaultValue:WGPBubbleRoleModeJellyDot];
    if (roleMode == WGPBubbleRoleModeNative) {
        if (objc_getAssociatedObject(bgView.image, kWGPRenderedImageTagKey) != nil) {
            UIImage *orig = objc_getAssociatedObject(bgView, kWGPOrigImageBackupKey);
            UIImage *origHL = objc_getAssociatedObject(bgView, kWGPOrigHLBackupKey);
            if (orig) bgView.image = orig;
            if (origHL) bgView.highlightedImage = origHL;
            objc_setAssociatedObject(bgView, kWGPLastSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }

    // Save native WeChat image backup before replacing
    if (objc_getAssociatedObject(bgView.image, kWGPRenderedImageTagKey) == nil) {
        objc_setAssociatedObject(bgView, kWGPOrigImageBackupKey, bgView.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (bgView.highlightedImage && objc_getAssociatedObject(bgView.highlightedImage, kWGPRenderedImageTagKey) == nil) {
            objc_setAssociatedObject(bgView, kWGPOrigHLBackupKey, bgView.highlightedImage, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }

    BOOL isDark = (cell.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    NSNumber *hlNum = objc_getAssociatedObject(cell, kWGPCellHighlightedKey);
    BOOL isHL = bgView.isHighlighted || (hlNum && hlNum.boolValue);

    NSInteger rw = (NSInteger)llround(sz.width);
    NSInteger rh = (NSInteger)llround(sz.height);
    NSString *sig = [NSString stringWithFormat:@"%lu_%ldx%ld_%d_%d_%d_%@",
                     (unsigned long)self.generation, (long)rw, (long)rh,
                     isSender ? 1 : 0, isDark ? 1 : 0, isHL ? 1 : 0,
                     self.currentChatID ?: @""];

    NSString *lastSig = objc_getAssociatedObject(bgView, kWGPLastSigKey);
    BOOL alreadyOurs = (objc_getAssociatedObject(bgView.image, kWGPRenderedImageTagKey) != nil);
    if (alreadyOurs && [lastSig isEqualToString:sig]) {
        return; // O(1) fast path for 120Hz scrolling
    }

    UIImage *normalImg = [self renderBubbleForSize:sz isSender:isSender isDark:isDark isHighlighted:NO];
    UIImage *hlImg     = [self renderBubbleForSize:sz isSender:isSender isDark:isDark isHighlighted:YES];

    bgView.image = isHL ? hlImg : normalImg;
    bgView.highlightedImage = hlImg;
    bgView.contentMode = UIViewContentModeScaleToFill;
    objc_setAssociatedObject(bgView, kWGPLastSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);

    wgpApplyOptionalTextContrast(cell, isSender, isDark);
}

#pragma mark - Pure ObjC Runtime Swizzling

static void wgpSwizzleVoid0(Class cls, SEL origSel, void (^afterBlock)(id selfObj)) {
    Method origM = class_getInstanceMethod(cls, origSel);
    if (!origM) return;
    IMP origIMP = method_getImplementation(origM);
    const char *types = method_getTypeEncoding(origM);
    IMP newIMP = imp_implementationWithBlock(^(id selfObj) {
        ((void (*)(id, SEL))origIMP)(selfObj, origSel);
        afterBlock(selfObj);
    });
    if (!class_addMethod(cls, origSel, newIMP, types)) {
        method_setImplementation(origM, newIMP);
    }
}

static void wgpSwizzleScalar1(Class cls, SEL origSel, void (^afterBlock)(id selfObj, NSUInteger arg)) {
    Method origM = class_getInstanceMethod(cls, origSel);
    if (!origM) return;
    IMP origIMP = method_getImplementation(origM);
    const char *types = method_getTypeEncoding(origM);
    IMP newIMP = imp_implementationWithBlock(^(id selfObj, NSUInteger arg) {
        ((void (*)(id, SEL, NSUInteger))origIMP)(selfObj, origSel, arg);
        afterBlock(selfObj, arg);
    });
    if (!class_addMethod(cls, origSel, newIMP, types)) {
        method_setImplementation(origM, newIMP);
    }
}

- (void)installHooks {
    if (self.hooksInstalled) return;
    self.hooksInstalled = YES;

    Class commonCellCls = NSClassFromString(@"CommonMessageCellView");
    if (!commonCellCls) {
        commonCellCls = NSClassFromString(@"BaseMessageCellView");
    }
    if (!commonCellCls) return;

    wgpSwizzleScalar1(commonCellCls, NSSelectorFromString(@"updateBgImageView:"), ^(id selfObj, __unused NSUInteger arg) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:(UIView *)selfObj];
        }
    });

    wgpSwizzleVoid0(commonCellCls, NSSelectorFromString(@"updateBgImageView"), ^(id selfObj) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:(UIView *)selfObj];
        }
    });

    wgpSwizzleVoid0(commonCellCls, NSSelectorFromString(@"layoutInternal"), ^(id selfObj) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:(UIView *)selfObj];
        }
    });

    wgpSwizzleVoid0(commonCellCls, @selector(layoutSubviews), ^(id selfObj) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:(UIView *)selfObj];
        }
    });

    wgpSwizzleScalar1(commonCellCls, @selector(setHighlighted:), ^(id selfObj, NSUInteger hl) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            objc_setAssociatedObject(selfObj, kWGPCellHighlightedKey, @(hl != 0), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:(UIView *)selfObj];
        }
    });

    wgpSwizzleVoid0(commonCellCls, @selector(didMoveToWindow), ^(id selfObj) {
        if ([selfObj isKindOfClass:[UIView class]]) {
            [[WGPMotionHaptics shared] animateMessageCellIfNeeded:(UIView *)selfObj];
        }
    });
}

#pragma mark - Cache Invalidation & Instant Live Refresh

- (void)invalidateCachesAndBumpGeneration {
    self.generation += 1;
    [self.renderCache removeAllObjects];
}

static void wgpWalkAndRefreshCells(UIView *root, Class commonCls) {
    if (!root) return;
    if (commonCls && [root isKindOfClass:commonCls]) {
        [[WGPBubbleEngine shared] applyBubbleIfNeededToCell:root];
    }
    for (UIView *sub in root.subviews) {
        wgpWalkAndRefreshCells(sub, commonCls);
    }
}

- (void)refreshVisibleChatBubbles {
    [self invalidateCachesAndBumpGeneration];
    dispatch_async(dispatch_get_main_queue(), ^{
        Class commonCls = NSClassFromString(@"CommonMessageCellView") ?: NSClassFromString(@"BaseMessageCellView");
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (!w.hidden) {
                    wgpWalkAndRefreshCells(w, commonCls);
                }
            }
        }
    });
}

#pragma mark - Conflict Helpers & Summary

+ (BOOL)isWCGlassNativeBubbleEnabled {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"wclg_bubble_image_enabled"];
}

+ (void)disableWCGlassNativeBubble {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setBool:NO forKey:@"wclg_bubble_image_enabled"];
    [ud synchronize];
    [WGPWeChatBridge notifyWCGlassRefreshMirrors];
}

- (NSString *)briefStatusSummary {
    if (![WGPCommon boolForKey:kWGPPrefBubbleEnabled defaultValue:NO]) {
        NSUInteger perCnt = [self allPerChatThemes].count;
        return perCnt > 0 ? [NSString stringWithFormat:@"全局关 · %lu 专属", (unsigned long)perCnt] : @"未开启";
    }
    NSInteger sm = [WGPCommon integerForKey:kWGPPrefBubbleSenderMode defaultValue:0];
    if (sm == WGPBubbleRoleModeCustom) return @"自定义 PNG";
    if (sm == WGPBubbleRoleModeNative) return @"仅对方启用";
    NSInteger idx = [WGPCommon integerForKey:kWGPPrefBubbleSenderColorIdx defaultValue:23];
    return [WGPBubbleEngine colorNameAtIndex:idx];
}

#pragma mark - Per-Chat Theme Overrides (v2.0.0)

- (void)setActiveChatID:(nullable NSString *)chatID {
    if ((self.currentChatID == nil && chatID == nil) || [self.currentChatID isEqualToString:chatID]) return;
    self.currentChatID = chatID;
    [self invalidateCachesAndBumpGeneration];
}

- (nullable NSString *)activeChatID {
    return self.currentChatID;
}

- (NSDictionary<NSString *, NSDictionary<NSString *, id> *> *)allPerChatThemes {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kWGPPrefPerChatThemes];
    return [d isKindOfClass:[NSDictionary class]] ? d : @{};
}

- (nullable NSDictionary<NSString *, id> *)themeOverrideForChatID:(nullable NSString *)chatID {
    if (chatID.length == 0) return nil;
    id val = [self allPerChatThemes][chatID];
    return [val isKindOfClass:[NSDictionary class]] ? val : nil;
}

- (void)setThemeOverride:(NSDictionary<NSString *, id> *)overrideDict forChatID:(NSString *)chatID {
    if (chatID.length == 0) return;
    NSMutableDictionary *all = [[self allPerChatThemes] mutableCopy];
    all[chatID] = overrideDict;
    [[NSUserDefaults standardUserDefaults] setObject:all forKey:kWGPPrefPerChatThemes];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self refreshVisibleChatBubbles];
}

- (void)removeThemeOverrideForChatID:(NSString *)chatID {
    if (chatID.length == 0) return;
    NSMutableDictionary *all = [[self allPerChatThemes] mutableCopy];
    [all removeObjectForKey:chatID];
    [[NSUserDefaults standardUserDefaults] setObject:all forKey:kWGPPrefPerChatThemes];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self refreshVisibleChatBubbles];
}

- (UIColor *)currentPrimaryAccentColor {
    NSDictionary<NSString *, id> *ovr = [self themeOverrideForChatID:self.currentChatID];
    NSInteger idx = [WGPCommon integerForKey:kWGPPrefBubbleSenderColorIdx defaultValue:23];
    if (ovr && [ovr[@"senderColorIdx"] isKindOfClass:[NSNumber class]] && [ovr[@"senderColorIdx"] integerValue] >= 0) {
        idx = [ovr[@"senderColorIdx"] integerValue];
    }
    WGPJellyDotColorSpec spec = [WGPBubbleEngine colorSpecAtIndex:idx];
    CGFloat r, g, b;
    wgpUnpackRGB(spec.midRGB, &r, &g, &b);
    return [UIColor colorWithRed:r green:g blue:b alpha:1.0];
}

@end
