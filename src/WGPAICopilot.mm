#import "WGPAICopilot.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"
#import "WGPGlassUI.h"
#import "WGPPrivacyGuard.h"
#import "WGPBubbleEngine.h"
#import "WGPExportAndCalendar.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#pragma mark - SSE Stream Delegate

@interface WGPStreamTaskHandler : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, strong) NSMutableData *rawAccum;
@property (nonatomic, strong) NSMutableData *lineBuffer;
@property (nonatomic, strong) NSMutableString *contentAccum;
@property (nonatomic, strong) NSMutableString *reasoningAccum;
@property (nonatomic, copy, nullable) WGPAIStreamDeltaHandler onDelta;
@property (nonatomic, copy, nullable) WGPAICompletion onComplete;
@property (nonatomic, assign) NSInteger statusCode;
@property (nonatomic, assign) BOOL sawSSE;
@property (nonatomic, assign) BOOL finished;
@end

@implementation WGPStreamTaskHandler

- (instancetype)init {
    self = [super init];
    if (self) {
        _rawAccum = [NSMutableData data];
        _lineBuffer = [NSMutableData data];
        _contentAccum = [NSMutableString string];
        _reasoningAccum = [NSMutableString string];
    }
    return self;
}

- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)dataTask
didReceiveResponse:(NSURLResponse *)response
 completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        self.statusCode = ((NSHTTPURLResponse *)response).statusCode;
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)processSSELine:(NSString *)line {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || ![trimmed hasPrefix:@"data:"]) return;
    self.sawSSE = YES;

    NSString *payload = [[trimmed substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([payload isEqualToString:@"[DONE]"]) return;

    NSData *jsonData = [payload dataUsingEncoding:NSUTF8StringEncoding];
    if (jsonData.length == 0) return;
    id obj = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return;

    NSArray *choices = obj[@"choices"];
    if (![choices isKindOfClass:[NSArray class]] || choices.count == 0) return;
    NSDictionary *delta = choices[0][@"delta"];
    if (![delta isKindOfClass:[NSDictionary class]]) return;

    NSString *rc = delta[@"reasoning_content"];
    if ([rc isKindOfClass:[NSString class]] && rc.length > 0) {
        [self.reasoningAccum appendString:rc];
        if (self.onDelta) self.onDelta(rc, YES);
    }
    NSString *ct = delta[@"content"];
    if ([ct isKindOfClass:[NSString class]] && ct.length > 0) {
        [self.contentAccum appendString:ct];
        if (self.onDelta) self.onDelta(ct, NO);
    }
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    if (self.rawAccum.length < 256 * 1024) {
        [self.rawAccum appendData:data];
    }
    [self.lineBuffer appendData:data];

    // Extract complete lines split by '\n' safely without breaking multi-byte UTF-8
    const uint8_t *bytes = (const uint8_t *)self.lineBuffer.bytes;
    NSUInteger len = self.lineBuffer.length;
    NSUInteger start = 0;
    for (NSUInteger i = 0; i < len; i++) {
        if (bytes[i] == '\n') {
            NSData *lineData = [NSData dataWithBytes:bytes + start length:i - start];
            NSString *lineStr = [[NSString alloc] initWithData:lineData encoding:NSUTF8StringEncoding];
            if (lineStr) [self processSSELine:lineStr];
            start = i + 1;
        }
    }
    if (start > 0) {
        [self.lineBuffer replaceBytesInRange:NSMakeRange(0, start) withBytes:NULL length:0];
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(nullable NSError *)error {
    if (self.finished) return;
    self.finished = YES;

    if (self.lineBuffer.length > 0) {
        NSString *tail = [[NSString alloc] initWithData:self.lineBuffer encoding:NSUTF8StringEncoding];
        if (tail) [self processSSELine:tail];
    }

    if (error && error.code == NSURLErrorCancelled) {
        if (self.contentAccum.length > 0) {
            if (self.onComplete) self.onComplete([self.contentAccum copy], nil);
        } else {
            if (self.onComplete) self.onComplete(nil, [NSError errorWithDomain:@"WGP" code:NSURLErrorCancelled userInfo:@{NSLocalizedDescriptionKey: @"已手动停止生成"}]);
        }
        [session finishTasksAndInvalidate];
        return;
    }

    if (error) {
        if (self.onComplete) self.onComplete(nil, error);
        [session finishTasksAndInvalidate];
        return;
    }

    if (self.sawSSE && self.contentAccum.length > 0) {
        NSString *finalStr = [self.contentAccum stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (self.onComplete) self.onComplete(finalStr, nil);
        [session finishTasksAndInvalidate];
        return;
    }

    // Fallback: parse as standard non-stream JSON response (or API error JSON)
    id obj = self.rawAccum.length > 0 ? [NSJSONSerialization JSONObjectWithData:self.rawAccum options:0 error:nil] : nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        if (dict[@"error"]) {
            id e = dict[@"error"];
            NSString *msg = [e isKindOfClass:[NSDictionary class]] ? (e[@"message"] ?: [e description]) : [e description];
            if (self.onComplete) self.onComplete(nil, [NSError errorWithDomain:@"WGP" code:self.statusCode userInfo:@{NSLocalizedDescriptionKey: msg}]);
            [session finishTasksAndInvalidate];
            return;
        }
        NSArray *choices = dict[@"choices"];
        if ([choices isKindOfClass:[NSArray class]] && choices.count > 0) {
            NSDictionary *msg = choices[0][@"message"];
            NSString *c = [msg isKindOfClass:[NSDictionary class]] ? msg[@"content"] : nil;
            if ([c isKindOfClass:[NSString class]] && c.length > 0) {
                if (self.onComplete) self.onComplete([c stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]], nil);
                [session finishTasksAndInvalidate];
                return;
            }
        }
    }

    NSString *raw = [[NSString alloc] initWithData:self.rawAccum encoding:NSUTF8StringEncoding] ?: @"";
    NSString *snip = raw.length > 180 ? [raw substringToIndex:180] : raw;
    if (self.onComplete) {
        self.onComplete(nil, [NSError errorWithDomain:@"WGP" code:self.statusCode ?: -3 userInfo:@{
            NSLocalizedDescriptionKey: snip.length > 0 ? [NSString stringWithFormat:@"HTTP %ld: %@", (long)self.statusCode, snip] : @"服务器未返回有效内容"
        }]);
    }
    [session finishTasksAndInvalidate];
}

@end

#pragma mark - Searchable Model Picker VC (WCGlass Liquid Glass Style)

@interface WGPModelPickerViewController : WGPGlassPageViewController
@property (nonatomic, copy) NSArray<NSString *> *allModels;
@property (nonatomic, copy) NSString *currentFilter;
@property (nonatomic, copy, nullable) void (^onModelPicked)(NSString *modelID);
@end

@implementation WGPModelPickerViewController

- (instancetype)initWithModels:(NSArray<NSString *> *)models onPicked:(nullable void (^)(NSString *))onPicked {
    self = [super initWithPageTitle:@"一键选择模型" rightTitle:@"刷新" showSearchBar:YES];
    if (self) {
        _allModels = [models copy] ?: @[];
        _currentFilter = @"";
        _onModelPicked = [onPicked copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.bottomSearchBar.textField.placeholder = [NSString stringWithFormat:@"筛选模型（共 %lu 个）", (unsigned long)self.allModels.count];
    [self rebuildModelList];
    if (self.allModels.count == 0) {
        [self onNavRightTapped];
    }
}

- (void)onNavRightTapped {
    [WGPCommon hapticLight];
    [WGPCommon showToast:@"正在从接口拉取模型列表..."];
    __weak WGPModelPickerViewController *weakSelf = self;
    [[WGPAICopilot shared] fetchAvailableModelsWithCompletion:^(NSArray<NSString *> * _Nullable models, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            WGPModelPickerViewController *ss = weakSelf;
            if (!ss) return;
            if (error) {
                [ss presentAlertWithTitle:@"拉取模型失败" message:error.localizedDescription ?: @"请检查 Base URL 与 API Key"];
            } else {
                ss.allModels = models ?: @[];
                ss.bottomSearchBar.textField.placeholder = [NSString stringWithFormat:@"筛选模型（共 %lu 个）", (unsigned long)ss.allModels.count];
                [ss rebuildModelList];
                [WGPCommon showToast:[NSString stringWithFormat:@"已拉取 %lu 个可用模型", (unsigned long)ss.allModels.count]];
            }
        });
    }];
}

- (void)onSearchQueryChanged:(NSString *)query {
    self.currentFilter = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    [self rebuildModelList];
}

- (void)rebuildModelList {
    [self clearContentStack];
    NSString *currentModel = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@""];
    NSMutableArray<WGPGlassRowItem *> *rows = [NSMutableArray array];

    NSString *q = self.currentFilter.lowercaseString;
    NSInteger cap = 150;
    for (NSString *m in self.allModels) {
        if (q.length > 0 && [m.lowercaseString rangeOfString:q].location == NSNotFound) continue;
        BOOL isCur = [m isEqualToString:currentModel];
        __weak WGPModelPickerViewController *weakSelf = self;
        WGPGlassRowItem *it = [WGPGlassRowItem navItemWithIcon:(isCur ? @"checkmark.circle.fill" : @"cpu")
                                                         title:m
                                                      subtitle:(isCur ? @"当前正在使用" : nil)
                                                        detail:(isCur ? @"已选中" : nil)
                                                      keywords:m
                                                         onTap:^{
            [[NSUserDefaults standardUserDefaults] setObject:m forKey:kWGPPrefAIModel];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [WGPCommon hapticMedium];
            [WGPCommon showToast:[NSString stringWithFormat:@"已切换模型：%@", m]];
            if (weakSelf.onModelPicked) weakSelf.onModelPicked(m);
            [weakSelf onNavLeftTapped];
        }];
        it.showChevron = NO;
        if (isCur) it.iconTintColor = [UIColor systemBlueColor];
        [rows addObject:it];
        if ((NSInteger)rows.count >= cap) break;
    }

    if (rows.count == 0) {
        WGPGlassRowItem *empty = [WGPGlassRowItem navItemWithIcon:@"magnifyingglass"
                                                            title:(self.allModels.count == 0 ? @"暂无缓存模型，点右上角「刷新」拉取" : @"没有匹配的模型")
                                                         subtitle:@"支持 OpenAI / DeepSeek / Gemini / 硅基流动 / OpenRouter / Ollama"
                                                           detail:nil
                                                         keywords:nil
                                                            onTap:^{
            [self onNavRightTapped];
        }];
        [rows addObject:empty];
    }

    NSString *hdr = [NSString stringWithFormat:@"可用模型（匹配 %lu / 总计 %lu）",
                     (unsigned long)rows.count, (unsigned long)self.allModels.count];
    [self addCardGroup:[[WGPGlassCardGroup alloc] initWithTitle:hdr footer:nil items:rows]];
}

@end

#pragma mark - Streaming AI Result Sheet with Candidate Reply Chips

@interface WGPAIResultViewController : UIViewController <UITextFieldDelegate>
@property (nonatomic, copy) NSString *sheetTitle;
@property (nonatomic, copy) NSString *resultText;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *conversation;
@property (nonatomic, weak, nullable) UIViewController *sourceChatVC;
@property (nonatomic, assign) BOOL allowFillInput;
@property (nonatomic, assign) BOOL parseCandidateChips;
@property (nonatomic, strong, nullable) NSURLSessionDataTask *activeTask;

@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIButton *stopBtn;
@property (nonatomic, strong) UIStackView *candidatesStack;
@property (nonatomic, strong) UITextField *followUpField;
@property (nonatomic, strong) UIButton *sendFollowUpBtn;
@property (nonatomic, strong) NSMutableString *liveContentBuf;
@property (nonatomic, strong) NSMutableString *liveReasoningBuf;
@end

@implementation WGPAIResultViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.liveContentBuf = [NSMutableString string];
    self.liveReasoningBuf = [NSMutableString string];

    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
    bg.frame = self.view.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:bg];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = self.sheetTitle ?: @"AI 副驾";
    titleLbl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:titleLbl];

    UIButton *stopBtn = [WGPCommon makeGlassPillButtonWithTitle:@"停止" filled:NO];
    [stopBtn setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    stopBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [stopBtn addTarget:self action:@selector(onStopGenerating) forControlEvents:UIControlEventTouchUpInside];
    [bg.contentView addSubview:stopBtn];
    self.stopBtn = stopBtn;

    UIButton *closeBtn = [WGPCommon makeGlassPillButtonWithTitle:@"关闭" filled:NO];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    [bg.contentView addSubview:closeBtn];

    self.textView = [[UITextView alloc] init];
    self.textView.editable = NO;
    self.textView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    self.textView.layer.cornerRadius = 18.0;
    self.textView.font = [UIFont systemFontOfSize:15.0];
    self.textView.textColor = [UIColor labelColor];
    self.textView.textContainerInset = UIEdgeInsetsMake(14, 14, 14, 14);
    self.textView.text = self.resultText.length > 0 ? self.resultText : @"正在连接模型流式生成...";
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:self.textView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:self.spinner];
    if (self.resultText.length == 0) [self.spinner startAnimating];

    // Optional candidate reply buttons stack (for 3-candidate mode)
    self.candidatesStack = [[UIStackView alloc] init];
    self.candidatesStack.axis = UILayoutConstraintAxisVertical;
    self.candidatesStack.spacing = 6.0;
    self.candidatesStack.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:self.candidatesStack];

    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.spacing = 10;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    btnRow.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *copyBtn = [WGPCommon makeGlassPillButtonWithTitle:@"复制全文" filled:NO];
    [copyBtn addTarget:self action:@selector(onCopy) forControlEvents:UIControlEventTouchUpInside];
    [btnRow addArrangedSubview:copyBtn];

    if (self.allowFillInput) {
        UIButton *fillBtn = [WGPCommon makeGlassPillButtonWithTitle:@"填入输入框" filled:YES];
        [fillBtn addTarget:self action:@selector(onFillInput) forControlEvents:UIControlEventTouchUpInside];
        [btnRow addArrangedSubview:fillBtn];
    }
    [bg.contentView addSubview:btnRow];

    UIStackView *askRow = [[UIStackView alloc] init];
    askRow.axis = UILayoutConstraintAxisHorizontal;
    askRow.spacing = 8;
    askRow.translatesAutoresizingMaskIntoConstraints = NO;

    self.followUpField = [[UITextField alloc] init];
    self.followUpField.placeholder = @"继续追问或要求修改语气...";
    self.followUpField.borderStyle = UITextBorderStyleRoundedRect;
    self.followUpField.font = [UIFont systemFontOfSize:14];
    self.followUpField.returnKeyType = UIReturnKeySend;
    self.followUpField.delegate = self;
    [askRow addArrangedSubview:self.followUpField];

    self.sendFollowUpBtn = [WGPCommon makeGlassPillButtonWithTitle:@"追问" filled:YES];
    [self.sendFollowUpBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.sendFollowUpBtn addTarget:self action:@selector(onFollowUp) forControlEvents:UIControlEventTouchUpInside];
    [askRow addArrangedSubview:self.sendFollowUpBtn];
    [bg.contentView addSubview:askRow];

    [NSLayoutConstraint activateConstraints:@[
        [titleLbl.topAnchor constraintEqualToAnchor:bg.contentView.safeAreaLayoutGuide.topAnchor constant:16],
        [titleLbl.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:18],
        [titleLbl.trailingAnchor constraintLessThanOrEqualToAnchor:stopBtn.leadingAnchor constant:-8],

        [closeBtn.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],

        [stopBtn.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [stopBtn.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor constant:-8],

        [self.textView.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:14],
        [self.textView.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],

        [self.spinner.topAnchor constraintEqualToAnchor:self.textView.topAnchor constant:14],
        [self.spinner.trailingAnchor constraintEqualToAnchor:self.textView.trailingAnchor constant:-14],

        [self.candidatesStack.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:8],
        [self.candidatesStack.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [self.candidatesStack.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],

        [btnRow.topAnchor constraintEqualToAnchor:self.candidatesStack.bottomAnchor constant:10],
        [btnRow.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [btnRow.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],
        [btnRow.heightAnchor constraintEqualToConstant:40],

        [askRow.topAnchor constraintEqualToAnchor:btnRow.bottomAnchor constant:10],
        [askRow.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [askRow.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],
        [askRow.bottomAnchor constraintEqualToAnchor:bg.contentView.safeAreaLayoutGuide.bottomAnchor constant:-14],
        [askRow.heightAnchor constraintEqualToConstant:38],
    ]];
}

- (void)beginStreamingRequest {
    [self.liveContentBuf setString:@""];
    [self.liveReasoningBuf setString:@""];
    for (UIView *v in [self.candidatesStack.arrangedSubviews copy]) {
        [self.candidatesStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    self.stopBtn.hidden = NO;
    self.sendFollowUpBtn.enabled = NO;
    [self.spinner startAnimating];

    __weak WGPAIResultViewController *weakSelf = self;
    BOOL useStream = [WGPCommon boolForKey:kWGPPrefAIStreamEnabled defaultValue:YES];
    if (useStream) {
        self.activeTask = [[WGPAICopilot shared] streamMessages:self.conversation onDelta:^(NSString *delta, BOOL isReasoning) {
            dispatch_async(dispatch_get_main_queue(), ^{
                WGPAIResultViewController *ss = weakSelf;
                if (!ss) return;
                if (isReasoning) [ss.liveReasoningBuf appendString:delta];
                else [ss.liveContentBuf appendString:delta];

                NSMutableString *disp = [NSMutableString string];
                if (ss.liveReasoningBuf.length > 0) {
                    [disp appendFormat:@"[思考过程]\n%@\n\n---\n\n", ss.liveReasoningBuf];
                }
                [disp appendString:ss.liveContentBuf];
                ss.textView.text = disp;
                if (disp.length > 0) {
                    [ss.textView scrollRangeToVisible:NSMakeRange(disp.length - 1, 1)];
                }
            });
        } completion:^(NSString * _Nullable reply, NSError * _Nullable error) {
            [weakSelf finishWithReply:reply error:error];
        }];
    } else {
        [[WGPAICopilot shared] sendMessages:self.conversation completion:^(NSString * _Nullable reply, NSError * _Nullable error) {
            [weakSelf finishWithReply:reply error:error];
        }];
    }
}

- (void)finishWithReply:(nullable NSString *)reply error:(nullable NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.spinner stopAnimating];
        self.stopBtn.hidden = YES;
        self.sendFollowUpBtn.enabled = YES;
        self.activeTask = nil;

        if (error) {
            self.textView.text = [NSString stringWithFormat:@"请求失败：%@\n\n请检查 WCGlass Plus → AI 副驾配置中的 Base URL、API Key 与已选模型。", error.localizedDescription];
            return;
        }
        if (reply.length > 0) {
            self.resultText = reply;
            if (self.liveReasoningBuf.length > 0) {
                self.textView.text = [NSString stringWithFormat:@"[思考过程]\n%@\n\n---\n\n%@", self.liveReasoningBuf, reply];
            } else {
                self.textView.text = reply;
            }
            [self.conversation addObject:@{@"role": @"assistant", @"content": reply}];
            if (self.parseCandidateChips) {
                [self buildCandidateButtonsFromText:reply];
            }
        }
    });
}

- (void)buildCandidateButtonsFromText:(NSString *)text {
    NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<NSString *> *cands = [NSMutableArray array];
    for (NSString *raw in lines) {
        NSString *t = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length < 3) continue;
        // Strip leading numbering like "1. " / "2、" / "- "
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^(\\d+[\\.、\\)\\:]|[-•])\\s*" options:0 error:nil];
        NSString *clean = [re stringByReplacingMatchesInString:t options:0 range:NSMakeRange(0, t.length) withTemplate:@""];
        clean = [clean stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\"“”「」 "]];
        if (clean.length >= 2) {
            [cands addObject:clean];
            if (cands.count >= 3) break;
        }
    }
    if (cands.count == 0) return;

    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"点选一条直接填入微信输入框：";
    hint.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    hint.textColor = [UIColor secondaryLabelColor];
    [self.candidatesStack addArrangedSubview:hint];

    for (NSUInteger i = 0; i < cands.count; i++) {
        NSString *cand = cands[i];
        UIButton *btn = [WGPCommon makeGlassPillButtonWithTitle:[NSString stringWithFormat:@"%lu. %@", (unsigned long)(i + 1), cand] filled:NO];
        btn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        btn.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        btn.accessibilityValue = cand;
        [btn addTarget:self action:@selector(onCandidateChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.candidatesStack addArrangedSubview:btn];
    }
}

- (void)onCandidateChipTapped:(UIButton *)btn {
    NSString *textToFill = btn.accessibilityValue ?: @"";
    if (textToFill.length == 0) return;
    UIViewController *chatVC = self.sourceChatVC;
    [self dismissViewControllerAnimated:YES completion:^{
        if ([WGPWeChatBridge fillInputDraft:textToFill inChatVC:chatVC]) {
            [WGPCommon hapticMedium];
            [WGPCommon showToast:@"候选回复已填入输入框"];
        } else {
            [UIPasteboard generalPasteboard].string = textToFill;
            [WGPCommon showToast:@"已复制到剪贴板"];
        }
    }];
}

- (void)onStopGenerating {
    [self.activeTask cancel];
    self.stopBtn.hidden = YES;
}

- (void)onClose {
    [self.activeTask cancel];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)onCopy {
    if (self.resultText.length == 0) return;
    [UIPasteboard generalPasteboard].string = self.resultText;
    [WGPCommon hapticLight];
    [WGPCommon showToast:@"已复制到剪贴板"];
}

- (void)onFillInput {
    if (self.resultText.length == 0) return;
    NSString *textToFill = self.resultText;
    UIViewController *chatVC = self.sourceChatVC;
    [self dismissViewControllerAnimated:YES completion:^{
        if ([WGPWeChatBridge fillInputDraft:textToFill inChatVC:chatVC]) {
            [WGPCommon hapticMedium];
            [WGPCommon showToast:@"已填入输入框"];
        } else {
            [UIPasteboard generalPasteboard].string = textToFill;
            [WGPCommon showToast:@"未找到输入框，已复制到剪贴板"];
        }
    }];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self onFollowUp];
    return YES;
}

- (void)onFollowUp {
    NSString *q = [self.followUpField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) return;
    self.followUpField.text = @"";
    [self.followUpField resignFirstResponder];
    [self.conversation addObject:@{@"role": @"user", @"content": q}];
    self.textView.text = @"正在流式生成追问回复...";
    [self beginStreamingRequest];
}

@end

#pragma mark - Vision Image Picker Bridge

@interface WGPVisionPickerBridge : NSObject <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *instruction;
@property (nonatomic, weak, nullable) UIViewController *sourceChatVC;
@end

@implementation WGPVisionPickerBridge

- (void)handlePickedImageData:(NSData *)data {
    UIImage *img = [UIImage imageWithData:data];
    if (!img) {
        [WGPCommon showToast:@"图片读取失败"];
        return;
    }
    // Scale down to <= 1280px max side for fast Vision API upload
    CGFloat maxSide = 1280.0;
    CGFloat pxW = img.size.width * img.scale;
    CGFloat pxH = img.size.height * img.scale;
    UIImage *scaled = img;
    if (pxW > maxSide || pxH > maxSide || img.imageOrientation != UIImageOrientationUp) {
        CGFloat r = MIN(1.0, maxSide / MAX(pxW, pxH));
        CGSize sz = CGSizeMake(MAX(64, floor(pxW * r / 2.0)), MAX(64, floor(pxH * r / 2.0)));
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 2.0;
        fmt.opaque = YES;
        scaled = [[[UIGraphicsImageRenderer alloc] initWithSize:sz format:fmt] imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
            [img drawInRect:CGRectMake(0, 0, sz.width, sz.height)];
        }];
    }
    NSData *jpg = UIImageJPEGRepresentation(scaled, 0.80);
    if (jpg.length == 0) return;
    NSString *b64 = [jpg base64EncodedStringWithOptions:0];
    NSString *dataURI = [NSString stringWithFormat:@"data:image/jpeg;base64,%@", b64];

    NSMutableArray<NSDictionary<NSString *, id> *> *conv = [NSMutableArray array];
    [conv addObject:@{
        @"role": @"user",
        @"content": @[
            @{@"type": @"text", @"text": self.instruction ?: @"请详细解读这张图片并提炼要点。"},
            @{@"type": @"image_url", @"image_url": @{@"url": dataURI}}
        ]
    }];

    WGPAIResultViewController *resVC = [[WGPAIResultViewController alloc] init];
    resVC.sheetTitle = @"AI 识图问答";
    resVC.conversation = conv;
    resVC.sourceChatVC = self.sourceChatVC;
    resVC.allowFillInput = YES;
    resVC.modalPresentationStyle = UIModalPresentationPageSheet;
    [WGPCommon presentViewControllerSafely:resVC];
    [resVC beginStreamingRequest];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *res = results.firstObject;
    if (!res) return;
    NSItemProvider *prov = res.itemProvider;
    if ([prov hasItemConformingToTypeIdentifier:UTTypeImage.identifier]) {
        [prov loadDataRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSData * _Nullable data, NSError * _Nullable error) {
            if (data.length > 0) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self handlePickedImageData:data];
                });
            }
        }];
    }
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    if (!u) return;
    BOOL acc = [u startAccessingSecurityScopedResource];
    NSData *d = [NSData dataWithContentsOfURL:u];
    if (acc) [u stopAccessingSecurityScopedResource];
    if (d.length > 0) [self handlePickedImageData:d];
}

@end

#pragma mark - WGPAICopilot

@interface WGPAICopilot ()
@property (nonatomic, strong, nullable) WGPVisionPickerBridge *visionBridge;
@end

@implementation WGPAICopilot

+ (instancetype)shared {
    static WGPAICopilot *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[WGPAICopilot alloc] init];
    });
    return inst;
}

- (NSString *)normalizedBaseURL {
    NSString *base = [[WGPCommon stringForKey:kWGPPrefAIBaseURL defaultValue:@"https://api.deepseek.com/v1"]
                      stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/ \n\r\t"]];
    if ([base hasSuffix:@"/chat/completions"]) {
        base = [base substringToIndex:base.length - @"/chat/completions".length];
    }
    return base;
}

- (nullable NSMutableURLRequest *)buildChatRequestWithMessages:(NSArray<NSDictionary<NSString *, id> *> *)messages
                                                        stream:(BOOL)stream
                                                         error:(NSError * _Nullable * _Nullable)error {
    NSString *base = [self normalizedBaseURL];
    NSString *apiKey = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
    NSString *model  = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"];

    if (base.length == 0) {
        if (error) *error = [NSError errorWithDomain:@"WGP" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"未配置 AI Base URL"}];
        return nil;
    }
    NSURL *url = [NSURL URLWithString:[base stringByAppendingString:@"/chat/completions"]];
    if (!url) {
        if (error) *error = [NSError errorWithDomain:@"WGP" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"API URL 格式无效"}];
        return nil;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 60.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (stream) [req setValue:@"text/event-stream" forHTTPHeaderField:@"Accept"];
    if (apiKey.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", apiKey] forHTTPHeaderField:@"Authorization"];
    }

    NSDictionary *payload = @{
        @"model": model,
        @"messages": messages,
        @"temperature": @(0.55),
        @"stream": @(stream)
    };
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:error];
    return req.HTTPBody ? req : nil;
}

- (void)sendMessages:(NSArray<NSDictionary<NSString *, id> *> *)messages
          completion:(WGPAICompletion)completion {
    NSError *reqErr = nil;
    NSMutableURLRequest *req = [self buildChatRequestWithMessages:messages stream:NO error:&reqErr];
    if (!req) {
        completion(nil, reqErr);
        return;
    }

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) { completion(nil, error); return; }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (data.length == 0) {
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: @"服务器返回空响应"}]);
            return;
        }
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![obj isKindOfClass:[NSDictionary class]]) {
            NSString *raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            NSString *snip = raw.length > 180 ? [raw substringToIndex:180] : raw;
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"HTTP %ld: %@", (long)http.statusCode, snip]}]);
            return;
        }
        NSDictionary *dict = (NSDictionary *)obj;
        if (dict[@"error"]) {
            id e = dict[@"error"];
            NSString *msg = [e isKindOfClass:[NSDictionary class]] ? (e[@"message"] ?: [e description]) : [e description];
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: msg}]);
            return;
        }
        NSArray *choices = dict[@"choices"];
        if ([choices isKindOfClass:[NSArray class]] && choices.count > 0) {
            NSDictionary *msg = choices[0][@"message"];
            NSString *content = [msg isKindOfClass:[NSDictionary class]] ? msg[@"content"] : nil;
            if ([content isKindOfClass:[NSString class]] && content.length > 0) {
                completion([content stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]], nil);
                return;
            }
        }
        completion(nil, [NSError errorWithDomain:@"WGP" code:-3 userInfo:@{NSLocalizedDescriptionKey: @"响应中未找到有效回复内容"}]);
    }] resume];
}

- (nullable NSURLSessionDataTask *)streamMessages:(NSArray<NSDictionary<NSString *, id> *> *)messages
                                          onDelta:(WGPAIStreamDeltaHandler)onDelta
                                       completion:(WGPAICompletion)completion {
    NSError *reqErr = nil;
    NSMutableURLRequest *req = [self buildChatRequestWithMessages:messages stream:YES error:&reqErr];
    if (!req) {
        completion(nil, reqErr);
        return nil;
    }

    WGPStreamTaskHandler *handler = [[WGPStreamTaskHandler alloc] init];
    handler.onDelta = onDelta;
    handler.onComplete = completion;

    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.timeoutIntervalForRequest = 60.0;
    NSURLSession *sess = [NSURLSession sessionWithConfiguration:cfg delegate:handler delegateQueue:nil];
    NSURLSessionDataTask *task = [sess dataTaskWithRequest:req];
    [task resume];
    return task;
}

#pragma mark - One-Tap Fetch Available Models

- (NSArray<NSString *> *)parseModelIDsFromData:(NSData *)data {
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return @[];

    NSMutableSet<NSString *> *set = [NSMutableSet set];
    // OpenAI / DeepSeek / SiliconFlow / OpenRouter / Gemini OpenAI-compat: {"data": [{"id": "..."}]}
    NSArray *dataArr = obj[@"data"];
    if ([dataArr isKindOfClass:[NSArray class]]) {
        for (id it in dataArr) {
            if ([it isKindOfClass:[NSDictionary class]] && [it[@"id"] isKindOfClass:[NSString class]]) {
                NSString *mid = it[@"id"];
                if ([mid hasPrefix:@"models/"]) mid = [mid substringFromIndex:7];
                if (mid.length > 0) [set addObject:mid];
            } else if ([it isKindOfClass:[NSString class]] && ((NSString *)it).length > 0) {
                [set addObject:it];
            }
        }
    }
    // Ollama / Gemini native: {"models": [{"name": "..."}]}
    NSArray *modelsArr = obj[@"models"];
    if ([modelsArr isKindOfClass:[NSArray class]]) {
        for (id it in modelsArr) {
            if ([it isKindOfClass:[NSDictionary class]]) {
                NSString *mid = [it[@"name"] isKindOfClass:[NSString class]] ? it[@"name"] : it[@"id"];
                if ([mid isKindOfClass:[NSString class]]) {
                    if ([mid hasPrefix:@"models/"]) mid = [mid substringFromIndex:7];
                    if (mid.length > 0) [set addObject:mid];
                }
            }
        }
    }
    return [[set allObjects] sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}

- (void)fetchModelsFromURLString:(NSString *)urlStr
                          apiKey:(NSString *)apiKey
                   fallbackURL:(nullable NSString *)fallbackURL
                      completion:(WGPModelFetchCompletion)completion {
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) {
        completion(nil, [NSError errorWithDomain:@"WGP" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"模型列表 URL 无效"}]);
        return;
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"GET";
    req.timeoutInterval = 20.0;
    if (apiKey.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", apiKey] forHTTPHeaderField:@"Authorization"];
    }

    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (!error && data.length > 0 && http.statusCode >= 200 && http.statusCode < 300) {
            NSArray<NSString *> *models = [self parseModelIDsFromData:data];
            if (models.count > 0) {
                [[NSUserDefaults standardUserDefaults] setObject:models forKey:kWGPPrefAICachedModels];
                [[NSUserDefaults standardUserDefaults] synchronize];
                completion(models, nil);
                return;
            }
        }
        if (fallbackURL.length > 0) {
            [self fetchModelsFromURLString:fallbackURL apiKey:apiKey fallbackURL:nil completion:completion];
            return;
        }
        if (error) {
            completion(nil, error);
        } else {
            NSString *raw = data.length > 0 ? ([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"") : @"";
            NSString *snip = raw.length > 160 ? [raw substringToIndex:160] : raw;
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{
                NSLocalizedDescriptionKey: [NSString stringWithFormat:@"HTTP %ld 未解析到模型列表：%@", (long)http.statusCode, snip]
            }]);
        }
    }] resume];
}

- (void)fetchAvailableModelsWithCompletion:(WGPModelFetchCompletion)completion {
    NSString *base = [self normalizedBaseURL];
    NSString *apiKey = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
    if (base.length == 0) {
        completion(nil, [NSError errorWithDomain:@"WGP" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"请先填写 API Base URL"}]);
        return;
    }
    NSString *modelsURL = [base hasSuffix:@"/models"] ? base : [base stringByAppendingString:@"/models"];
    // Build Ollama /api/tags fallback in case user points to local Ollama host
    NSString *fallback = nil;
    if ([base hasSuffix:@"/v1"]) {
        fallback = [[base substringToIndex:base.length - 3] stringByAppendingString:@"/api/tags"];
    }
    [self fetchModelsFromURLString:modelsURL apiKey:apiKey fallbackURL:fallback completion:completion];
}

- (NSArray<NSString *> *)cachedModelList {
    NSArray *arr = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefAICachedModels];
    return [arr isKindOfClass:[NSArray class]] ? arr : @[];
}

- (void)presentModelPickerFromViewController:(UIViewController *)hostVC
                                  onSelected:(nullable void (^)(NSString *modelID))onSelected {
    WGPModelPickerViewController *vc = [[WGPModelPickerViewController alloc] initWithModels:[self cachedModelList] onPicked:onSelected];
    if (hostVC.navigationController) {
        [hostVC.navigationController pushViewController:vc animated:YES];
    } else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [hostVC presentViewController:nav animated:YES completion:nil];
    }
}

#pragma mark - Personas

- (NSArray<NSDictionary<NSString *, NSString *> *> *)allPersonas {
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *list = [NSMutableArray arrayWithArray:@[
        @{@"name": @"高情商婉拒", @"prompt": @"委婉礼貌拒绝，不伤和气且不留把柄，简短自然", @"builtin": @"1"},
        @{@"name": @"职场专业礼貌", @"prompt": @"正式得体、清晰专业、有礼貌的职场沟通口吻", @"builtin": @"1"},
        @{@"name": @"简短高冷秒回", @"prompt": @"极简克制、干净利落、不超过15个字", @"builtin": @"1"},
        @{@"name": @"幽默轻松破冰", @"prompt": @"轻松幽默、自然拉近距离、不油腻", @"builtin": @"1"},
        @{@"name": @"温柔体贴关心", @"prompt": @"温暖细腻、有共情力、自然真诚", @"builtin": @"1"},
        @{@"name": @"中英地道互译", @"prompt": @"把内容翻译成自然地道的英文（若原文为英文则译为自然中文）", @"builtin": @"1"},
    ]];
    NSArray *custom = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefAICustomPersonas];
    if ([custom isKindOfClass:[NSArray class]]) {
        for (id it in custom) {
            if ([it isKindOfClass:[NSDictionary class]]) [list addObject:it];
        }
    }
    return list;
}

- (void)addCustomPersonaName:(NSString *)name prompt:(NSString *)prompt {
    if (name.length == 0 || prompt.length == 0) return;
    NSArray *prev = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefAICustomPersonas];
    NSMutableArray *arr = [prev isKindOfClass:[NSArray class]] ? [prev mutableCopy] : [NSMutableArray array];
    [arr addObject:@{@"name": name, @"prompt": prompt}];
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kWGPPrefAICustomPersonas];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)removeCustomPersonaAtCustomIndex:(NSInteger)customIdx {
    NSArray *prev = [[NSUserDefaults standardUserDefaults] arrayForKey:kWGPPrefAICustomPersonas];
    if (![prev isKindOfClass:[NSArray class]]) return;
    if (customIdx < 0 || customIdx >= (NSInteger)prev.count) return;
    NSMutableArray *arr = [prev mutableCopy];
    [arr removeObjectAtIndex:(NSUInteger)customIdx];
    [[NSUserDefaults standardUserDefaults] setObject:arr forKey:kWGPPrefAICustomPersonas];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

#pragma mark - User Actions

- (void)testConnectionWithCompletion:(WGPAICompletion)completion {
    [self sendMessages:@[@{@"role": @"user", @"content": @"请只回复：连接成功"}] completion:completion];
}

- (void)runStreamingWithTitle:(NSString *)title
                 systemPrompt:(NSString *)sysPrompt
                   userPrompt:(NSString *)userPrompt
                 sourceChatVC:(nullable UIViewController *)chatVC
               allowFillInput:(BOOL)allowFill
               candidateChips:(BOOL)candidateChips {
    NSMutableArray<NSDictionary<NSString *, id> *> *conv = [NSMutableArray array];
    if (sysPrompt.length > 0) [conv addObject:@{@"role": @"system", @"content": sysPrompt}];
    [conv addObject:@{@"role": @"user", @"content": userPrompt}];

    WGPAIResultViewController *resVC = [[WGPAIResultViewController alloc] init];
    resVC.sheetTitle = title;
    resVC.conversation = conv;
    resVC.sourceChatVC = chatVC;
    resVC.allowFillInput = allowFill;
    resVC.parseCandidateChips = candidateChips;
    resVC.modalPresentationStyle = UIModalPresentationPageSheet;
    [WGPCommon presentViewControllerSafely:resVC];
    [resVC beginStreamingRequest];
}

- (void)summarizeCurrentChat:(UIViewController *)chatVC messageLimit:(NSInteger)limit {
    NSString *chatTitle = [WGPWeChatBridge chatTitleForViewController:chatVC];
    NSString *transcript = [WGPWeChatBridge formattedTranscriptForChatVC:chatVC limit:limit];
    if (transcript.length == 0) {
        [WGPCommon showToast:@"当前聊天页未读取到可总结的文本消息"];
        return;
    }
    NSString *sys = [WGPCommon stringForKey:kWGPPrefAISystemPrompt defaultValue:@"你是集成在微信中的高效中文助手。"];
    NSString *prompt = [NSString stringWithFormat:
        @"请帮我总结微信会话「%@」最近的聊天记录，按以下结构输出：\n"
        @"1. 核心主题与结论（3-5条要点）\n"
        @"2. 待办事项 / 重要时间节点（若无则写无）\n"
        @"3. 关键人物观点摘要\n\n聊天记录：\n%@", chatTitle, transcript];
    [self runStreamingWithTitle:[NSString stringWithFormat:@"AI 摘要 · %@", chatTitle]
                   systemPrompt:sys userPrompt:prompt sourceChatVC:chatVC allowFillInput:NO candidateChips:NO];
}

- (void)polishOrTranslateDraftInChatVC:(nullable UIViewController *)chatVC mode:(NSString *)modeInstruction title:(NSString *)title {
    NSString *draft = [[WGPWeChatBridge currentInputDraftInVC:chatVC] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (draft.length == 0) {
        draft = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (draft.length == 0) {
        [WGPCommon showToast:@"请先在输入框输入草稿，或复制一段文字"];
        return;
    }
    NSString *sys = @"只输出改写或翻译后的最终文本本身，不要添加多余解释或引号。";
    NSString *prompt = [NSString stringWithFormat:@"%@\n\n原文：\n%@", modeInstruction, draft];
    [self runStreamingWithTitle:title systemPrompt:sys userPrompt:prompt sourceChatVC:chatVC allowFillInput:YES candidateChips:NO];
}

- (void)suggestReplyForChatVC:(UIViewController *)chatVC tone:(NSString *)tone {
    NSString *transcript = [WGPWeChatBridge formattedTranscriptForChatVC:chatVC limit:25];
    if (transcript.length == 0) {
        [WGPCommon showToast:@"未读取到近期上下文消息"];
        return;
    }
    NSString *sys = @"你是高情商微信回复助手，只输出可直接发送的一条回复文本，不要解释。";
    NSString *prompt = [NSString stringWithFormat:@"请结合以下聊天上下文，用「%@」的语气帮我起草一条自然得体的回复：\n\n%@", tone, transcript];
    [self runStreamingWithTitle:[NSString stringWithFormat:@"AI 帮回 · %@", tone]
                   systemPrompt:sys userPrompt:prompt sourceChatVC:chatVC allowFillInput:YES candidateChips:NO];
}

- (void)suggestThreeCandidatesForChatVC:(UIViewController *)chatVC personaName:(NSString *)personaName personaPrompt:(NSString *)personaPrompt {
    NSString *transcript = [WGPWeChatBridge formattedTranscriptForChatVC:chatVC limit:25];
    if (transcript.length == 0) {
        [WGPCommon showToast:@"未读取到近期上下文消息"];
        return;
    }
    NSString *sys = @"你是高情商微信回复助手。严格输出 3 条可直接发送的候选回复，每条占一行，以 1. / 2. / 3. 开头，不要添加任何多余解释或前缀。";
    NSString *prompt = [NSString stringWithFormat:@"风格要求（%@）：%@\n\n请根据以下对话上下文生成 3 条风格微调的候选回复：\n%@", personaName, personaPrompt, transcript];
    [self runStreamingWithTitle:[NSString stringWithFormat:@"3条秒回 · %@", personaName]
                   systemPrompt:sys userPrompt:prompt sourceChatVC:chatVC allowFillInput:YES candidateChips:YES];
}

- (void)analyzeClipboardWithInstruction:(NSString *)instruction title:(NSString *)title {
    NSString *clip = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clip.length == 0) {
        [WGPCommon showToast:@"剪贴板为空，请先复制一条消息"];
        return;
    }
    NSString *sys = [WGPCommon stringForKey:kWGPPrefAISystemPrompt defaultValue:@"回答简洁清晰。"];
    NSString *prompt = [NSString stringWithFormat:@"%@\n\n内容：\n%@", instruction, clip];
    [self runStreamingWithTitle:title systemPrompt:sys userPrompt:prompt sourceChatVC:[WGPWeChatBridge currentChatViewController] allowFillInput:YES candidateChips:NO];
}

- (void)presentVisionAnalysisMenuForChatVC:(nullable UIViewController *)chatVC {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"AI 多模态识图问答"
                                                              message:@"请确保当前所选模型支持视觉识图（如 Gemini 2.5 / GPT-4o / Qwen-VL）"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    UIImage *clipImg = [UIPasteboard generalPasteboard].image;
    if (clipImg) {
        [ac addAction:[UIAlertAction actionWithTitle:@"直接解读剪贴板中的图片（摘要+翻译）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSData *png = UIImageJPEGRepresentation(clipImg, 0.85);
            if (png) {
                self.visionBridge = [[WGPVisionPickerBridge alloc] init];
                self.visionBridge.instruction = @"请识别图片中的文字与核心信息，若为外语请附准确中文翻译，并提炼要点。";
                self.visionBridge.sourceChatVC = chatVC;
                [self.visionBridge handlePickedImageData:png];
            }
        }]];
    }
    NSArray<NSArray<NSString *> *> *modes = @[
        @[@"相册选图：总结长截图 / 合同要点", @"请阅读这张图片，提炼核心要点、关键数字和需要注意的风险。"],
        @[@"相册选图：识别外语并翻译为中文", @"请准确提取图片中的文字，并翻译为流畅自然的中文。"],
        @[@"文件 App 选图：提取表格 / 快递 / 日程", @"请从图片中提取结构化信息（表格、时间、地点、单号或待办清单）。"],
    ];
    for (NSUInteger i = 0; i < modes.count; i++) {
        NSArray<NSString *> *m = modes[i];
        [ac addAction:[UIAlertAction actionWithTitle:m[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            self.visionBridge = [[WGPVisionPickerBridge alloc] init];
            self.visionBridge.instruction = m[1];
            self.visionBridge.sourceChatVC = chatVC;
            if (i < 2) {
                PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
                cfg.filter = [PHPickerFilter imagesFilter];
                cfg.selectionLimit = 1;
                PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
                picker.delegate = self.visionBridge;
                [WGPCommon presentViewControllerSafely:picker];
            } else {
                UIDocumentPickerViewController *dp = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage]];
                dp.delegate = self.visionBridge;
                [WGPCommon presentViewControllerSafely:dp];
            }
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [WGPCommon presentViewControllerSafely:ac];
}

- (void)presentPersonaQuickReplySheetForChatVC:(UIViewController *)chatVC {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择人设 · 生成 3 条候选秒回"
                                                              message:@"生成后点击任意一条候选直接填入微信输入框"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary<NSString *, NSString *> *p in [self allPersonas]) {
        [ac addAction:[UIAlertAction actionWithTitle:p[@"name"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [self suggestThreeCandidatesForChatVC:chatVC personaName:p[@"name"] personaPrompt:p[@"prompt"]];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [WGPCommon presentViewControllerSafely:ac];
}

- (void)presentChatActionSheetForChatVC:(nullable UIViewController *)chatVC {
    UIViewController *activeChat = chatVC ?: [WGPWeChatBridge currentChatViewController];
    NSString *chatTitle = activeChat ? [WGPWeChatBridge chatTitleForViewController:activeChat] : nil;
    NSString *title = chatTitle ? [NSString stringWithFormat:@"WCGlass Plus · %@", chatTitle] : @"WCGlass Plus 快捷面板";

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                              message:[NSString stringWithFormat:@"当前模型：%@", [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"]]
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    if (activeChat) {
        NSInteger defCount = [WGPCommon integerForKey:kWGPPrefAISummaryCount defaultValue:60];
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"AI 流式总结最近 %ld 条消息", (long)defCount]
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self summarizeCurrentChat:activeChat messageLimit:defCount];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"AI 快捷人设秒回（生成 3 条一键上屏）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self presentPersonaQuickReplySheetForChatVC:activeChat];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"草稿润色 / 中英双向翻译"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self polishOrTranslateDraftInChatVC:activeChat
                                            mode:@"若为中文则润色为自然高情商表达并附地道英文；若为英文则翻译为流畅中文："
                                           title:@"AI 润色与翻译"];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"AI 识图问答（剪贴板 / 相册截图）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self presentVisionAnalysisMenuForChatVC:activeChat];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"AI 提取本聊天日程与待办 → 日历"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [[WGPExportAndCalendar shared] extractTodosAndScheduleFromChatVC:activeChat];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"导出本会话记录（液态长图 / Markdown）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [[WGPExportAndCalendar shared] presentExportMenuForChatVC:activeChat];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"一键隐私脱敏截图（自动抹头像昵称）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [[WGPPrivacyGuard shared] captureAnonymizedScreenshotFromChatVC:activeChat];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"翻译 / 解析剪贴板文字"
                                           style:UIAlertActionStyleDefault
                                         handler:^(__unused UIAlertAction *a) {
        [self analyzeClipboardWithInstruction:@"请准确翻译以下内容为中文（若已是中文则提炼核心要点与待办）：" title:@"剪贴板 AI 解析"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];

    [WGPCommon presentViewControllerSafely:ac];
}

@end
