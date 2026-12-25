#import "WGPGlassUI.h"
#import "WGPCommon.h"

static UIColor *wgpPageBgColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.06 green:0.065 blue:0.075 alpha:1.0]
            : [UIColor colorWithRed:0.935 green:0.94 blue:0.95 alpha:1.0];
    }];
}

static UIColor *wgpCardFillColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithRed:0.12 green:0.125 blue:0.14 alpha:0.90]
            : [UIColor colorWithRed:0.985 green:0.988 blue:0.995 alpha:0.90];
    }];
}

static UIColor *wgpCapsuleBorderColor(void) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return tc.userInterfaceStyle == UIUserInterfaceStyleDark
            ? [UIColor colorWithWhite:1.0 alpha:0.20]
            : [UIColor colorWithWhite:1.0 alpha:0.85];
    }];
}

static UIVisualEffectView *wgpMakeFloatingCapsule(CGFloat radius) {
    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
    UIVisualEffectView *v = [[UIVisualEffectView alloc] initWithEffect:blur];
    v.layer.cornerRadius = radius;
    v.clipsToBounds = YES;
    v.layer.borderWidth = 0.85;
    v.layer.borderColor = wgpCapsuleBorderColor().CGColor;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    return v;
}

static UIView *wgpWrapWithSoftShadow(UIView *capsule, CGFloat radius) {
    UIView *wrap = [[UIView alloc] init];
    wrap.translatesAutoresizingMaskIntoConstraints = NO;
    wrap.backgroundColor = [UIColor clearColor];
    wrap.layer.shadowColor = [UIColor blackColor].CGColor;
    wrap.layer.shadowOpacity = 0.11;
    wrap.layer.shadowRadius = 10.0;
    wrap.layer.shadowOffset = CGSizeMake(0, 3.0);
    wrap.layer.cornerRadius = radius;

    [wrap addSubview:capsule];
    [NSLayoutConstraint activateConstraints:@[
        [capsule.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [capsule.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
        [capsule.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor],
        [capsule.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor],
    ]];
    return wrap;
}

#pragma mark - WGPGlassNavBar

@interface WGPGlassNavBar ()
@property (nonatomic, strong) UIButton *leftButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *rightButton;
@property (nonatomic, strong) UIVisualEffectView *rightCapsule;
@property (nonatomic, strong) UIView *rightWrap;
@property (nonatomic, strong) CAGradientLayer *topFadeLayer;
@end

@implementation WGPGlassNavBar

- (instancetype)initWithTitle:(NSString *)title
                      isModal:(BOOL)isModal
                   rightTitle:(nullable NSString *)rightTitle {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];

        // Subtle top fade so scrolled content melts smoothly behind floating glass capsules
        CAGradientLayer *fade = [CAGradientLayer layer];
        fade.startPoint = CGPointMake(0.5, 0.0);
        fade.endPoint = CGPointMake(0.5, 1.0);
        [self.layer addSublayer:fade];
        self.topFadeLayer = fade;
        [self refreshFadeColors];

        // Left circular capsule (< or xmark)
        UIVisualEffectView *leftCap = wgpMakeFloatingCapsule(21.0);
        UIButton *leftBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
        UIImage *leftImg = [UIImage systemImageNamed:(isModal ? @"xmark" : @"chevron.left") withConfiguration:symCfg];
        [leftBtn setImage:leftImg forState:UIControlStateNormal];
        leftBtn.tintColor = [UIColor labelColor];
        leftBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [leftCap.contentView addSubview:leftBtn];
        [NSLayoutConstraint activateConstraints:@[
            [leftBtn.topAnchor constraintEqualToAnchor:leftCap.contentView.topAnchor],
            [leftBtn.bottomAnchor constraintEqualToAnchor:leftCap.contentView.bottomAnchor],
            [leftBtn.leadingAnchor constraintEqualToAnchor:leftCap.contentView.leadingAnchor],
            [leftBtn.trailingAnchor constraintEqualToAnchor:leftCap.contentView.trailingAnchor],
        ]];
        UIView *leftWrap = wgpWrapWithSoftShadow(leftCap, 21.0);
        [self addSubview:leftWrap];
        self.leftButton = leftBtn;

        // Center title capsule (WCGlass signature centered pill)
        UIVisualEffectView *titleCap = wgpMakeFloatingCapsule(21.0);
        UILabel *tLbl = [[UILabel alloc] init];
        tLbl.text = title ?: @"WCGlass Plus";
        tLbl.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
        tLbl.textColor = [UIColor labelColor];
        tLbl.textAlignment = NSTextAlignmentCenter;
        tLbl.lineBreakMode = NSLineBreakByTruncatingTail;
        tLbl.translatesAutoresizingMaskIntoConstraints = NO;
        [titleCap.contentView addSubview:tLbl];
        [NSLayoutConstraint activateConstraints:@[
            [tLbl.topAnchor constraintEqualToAnchor:titleCap.contentView.topAnchor constant:8],
            [tLbl.bottomAnchor constraintEqualToAnchor:titleCap.contentView.bottomAnchor constant:-8],
            [tLbl.leadingAnchor constraintEqualToAnchor:titleCap.contentView.leadingAnchor constant:20],
            [tLbl.trailingAnchor constraintEqualToAnchor:titleCap.contentView.trailingAnchor constant:-20],
        ]];
        UIView *titleWrap = wgpWrapWithSoftShadow(titleCap, 21.0);
        [self addSubview:titleWrap];
        self.titleLabel = tLbl;

        // Right circular/pill capsule (e.g., 日志 / 生效)
        UIVisualEffectView *rightCap = wgpMakeFloatingCapsule(21.0);
        UIButton *rightBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        rightBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        [rightBtn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        rightBtn.translatesAutoresizingMaskIntoConstraints = NO;
        [rightCap.contentView addSubview:rightBtn];
        [NSLayoutConstraint activateConstraints:@[
            [rightBtn.topAnchor constraintEqualToAnchor:rightCap.contentView.topAnchor],
            [rightBtn.bottomAnchor constraintEqualToAnchor:rightCap.contentView.bottomAnchor],
            [rightBtn.leadingAnchor constraintEqualToAnchor:rightCap.contentView.leadingAnchor constant:12],
            [rightBtn.trailingAnchor constraintEqualToAnchor:rightCap.contentView.trailingAnchor constant:-12],
        ]];
        UIView *rightWrap = wgpWrapWithSoftShadow(rightCap, 21.0);
        [self addSubview:rightWrap];
        self.rightButton = rightBtn;
        self.rightCapsule = rightCap;
        self.rightWrap = rightWrap;

        [NSLayoutConstraint activateConstraints:@[
            [leftWrap.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
            [leftWrap.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8],
            [leftWrap.widthAnchor constraintEqualToConstant:42],
            [leftWrap.heightAnchor constraintEqualToConstant:42],

            [titleWrap.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [titleWrap.centerYAnchor constraintEqualToAnchor:leftWrap.centerYAnchor],
            [titleWrap.heightAnchor constraintEqualToConstant:42],
            [titleWrap.leadingAnchor constraintGreaterThanOrEqualToAnchor:leftWrap.trailingAnchor constant:10],
            [titleWrap.trailingAnchor constraintLessThanOrEqualToAnchor:rightWrap.leadingAnchor constant:-10],

            [rightWrap.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
            [rightWrap.centerYAnchor constraintEqualToAnchor:leftWrap.centerYAnchor],
            [rightWrap.heightAnchor constraintEqualToConstant:42],
            [rightWrap.widthAnchor constraintGreaterThanOrEqualToConstant:42],
        ]];

        [self setRightTitle:rightTitle];
    }
    return self;
}

- (void)setRightTitle:(nullable NSString *)rightTitle {
    if (rightTitle.length > 0) {
        self.rightWrap.hidden = NO;
        [self.rightButton setTitle:rightTitle forState:UIControlStateNormal];
    } else {
        self.rightWrap.hidden = YES;
    }
}

- (void)refreshFadeColors {
    UIColor *bg = [wgpPageBgColor() resolvedColorWithTraitCollection:self.traitCollection];
    self.topFadeLayer.colors = @[
        (id)[bg colorWithAlphaComponent:0.96].CGColor,
        (id)[bg colorWithAlphaComponent:0.78].CGColor,
        (id)[bg colorWithAlphaComponent:0.0].CGColor
    ];
    self.topFadeLayer.locations = @[@0.0, @0.65, @1.0];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.topFadeLayer.frame = self.bounds;
}

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshFadeColors];
}
#pragma clang diagnostic pop

@end

#pragma mark - WGPGlassSearchBar

@interface WGPGlassSearchBar ()
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, strong) UIVisualEffectView *pillView;
@end

@implementation WGPGlassSearchBar

- (instancetype)initWithPlaceholder:(NSString *)placeholder {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];

        UIVisualEffectView *pill = wgpMakeFloatingCapsule(23.0);
        UIView *wrap = wgpWrapWithSoftShadow(pill, 23.0);
        [self addSubview:wrap];
        self.pillView = pill;

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
        icon.tintColor = [UIColor secondaryLabelColor];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;

        UITextField *tf = [[UITextField alloc] init];
        tf.placeholder = placeholder ?: @"搜索插件设置";
        tf.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
        tf.textColor = [UIColor labelColor];
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.returnKeyType = UIReturnKeySearch;
        tf.delegate = self;
        tf.translatesAutoresizingMaskIntoConstraints = NO;
        [tf addTarget:self action:@selector(onTextChanged) forControlEvents:UIControlEventEditingChanged];
        self.textField = tf;

        [pill.contentView addSubview:icon];
        [pill.contentView addSubview:tf];

        [NSLayoutConstraint activateConstraints:@[
            [wrap.topAnchor constraintEqualToAnchor:self.topAnchor],
            [wrap.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [wrap.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [wrap.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [wrap.heightAnchor constraintEqualToConstant:46],

            [icon.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor constant:16],
            [icon.centerYAnchor constraintEqualToAnchor:pill.contentView.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:18],
            [icon.heightAnchor constraintEqualToConstant:18],

            [tf.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:10],
            [tf.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor constant:-12],
            [tf.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor],
            [tf.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor],
        ]];
    }
    return self;
}

- (void)onTextChanged {
    if (self.onQueryChanged) {
        self.onQueryChanged(self.textField.text ?: @"");
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

@end

#pragma mark - WGPGlassRowItem

@implementation WGPGlassRowItem

+ (instancetype)navItemWithIcon:(NSString *)icon
                          title:(NSString *)title
                       subtitle:(nullable NSString *)subtitle
                         detail:(nullable NSString *)detail
                       keywords:(nullable NSString *)keywords
                          onTap:(void (^)(void))onTap {
    WGPGlassRowItem *it = [[WGPGlassRowItem alloc] init];
    it.iconName = icon;
    it.title = title;
    it.subtitle = subtitle;
    it.detailText = detail;
    it.searchKeywords = keywords;
    it.showChevron = YES;
    it.onTap = onTap;
    return it;
}

+ (instancetype)switchItemWithIcon:(NSString *)icon
                             title:(NSString *)title
                          subtitle:(nullable NSString *)subtitle
                              isOn:(BOOL)isOn
                          keywords:(nullable NSString *)keywords
                          onChange:(void (^)(BOOL isOn))onChange {
    WGPGlassRowItem *it = [[WGPGlassRowItem alloc] init];
    it.iconName = icon;
    it.title = title;
    it.subtitle = subtitle;
    it.isSwitch = YES;
    it.switchOn = isOn;
    it.showChevron = NO;
    it.searchKeywords = keywords;
    it.onSwitchChanged = onChange;
    return it;
}

@end

#pragma mark - Internal Row Control

@interface WGPGlassRowControl : UIControl
@property (nonatomic, strong) WGPGlassRowItem *item;
@property (nonatomic, strong, nullable) UISwitch *toggleSwitch;
@end

@implementation WGPGlassRowControl

- (instancetype)initWithItem:(WGPGlassRowItem *)item {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _item = item;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];

        // Minimalist monochrome circular/squircle SF Symbol badge matching WCGlass 5.0.0
        UIView *badge = [[UIView alloc] init];
        badge.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
            return tc.userInterfaceStyle == UIUserInterfaceStyleDark
                ? [UIColor colorWithWhite:1.0 alpha:0.10]
                : [UIColor colorWithWhite:0.0 alpha:0.055];
        }];
        badge.layer.cornerRadius = 11.0;
        badge.userInteractionEnabled = NO;
        badge.translatesAutoresizingMaskIntoConstraints = NO;

        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.5 weight:UIImageSymbolWeightMedium];
        UIImage *sym = [UIImage systemImageNamed:item.iconName withConfiguration:symCfg]
                    ?: [UIImage systemImageNamed:@"sparkles" withConfiguration:symCfg];
        UIImageView *iv = [[UIImageView alloc] initWithImage:sym];
        iv.contentMode = UIViewContentModeScaleAspectFit;
        iv.tintColor = item.iconTintColor ?: [UIColor labelColor];
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        [badge addSubview:iv];
        [self addSubview:badge];

        UILabel *tLbl = [[UILabel alloc] init];
        tLbl.text = item.title;
        tLbl.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
        tLbl.textColor = item.titleColor ?: [UIColor labelColor];
        tLbl.numberOfLines = 1;
        tLbl.translatesAutoresizingMaskIntoConstraints = NO;

        UIStackView *textStack = [[UIStackView alloc] init];
        textStack.axis = UILayoutConstraintAxisVertical;
        textStack.spacing = 2.5;
        textStack.userInteractionEnabled = NO;
        textStack.translatesAutoresizingMaskIntoConstraints = NO;
        [textStack addArrangedSubview:tLbl];

        if (item.subtitle.length > 0) {
            UILabel *sLbl = [[UILabel alloc] init];
            sLbl.text = item.subtitle;
            sLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
            sLbl.textColor = [UIColor secondaryLabelColor];
            sLbl.numberOfLines = 2;
            [textStack addArrangedSubview:sLbl];
        }
        [self addSubview:textStack];

        UIView *trailingView = nil;
        if (item.isSwitch) {
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = item.switchOn;
            sw.translatesAutoresizingMaskIntoConstraints = NO;
            [sw addTarget:self action:@selector(onSwitchValueChanged:) forControlEvents:UIControlEventValueChanged];
            [self addSubview:sw];
            self.toggleSwitch = sw;
            trailingView = sw;
        } else {
            UIStackView *rightStack = [[UIStackView alloc] init];
            rightStack.axis = UILayoutConstraintAxisHorizontal;
            rightStack.spacing = 6.0;
            rightStack.alignment = UIStackViewAlignmentCenter;
            rightStack.userInteractionEnabled = NO;
            rightStack.translatesAutoresizingMaskIntoConstraints = NO;

            if (item.detailText.length > 0) {
                UILabel *dLbl = [[UILabel alloc] init];
                dLbl.text = item.detailText;
                dLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
                dLbl.textColor = [UIColor secondaryLabelColor];
                dLbl.textAlignment = NSTextAlignmentRight;
                [dLbl setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
                [rightStack addArrangedSubview:dLbl];
            }
            if (item.showChevron) {
                UIImageSymbolConfiguration *chCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.5 weight:UIImageSymbolWeightSemibold];
                UIImageView *ch = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:chCfg]];
                ch.tintColor = [UIColor tertiaryLabelColor];
                [rightStack addArrangedSubview:ch];
            }
            [self addSubview:rightStack];
            trailingView = rightStack;

            [self addTarget:self action:@selector(onRowTapped) forControlEvents:UIControlEventTouchUpInside];
        }

        [NSLayoutConstraint activateConstraints:@[
            [badge.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [badge.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [badge.widthAnchor constraintEqualToConstant:34],
            [badge.heightAnchor constraintEqualToConstant:34],

            [iv.centerXAnchor constraintEqualToAnchor:badge.centerXAnchor],
            [iv.centerYAnchor constraintEqualToAnchor:badge.centerYAnchor],
            [iv.widthAnchor constraintEqualToConstant:20],
            [iv.heightAnchor constraintEqualToConstant:20],

            [textStack.leadingAnchor constraintEqualToAnchor:badge.trailingAnchor constant:13],
            [textStack.topAnchor constraintEqualToAnchor:self.topAnchor constant:12],
            [textStack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12],
            [textStack.trailingAnchor constraintLessThanOrEqualToAnchor:trailingView.leadingAnchor constant:-10],

            [trailingView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [trailingView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [self.heightAnchor constraintGreaterThanOrEqualToConstant:58],
        ]];
    }
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (self.item.isSwitch) return;
    [UIView animateWithDuration:0.12 animations:^{
        self.backgroundColor = highlighted
            ? [[UIColor labelColor] colorWithAlphaComponent:0.06]
            : [UIColor clearColor];
    }];
}

- (void)onRowTapped {
    [WGPCommon hapticLight];
    if (self.item.onTap) self.item.onTap();
}

- (void)onSwitchValueChanged:(UISwitch *)sw {
    [WGPCommon hapticLight];
    if (self.item.onSwitchChanged) self.item.onSwitchChanged(sw.isOn);
}

@end

#pragma mark - WGPGlassCardGroup

@implementation WGPGlassCardGroup

- (instancetype)initWithTitle:(nullable NSString *)sectionTitle
                       footer:(nullable NSString *)footerText
                        items:(NSArray<WGPGlassRowItem *> *)items {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        UIStackView *outer = [[UIStackView alloc] init];
        outer.axis = UILayoutConstraintAxisVertical;
        outer.spacing = 7.0;
        outer.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:outer];

        [NSLayoutConstraint activateConstraints:@[
            [outer.topAnchor constraintEqualToAnchor:self.topAnchor],
            [outer.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [outer.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [outer.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];

        if (sectionTitle.length > 0) {
            UIView *hdrWrap = [[UIView alloc] init];
            UILabel *hdr = [[UILabel alloc] init];
            hdr.text = sectionTitle;
            hdr.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
            hdr.textColor = [UIColor secondaryLabelColor];
            hdr.translatesAutoresizingMaskIntoConstraints = NO;
            [hdrWrap addSubview:hdr];
            [NSLayoutConstraint activateConstraints:@[
                [hdr.topAnchor constraintEqualToAnchor:hdrWrap.topAnchor constant:4],
                [hdr.bottomAnchor constraintEqualToAnchor:hdrWrap.bottomAnchor],
                [hdr.leadingAnchor constraintEqualToAnchor:hdrWrap.leadingAnchor constant:10],
                [hdr.trailingAnchor constraintEqualToAnchor:hdrWrap.trailingAnchor constant:-10],
            ]];
            [outer addArrangedSubview:hdrWrap];
        }

        UIView *card = [[UIView alloc] init];
        card.backgroundColor = wgpCardFillColor();
        card.layer.cornerRadius = 22.0;
        card.clipsToBounds = YES;
        card.layer.borderWidth = 0.6;
        card.layer.borderColor = [[UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
            return tc.userInterfaceStyle == UIUserInterfaceStyleDark
                ? [UIColor colorWithWhite:1.0 alpha:0.10]
                : [UIColor colorWithWhite:1.0 alpha:0.80];
        }] CGColor];

        UIStackView *rowsStack = [[UIStackView alloc] init];
        rowsStack.axis = UILayoutConstraintAxisVertical;
        rowsStack.spacing = 0.0;
        rowsStack.translatesAutoresizingMaskIntoConstraints = NO;
        [card addSubview:rowsStack];

        [NSLayoutConstraint activateConstraints:@[
            [rowsStack.topAnchor constraintEqualToAnchor:card.topAnchor],
            [rowsStack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
            [rowsStack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
            [rowsStack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        ]];

        for (NSUInteger i = 0; i < items.count; i++) {
            WGPGlassRowControl *row = [[WGPGlassRowControl alloc] initWithItem:items[i]];
            [rowsStack addArrangedSubview:row];
            if (i + 1 < items.count) {
                UIView *sepWrap = [[UIView alloc] init];
                sepWrap.translatesAutoresizingMaskIntoConstraints = NO;
                [sepWrap.heightAnchor constraintEqualToConstant:0.5].active = YES;
                UIView *line = [[UIView alloc] init];
                line.backgroundColor = [[UIColor separatorColor] colorWithAlphaComponent:0.45];
                line.translatesAutoresizingMaskIntoConstraints = NO;
                [sepWrap addSubview:line];
                [NSLayoutConstraint activateConstraints:@[
                    [line.topAnchor constraintEqualToAnchor:sepWrap.topAnchor],
                    [line.bottomAnchor constraintEqualToAnchor:sepWrap.bottomAnchor],
                    [line.leadingAnchor constraintEqualToAnchor:sepWrap.leadingAnchor constant:61],
                    [line.trailingAnchor constraintEqualToAnchor:sepWrap.trailingAnchor constant:-14],
                ]];
                [rowsStack addArrangedSubview:sepWrap];
            }
        }
        [outer addArrangedSubview:card];

        if (footerText.length > 0) {
            UIView *ftrWrap = [[UIView alloc] init];
            UILabel *ftr = [[UILabel alloc] init];
            ftr.text = footerText;
            ftr.font = [UIFont systemFontOfSize:12.0];
            ftr.textColor = [UIColor secondaryLabelColor];
            ftr.numberOfLines = 0;
            ftr.translatesAutoresizingMaskIntoConstraints = NO;
            [ftrWrap addSubview:ftr];
            [NSLayoutConstraint activateConstraints:@[
                [ftr.topAnchor constraintEqualToAnchor:ftrWrap.topAnchor constant:2],
                [ftr.bottomAnchor constraintEqualToAnchor:ftrWrap.bottomAnchor],
                [ftr.leadingAnchor constraintEqualToAnchor:ftrWrap.leadingAnchor constant:12],
                [ftr.trailingAnchor constraintEqualToAnchor:ftrWrap.trailingAnchor constant:-12],
            ]];
            [outer addArrangedSubview:ftrWrap];
        }
    }
    return self;
}

@end

#pragma mark - WGPGlassPageViewController

@interface WGPGlassPageViewController ()
@property (nonatomic, copy) NSString *initialTitle;
@property (nonatomic, copy, nullable) NSString *initialRightTitle;
@property (nonatomic, assign) BOOL showSearchBarFlag;
@property (nonatomic, strong) WGPGlassNavBar *glassNavBar;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong, nullable) WGPGlassSearchBar *bottomSearchBar;
@property (nonatomic, strong) NSLayoutConstraint *searchBarBottomConstraint;
@end

@implementation WGPGlassPageViewController

- (instancetype)initWithPageTitle:(NSString *)title
                       rightTitle:(nullable NSString *)rightTitle
                   showSearchBar:(BOOL)showSearch {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _initialTitle = [title copy];
        _initialRightTitle = [rightTitle copy];
        _showSearchBarFlag = showSearch;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = wgpPageBgColor();

    UIScrollView *sv = [[UIScrollView alloc] init];
    sv.translatesAutoresizingMaskIntoConstraints = NO;
    sv.alwaysBounceVertical = YES;
    sv.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:sv];
    self.scrollView = sv;

    UIStackView *st = [[UIStackView alloc] init];
    st.axis = UILayoutConstraintAxisVertical;
    st.spacing = 16.0;
    st.translatesAutoresizingMaskIntoConstraints = NO;
    [sv addSubview:st];
    self.contentStack = st;

    BOOL isRootModal = (self.navigationController == nil || self.navigationController.viewControllers.firstObject == self);
    WGPGlassNavBar *nav = [[WGPGlassNavBar alloc] initWithTitle:self.initialTitle
                                                        isModal:isRootModal
                                                     rightTitle:self.initialRightTitle];
    [nav.leftButton addTarget:self action:@selector(onNavLeftTapped) forControlEvents:UIControlEventTouchUpInside];
    [nav.rightButton addTarget:self action:@selector(onNavRightTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:nav];
    self.glassNavBar = nav;

    CGFloat bottomPad = self.showSearchBarFlag ? 86.0 : 30.0;
    [NSLayoutConstraint activateConstraints:@[
        [nav.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [nav.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [nav.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [nav.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:58],

        [sv.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [sv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [sv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [sv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

        [st.topAnchor constraintEqualToAnchor:sv.contentLayoutGuide.topAnchor constant:68],
        [st.bottomAnchor constraintEqualToAnchor:sv.contentLayoutGuide.bottomAnchor constant:-bottomPad],
        [st.leadingAnchor constraintEqualToAnchor:sv.frameLayoutGuide.leadingAnchor constant:16],
        [st.trailingAnchor constraintEqualToAnchor:sv.frameLayoutGuide.trailingAnchor constant:-16],
    ]];

    if (self.showSearchBarFlag) {
        WGPGlassSearchBar *sb = [[WGPGlassSearchBar alloc] initWithPlaceholder:@"搜索插件设置"];
        __weak WGPGlassPageViewController *weakSelf = self;
        sb.onQueryChanged = ^(NSString *q) {
            [weakSelf onSearchQueryChanged:q];
        };
        [self.view addSubview:sb];
        self.bottomSearchBar = sb;

        NSLayoutConstraint *bot = [sb.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10];
        self.searchBarBottomConstraint = bot;
        [NSLayoutConstraint activateConstraints:@[
            [sb.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
            [sb.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
            bot,
        ]];

        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(onKeyboardFrameChange:) name:UIKeyboardWillChangeFrameNotification object:nil];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:animated];
    self.navigationController.interactivePopGestureRecognizer.delegate = nil;
    self.navigationController.interactivePopGestureRecognizer.enabled = YES;
}

- (void)onKeyboardFrameChange:(NSNotification *)note {
    if (!self.bottomSearchBar) return;
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    double dur = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    CGRect conv = [self.view convertRect:endFrame fromView:nil];
    CGFloat overlap = MAX(0.0, self.view.bounds.size.height - conv.origin.y);
    CGFloat safeBot = self.view.safeAreaInsets.bottom;
    self.searchBarBottomConstraint.constant = overlap > 10.0 ? -(overlap - safeBot + 10.0) : -10.0;
    [UIView animateWithDuration:MAX(0.18, dur) animations:^{
        [self.view layoutIfNeeded];
    }];
}

- (void)onNavLeftTapped {
    [WGPCommon hapticLight];
    if (self.navigationController && self.navigationController.viewControllers.count > 1) {
        [self.navigationController popViewControllerAnimated:YES];
    } else if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)onNavRightTapped {
    // Subclasses override
}

- (void)onSearchQueryChanged:(__unused NSString *)query {
    // Subclasses override
}

- (void)clearContentStack {
    NSArray<UIView *> *existing = [self.contentStack.arrangedSubviews copy];
    for (UIView *v in existing) {
        [self.contentStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
}

- (void)addCardGroup:(WGPGlassCardGroup *)group {
    [self.contentStack addArrangedSubview:group];
}

- (void)addCustomCardView:(UIView *)view {
    [self.contentStack addArrangedSubview:view];
}

- (void)presentAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentControllerSafely:ac];
}

- (void)presentControllerSafely:(UIViewController *)vc {
    if (vc.popoverPresentationController && !vc.popoverPresentationController.sourceView && !vc.popoverPresentationController.barButtonItem) {
        vc.popoverPresentationController.sourceView = self.view;
        vc.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5, self.view.bounds.size.height * 0.5, 1, 1);
        vc.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:vc animated:YES completion:nil];
}

@end
