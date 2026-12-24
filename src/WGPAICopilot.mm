#import "WGPAICopilot.h"
#import "WGPCommon.h"
#import "WGPWeChatBridge.h"

@interface WGPAIResultViewController : UIViewController
@property (nonatomic, copy) NSString *sheetTitle;
@property (nonatomic, copy) NSString *resultText;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, NSString *> *> *conversation;
@property (nonatomic, weak, nullable) UIViewController *sourceChatVC;
@property (nonatomic, assign) BOOL allowFillInput;
@end

@interface WGPAIResultViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UITextField *followUpField;
@property (nonatomic, strong) UIButton *sendFollowUpBtn;
@end

@implementation WGPAIResultViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    UIVisualEffectView *bg = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
    bg.frame = self.view.bounds;
    bg.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:bg];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = self.sheetTitle ?: @"AI 副驾";
    titleLbl.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:titleLbl];

    UIButton *closeBtn = [WGPCommon makeGlassPillButtonWithTitle:@"关闭" filled:NO];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn addTarget:self action:@selector(onClose) forControlEvents:UIControlEventTouchUpInside];
    [bg.contentView addSubview:closeBtn];

    self.textView = [[UITextView alloc] init];
    self.textView.editable = NO;
    self.textView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    self.textView.layer.cornerRadius = 16.0;
    self.textView.font = [UIFont systemFontOfSize:15.0];
    self.textView.textColor = [UIColor labelColor];
    self.textView.textContainerInset = UIEdgeInsetsMake(14, 12, 14, 12);
    self.textView.text = self.resultText ?: @"正在思考中...";
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:self.textView];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    self.spinner.hidesWhenStopped = YES;
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [bg.contentView addSubview:self.spinner];
    if (self.resultText.length == 0) {
        [self.spinner startAnimating];
    }

    // Action buttons row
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

    // Follow-up row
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

        [closeBtn.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],

        [self.textView.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:14],
        [self.textView.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],

        [self.spinner.centerXAnchor constraintEqualToAnchor:self.textView.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.textView.centerYAnchor],

        [btnRow.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:12],
        [btnRow.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [btnRow.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],
        [btnRow.heightAnchor constraintEqualToConstant:40],

        [askRow.topAnchor constraintEqualToAnchor:btnRow.bottomAnchor constant:10],
        [askRow.leadingAnchor constraintEqualToAnchor:bg.contentView.leadingAnchor constant:16],
        [askRow.trailingAnchor constraintEqualToAnchor:bg.contentView.trailingAnchor constant:-16],
        [askRow.bottomAnchor constraintEqualToAnchor:bg.contentView.safeAreaLayoutGuide.bottomAnchor constant:-16],
        [askRow.heightAnchor constraintEqualToConstant:38],
    ]];
}

- (void)updateWithReply:(nullable NSString *)reply error:(nullable NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.spinner stopAnimating];
        self.sendFollowUpBtn.enabled = YES;
        if (error) {
            self.textView.text = [NSString stringWithFormat:@"请求失败：%@\n\n请检查 WCGlass Plus 控制台中的 API Base URL、API Key 与模型名称。", error.localizedDescription];
        } else if (reply.length > 0) {
            self.resultText = reply;
            self.textView.text = reply;
            [self.conversation addObject:@{@"role": @"assistant", @"content": reply}];
        }
    });
}

- (void)onClose {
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
    self.sendFollowUpBtn.enabled = NO;
    [self.spinner startAnimating];
    [self.conversation addObject:@{@"role": @"user", @"content": q}];
    self.textView.text = [NSString stringWithFormat:@"%@\n\n---\n[追问] %@\n思考中...", self.resultText ?: @"", q];

    __weak WGPAIResultViewController *weakSelf = self;
    [[WGPAICopilot shared] sendMessages:self.conversation completion:^(NSString * _Nullable reply, NSError * _Nullable error) {
        [weakSelf updateWithReply:reply error:error];
    }];
}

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

- (void)sendMessages:(NSArray<NSDictionary<NSString *, NSString *> *> *)messages
          completion:(WGPAICompletion)completion {
    NSString *baseURL = [[WGPCommon stringForKey:kWGPPrefAIBaseURL defaultValue:@"https://api.deepseek.com/v1"]
                         stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/ "]];
    NSString *apiKey  = [WGPCommon stringForKey:kWGPPrefAIAPIKey defaultValue:@""];
    NSString *model   = [WGPCommon stringForKey:kWGPPrefAIModel defaultValue:@"deepseek-chat"];

    if (baseURL.length == 0) {
        completion(nil, [NSError errorWithDomain:@"WGP" code:-1 userInfo:@{NSLocalizedDescriptionKey: @"未配置 AI Base URL"}]);
        return;
    }

    NSString *endpoint = [baseURL hasSuffix:@"/chat/completions"]
        ? baseURL
        : [baseURL stringByAppendingString:@"/chat/completions"];
    NSURL *url = [NSURL URLWithString:endpoint];
    if (!url) {
        completion(nil, [NSError errorWithDomain:@"WGP" code:-2 userInfo:@{NSLocalizedDescriptionKey: @"API URL 格式无效"}]);
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    req.timeoutInterval = 45.0;
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (apiKey.length > 0) {
        [req setValue:[NSString stringWithFormat:@"Bearer %@", apiKey] forHTTPHeaderField:@"Authorization"];
    }

    NSDictionary *payload = @{
        @"model": model,
        @"messages": messages,
        @"temperature": @(0.5),
        @"stream": @NO
    };
    NSError *jsonErr = nil;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&jsonErr];
    if (jsonErr) {
        completion(nil, jsonErr);
        return;
    }

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) {
            completion(nil, error);
            return;
        }
        NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
        if (!data || data.length == 0) {
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: @"服务器返回空响应"}]);
            return;
        }
        NSError *parseErr = nil;
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:&parseErr];
        if (parseErr || ![obj isKindOfClass:[NSDictionary class]]) {
            NSString *raw = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
            NSString *snip = raw.length > 180 ? [raw substringToIndex:180] : raw;
            completion(nil, [NSError errorWithDomain:@"WGP" code:http.statusCode userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"HTTP %ld: %@", (long)http.statusCode, snip]}]);
            return;
        }
        NSDictionary *dict = (NSDictionary *)obj;
        if (dict[@"error"]) {
            id errObj = dict[@"error"];
            NSString *msg = [errObj isKindOfClass:[NSDictionary class]] ? (errObj[@"message"] ?: [errObj description]) : [errObj description];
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
    }];
    [task resume];
}

- (void)testConnectionWithCompletion:(WGPAICompletion)completion {
    NSArray *msgs = @[
        @{@"role": @"user", @"content": @"请只回复：连接成功"}
    ];
    [self sendMessages:msgs completion:completion];
}

- (void)runWithTitle:(NSString *)title
        systemPrompt:(NSString *)sysPrompt
          userPrompt:(NSString *)userPrompt
        sourceChatVC:(nullable UIViewController *)chatVC
      allowFillInput:(BOOL)allowFill {
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *conv = [NSMutableArray array];
    if (sysPrompt.length > 0) {
        [conv addObject:@{@"role": @"system", @"content": sysPrompt}];
    }
    [conv addObject:@{@"role": @"user", @"content": userPrompt}];

    WGPAIResultViewController *resVC = [[WGPAIResultViewController alloc] init];
    resVC.sheetTitle = title;
    resVC.conversation = conv;
    resVC.sourceChatVC = chatVC;
    resVC.allowFillInput = allowFill;
    resVC.modalPresentationStyle = UIModalPresentationPageSheet;
    [WGPCommon presentViewControllerSafely:resVC];

    [self sendMessages:conv completion:^(NSString * _Nullable reply, NSError * _Nullable error) {
        [resVC updateWithReply:reply error:error];
    }];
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
    [self runWithTitle:[NSString stringWithFormat:@"AI 摘要 · %@", chatTitle]
          systemPrompt:sys
            userPrompt:prompt
          sourceChatVC:chatVC
        allowFillInput:NO];
}

- (void)polishOrTranslateDraftInChatVC:(nullable UIViewController *)chatVC
                                  mode:(NSString *)modeInstruction
                                 title:(NSString *)title {
    NSString *draft = [WGPWeChatBridge currentInputDraftInVC:chatVC];
    draft = [draft stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (draft.length == 0) {
        draft = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (draft.length == 0) {
        [WGPCommon showToast:@"请先在输入框输入草稿，或先复制一段文字"];
        return;
    }
    NSString *sys = @"只输出改写或翻译后的最终文本本身，不要添加多余解释或引号。";
    NSString *prompt = [NSString stringWithFormat:@"%@\n\n原文：\n%@", modeInstruction, draft];
    [self runWithTitle:title systemPrompt:sys userPrompt:prompt sourceChatVC:chatVC allowFillInput:YES];
}

- (void)suggestReplyForChatVC:(UIViewController *)chatVC tone:(NSString *)tone {
    NSString *transcript = [WGPWeChatBridge formattedTranscriptForChatVC:chatVC limit:25];
    if (transcript.length == 0) {
        [WGPCommon showToast:@"未读取到近期上下文消息"];
        return;
    }
    NSString *sys = @"你是高情商微信回复助手，只输出可直接发送的一条回复文本，不要解释。";
    NSString *prompt = [NSString stringWithFormat:@"请结合以下聊天上下文，用「%@」的语气帮我起草一条自然得体的回复：\n\n%@", tone, transcript];
    [self runWithTitle:[NSString stringWithFormat:@"AI 帮回 · %@", tone]
          systemPrompt:sys
            userPrompt:prompt
          sourceChatVC:chatVC
        allowFillInput:YES];
}

- (void)analyzeClipboardWithInstruction:(NSString *)instruction title:(NSString *)title {
    NSString *clip = [[UIPasteboard generalPasteboard].string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clip.length == 0) {
        [WGPCommon showToast:@"剪贴板为空，请先复制一条消息"];
        return;
    }
    NSString *sys = [WGPCommon stringForKey:kWGPPrefAISystemPrompt defaultValue:@"回答简洁清晰。"];
    NSString *prompt = [NSString stringWithFormat:@"%@\n\n内容：\n%@", instruction, clip];
    [self runWithTitle:title systemPrompt:sys userPrompt:prompt sourceChatVC:[WGPWeChatBridge currentChatViewController] allowFillInput:YES];
}

- (void)presentChatActionSheetForChatVC:(nullable UIViewController *)chatVC {
    UIViewController *activeChat = chatVC ?: [WGPWeChatBridge currentChatViewController];
    NSString *title = activeChat ? [NSString stringWithFormat:@"WCGlass Plus AI · %@", [WGPWeChatBridge chatTitleForViewController:activeChat]] : @"WCGlass Plus AI 副驾";

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                              message:@"BYOK 自带 API Key，本地直连模型接口"
                                                       preferredStyle:UIAlertControllerStyleActionSheet];
    if (activeChat) {
        NSInteger defCount = [WGPCommon integerForKey:kWGPPrefAISummaryCount defaultValue:60];
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"总结本会话最近 %ld 条消息", (long)defCount]
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self summarizeCurrentChat:activeChat messageLimit:defCount];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"根据上下文智能帮回（自然得体）"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self suggestReplyForChatVC:activeChat tone:@"自然得体、简短高情商"];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"输入框草稿：润色为礼貌专业表达"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self polishOrTranslateDraftInChatVC:activeChat mode:@"将这段微信消息润色为礼貌、得体、清晰的职场表达：" title:@"AI 润色"];
        }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"输入框草稿：翻译为地道英文"
                                               style:UIAlertActionStyleDefault
                                             handler:^(__unused UIAlertAction *a) {
            [self polishOrTranslateDraftInChatVC:activeChat mode:@"将以下内容翻译为自然地道的英文（若原文已是英文则翻译为中文）：" title:@"AI 双向翻译"];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"翻译/解析剪贴板内容"
                                           style:UIAlertActionStyleDefault
                                         handler:^(__unused UIAlertAction *a) {
        [self analyzeClipboardWithInstruction:@"请准确翻译以下内容为中文（若已是中文则提炼核心要点与待办）：" title:@"剪贴板 AI 解析"];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];

    [WGPCommon presentViewControllerSafely:ac];
}

@end
