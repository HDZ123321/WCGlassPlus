#import "WGPWeChatBridge.h"
#import "WGPCommon.h"
#import <objc/runtime.h>
#import <objc/message.h>

@implementation WGPChatMessageItem
@end

@implementation WGPWeChatBridge

+ (BOOL)isChatViewController:(nullable UIViewController *)vc {
    if (!vc) return NO;
    Class baseChatCls = objc_getClass("BaseMsgContentViewController");
    if (baseChatCls && [vc isKindOfClass:baseChatCls]) return YES;
    NSString *clsName = NSStringFromClass([vc class]);
    return [clsName containsString:@"MsgContentViewController"] || [clsName containsString:@"ChatViewController"];
}

+ (nullable UIViewController *)currentChatViewController {
    UIViewController *top = [WGPCommon topMostViewController];
    UIViewController *cur = top;
    while (cur) {
        if ([self isChatViewController:cur]) return cur;
        if ([cur isKindOfClass:[UINavigationController class]]) {
            UINavigationController *nav = (UINavigationController *)cur;
            for (UIViewController *child in [nav.viewControllers reverseObjectEnumerator]) {
                if ([self isChatViewController:child]) return child;
            }
        }
        cur = cur.presentingViewController ?: cur.parentViewController;
    }
    return nil;
}

+ (nullable id)serviceOfClassName:(NSString *)serviceClassName {
    Class centerCls = objc_getClass("MMServiceCenter");
    Class svcCls = objc_getClass(serviceClassName.UTF8String);
    if (!centerCls || !svcCls) return nil;
    SEL defaultSel = NSSelectorFromString(@"defaultCenter");
    SEL getSvcSel = NSSelectorFromString(@"getService:");
    if (![centerCls respondsToSelector:defaultSel]) return nil;
    id center = ((id (*)(id, SEL))objc_msgSend)(centerCls, defaultSel);
    if (!center || ![center respondsToSelector:getSvcSel]) return nil;
    return ((id (*)(id, SEL, Class))objc_msgSend)(center, getSvcSel, svcCls);
}

+ (nullable id)contactObjectForChatVC:(UIViewController *)chatVC {
    if (!chatVC) return nil;
    NSArray<NSString *> *selectors = @[@"GetContact", @"getContact", @"m_contact"];
    for (NSString *s in selectors) {
        SEL sel = NSSelectorFromString(s);
        if ([chatVC respondsToSelector:sel]) {
            @try {
                id obj = ((id (*)(id, SEL))objc_msgSend)(chatVC, sel);
                if (obj) return obj;
            } @catch (__unused NSException *e) {}
        }
    }
    // Check delegate
    SEL delSel = NSSelectorFromString(@"m_delegate");
    if ([chatVC respondsToSelector:delSel]) {
        @try {
            id del = ((id (*)(id, SEL))objc_msgSend)(chatVC, delSel);
            SEL gc = NSSelectorFromString(@"GetContact");
            if (del && [del respondsToSelector:gc]) {
                id obj = ((id (*)(id, SEL))objc_msgSend)(del, gc);
                if (obj) return obj;
            }
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

+ (nullable NSString *)chatIDForViewController:(UIViewController *)chatVC {
    id contact = [self contactObjectForChatVC:chatVC];
    if (!contact) return nil;
    SEL usrSel = NSSelectorFromString(@"m_nsUsrName");
    if ([contact respondsToSelector:usrSel]) {
        @try {
            id val = ((id (*)(id, SEL))objc_msgSend)(contact, usrSel);
            if ([val isKindOfClass:[NSString class]]) return (NSString *)val;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

+ (NSString *)chatTitleForViewController:(UIViewController *)chatVC {
    id contact = [self contactObjectForChatVC:chatVC];
    if (contact) {
        for (NSString *selName in @[@"getContactDisplayName", @"m_nsRemark", @"m_nsNickName", @"m_nsUsrName"]) {
            SEL sel = NSSelectorFromString(selName);
            if ([contact respondsToSelector:sel]) {
                @try {
                    id v = ((id (*)(id, SEL))objc_msgSend)(contact, sel);
                    if ([v isKindOfClass:[NSString class]] && ((NSString *)v).length > 0) {
                        return (NSString *)v;
                    }
                } @catch (__unused NSException *e) {}
            }
        }
    }
    if (chatVC.navigationItem.title.length > 0) return chatVC.navigationItem.title;
    if (chatVC.title.length > 0) return chatVC.title;
    return @"当前会话";
}

+ (NSString *)displayNameForWeChatUserName:(NSString *)usrName {
    if (usrName.length == 0) return @"成员";
    id contactMgr = [self serviceOfClassName:@"CContactMgr"];
    if (contactMgr) {
        SEL sel = NSSelectorFromString(@"getContactByName:");
        if ([contactMgr respondsToSelector:sel]) {
            @try {
                id contact = ((id (*)(id, SEL, id))objc_msgSend)(contactMgr, sel, usrName);
                if (contact) {
                    for (NSString *k in @[@"getContactDisplayName", @"m_nsRemark", @"m_nsNickName"]) {
                        SEL ks = NSSelectorFromString(k);
                        if ([contact respondsToSelector:ks]) {
                            id v = ((id (*)(id, SEL))objc_msgSend)(contact, ks);
                            if ([v isKindOfClass:[NSString class]] && ((NSString *)v).length > 0) {
                                return (NSString *)v;
                            }
                        }
                    }
                }
            } @catch (__unused NSException *e) {}
        }
    }
    return usrName;
}

+ (nullable WGPChatMessageItem *)parseMessageWrap:(id)wrap isGroup:(BOOL)isGroup {
    if (!wrap) return nil;
    @try {
        SEL contentSel = NSSelectorFromString(@"m_nsContent");
        SEL fromSel    = NSSelectorFromString(@"m_nsFromUsr");
        SEL typeSel    = NSSelectorFromString(@"m_uiMessageType");
        SEL timeSel    = NSSelectorFromString(@"m_uiCreateTime");

        if (![wrap respondsToSelector:contentSel]) return nil;
        id rawContentObj = ((id (*)(id, SEL))objc_msgSend)(wrap, contentSel);
        if (![rawContentObj isKindOfClass:[NSString class]]) return nil;
        NSString *content = (NSString *)rawContentObj;
        if (content.length == 0) return nil;

        unsigned int msgType = 1;
        if ([wrap respondsToSelector:typeSel]) {
            msgType = ((unsigned int (*)(id, SEL))objc_msgSend)(wrap, typeSel);
        }

        // Focus on text (1), voice-to-text/appmsg/quote (49)
        NSString *cleaned = content;
        NSString *sender = @"";
        if ([wrap respondsToSelector:fromSel]) {
            id fObj = ((id (*)(id, SEL))objc_msgSend)(wrap, fromSel);
            if ([fObj isKindOfClass:[NSString class]]) sender = (NSString *)fObj;
        }

        // In group chats, incoming messages prefix "wxid_xxx:\nActual text"
        if (isGroup && [cleaned containsString:@":\n"]) {
            NSRange r = [cleaned rangeOfString:@":\n"];
            if (r.location != NSNotFound && r.location < 64) {
                NSString *possibleSender = [cleaned substringToIndex:r.location];
                if (![possibleSender containsString:@" "] && ![possibleSender containsString:@"<"]) {
                    sender = possibleSender;
                    cleaned = [cleaned substringFromIndex:r.location + 2];
                }
            }
        }

        if (msgType == 49) {
            // Extract <title>...</title> from XML quote/link/appmsg
            NSRange tStart = [cleaned rangeOfString:@"<title>"];
            NSRange tEnd   = [cleaned rangeOfString:@"</title>"];
            if (tStart.location != NSNotFound && tEnd.location != NSNotFound && tEnd.location > tStart.location + 7) {
                NSString *title = [cleaned substringWithRange:NSMakeRange(tStart.location + 7, tEnd.location - tStart.location - 7)];
                cleaned = [NSString stringWithFormat:@"[卡片/引用] %@", title];
            } else {
                return nil;
            }
        } else if (msgType == 3) {
            cleaned = @"[图片]";
        } else if (msgType == 34) {
            cleaned = @"[语音]";
        } else if (msgType == 43) {
            cleaned = @"[视频]";
        } else if (msgType != 1) {
            return nil;
        }

        cleaned = [cleaned stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (cleaned.length == 0) return nil;
        if (cleaned.length > 400) {
            cleaned = [[cleaned substringToIndex:400] stringByAppendingString:@"..."];
        }

        WGPChatMessageItem *item = [[WGPChatMessageItem alloc] init];
        item.senderName = sender.length > 0 ? [self displayNameForWeChatUserName:sender] : @"我";
        item.content = cleaned;
        if ([wrap respondsToSelector:timeSel]) {
            item.timestamp = (NSTimeInterval)((unsigned int (*)(id, SEL))objc_msgSend)(wrap, timeSel);
        }
        return item;
    } @catch (__unused NSException *e) {
        return nil;
    }
}

+ (void)collectVisibleTextsFromView:(UIView *)view into:(NSMutableArray<NSString *> *)outArr {
    if (!view || view.isHidden || view.alpha < 0.05) return;
    if ([view isKindOfClass:[UILabel class]]) {
        NSString *t = [((UILabel *)view).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (t.length >= 2 && t.length <= 500) {
            [outArr addObject:t];
        }
    } else if ([view isKindOfClass:[UITextView class]]) {
        if (!((UITextView *)view).isEditable) {
            NSString *t = [((UITextView *)view).text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (t.length >= 2 && t.length <= 500) {
                [outArr addObject:t];
            }
        }
    } else {
        // Check WeChat RichTextView / MMRichTextView via selector `content` or `nsContent`
        for (NSString *selName in @[@"nsContent", @"content", @"text"]) {
            SEL sel = NSSelectorFromString(selName);
            if ([view respondsToSelector:sel] && ![view isKindOfClass:[UIButton class]]) {
                @try {
                    id v = ((id (*)(id, SEL))objc_msgSend)(view, sel);
                    if ([v isKindOfClass:[NSString class]]) {
                        NSString *t = [(NSString *)v stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (t.length >= 2 && t.length <= 500) {
                            [outArr addObject:t];
                            return;
                        }
                    }
                } @catch (__unused NSException *e) {}
            }
        }
    }
    for (UIView *sub in view.subviews) {
        [self collectVisibleTextsFromView:sub into:outArr];
    }
}

+ (NSArray<WGPChatMessageItem *> *)recentMessagesInChatVC:(UIViewController *)chatVC limit:(NSInteger)limit {
    if (!chatVC) return @[];
    if (limit <= 0) limit = 60;
    NSString *chatID = [self chatIDForViewController:chatVC];
    BOOL isGroup = [chatID hasSuffix:@"@chatroom"];
    NSMutableArray<WGPChatMessageItem *> *results = [NSMutableArray array];

    // Strategy 1: CMessageMgr GetMsgByCreateTime:FromID:FromCreateTime:Limit:LeftCount:
    id msgMgr = [self serviceOfClassName:@"CMessageMgr"];
    if (msgMgr && chatID.length > 0) {
        SEL dbSel = NSSelectorFromString(@"GetMsgByCreateTime:FromID:FromCreateTime:Limit:LeftCount:");
        if ([msgMgr respondsToSelector:dbSel]) {
            @try {
                unsigned int nowTs = (unsigned int)[[NSDate date] timeIntervalSince1970] + 60;
                unsigned int leftCount = 0;
                id arr = ((id (*)(id, SEL, id, unsigned int, unsigned int, unsigned int, unsigned int *))objc_msgSend)(
                    msgMgr, dbSel, chatID, 0, nowTs, (unsigned int)limit, &leftCount);
                if ([arr isKindOfClass:[NSArray class]]) {
                    for (id wrap in (NSArray *)arr) {
                        WGPChatMessageItem *it = [self parseMessageWrap:wrap isGroup:isGroup];
                        if (it) [results addObject:it];
                    }
                }
            } @catch (__unused NSException *e) {}
        }
    }

    // Strategy 2: Inspect BaseMsgContentViewController cached node array via ivar
    if (results.count == 0) {
        @try {
            Ivar ivar = class_getInstanceVariable([chatVC class], "m_arrMessageNodeData");
            if (!ivar) {
                Class superCls = [chatVC superclass];
                while (superCls && !ivar) {
                    ivar = class_getInstanceVariable(superCls, "m_arrMessageNodeData");
                    superCls = [superCls superclass];
                }
            }
            if (ivar) {
                id arr = object_getIvar(chatVC, ivar);
                if ([arr isKindOfClass:[NSArray class]]) {
                    NSArray *nodes = (NSArray *)arr;
                    NSInteger start = MAX(0, (NSInteger)nodes.count - limit);
                    for (NSInteger i = start; i < (NSInteger)nodes.count; i++) {
                        id node = nodes[i];
                        id wrap = nil;
                        for (NSString *ws in @[@"m_messageWrap", @"messageWrap", @"getMessageWrap", @"m_oMessageWrap"]) {
                            SEL s = NSSelectorFromString(ws);
                            if ([node respondsToSelector:s]) {
                                wrap = ((id (*)(id, SEL))objc_msgSend)(node, s);
                                if (wrap) break;
                            }
                        }
                        if (wrap) {
                            WGPChatMessageItem *it = [self parseMessageWrap:wrap isGroup:isGroup];
                            if (it) [results addObject:it];
                        }
                    }
                }
            }
        } @catch (__unused NSException *e) {}
    }

    // Strategy 3: View hierarchy text extraction fallback (guaranteed non-crashing)
    if (results.count == 0 && chatVC.view) {
        NSMutableArray<NSString *> *texts = [NSMutableArray array];
        [self collectVisibleTextsFromView:chatVC.view into:texts];
        NSOrderedSet *unique = [NSOrderedSet orderedSetWithArray:texts];
        NSInteger count = 0;
        for (NSString *t in unique) {
            if (count++ >= limit) break;
            WGPChatMessageItem *it = [[WGPChatMessageItem alloc] init];
            it.senderName = @"屏幕可见消息";
            it.content = t;
            [results addObject:it];
        }
    }

    return results;
}

+ (NSString *)formattedTranscriptForChatVC:(UIViewController *)chatVC limit:(NSInteger)limit {
    NSArray<WGPChatMessageItem *> *items = [self recentMessagesInChatVC:chatVC limit:limit];
    if (items.count == 0) return @"";
    NSMutableString *sb = [NSMutableString string];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm";
    for (WGPChatMessageItem *it in items) {
        if (it.timestamp > 0) {
            NSString *ts = [df stringFromDate:[NSDate dateWithTimeIntervalSince1970:it.timestamp]];
            [sb appendFormat:@"[%@] %@: %@\n", ts, it.senderName, it.content];
        } else {
            [sb appendFormat:@"%@: %@\n", it.senderName, it.content];
        }
    }
    return sb;
}

+ (nullable UITextView *)findEditableTextViewInView:(UIView *)view {
    if (!view || view.isHidden || view.alpha < 0.05) return nil;
    if ([view isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)view;
        if (tv.isEditable && tv.userInteractionEnabled) {
            return tv;
        }
    }
    for (UIView *sub in [view.subviews reverseObjectEnumerator]) {
        UITextView *found = [self findEditableTextViewInView:sub];
        if (found) return found;
    }
    return nil;
}

+ (nullable UITextView *)activeChatInputTextViewInVC:(nullable UIViewController *)chatVC {
    UIViewController *vc = chatVC ?: [self currentChatViewController];
    if (vc.view) {
        UITextView *tv = [self findEditableTextViewInView:vc.view];
        if (tv) return tv;
    }
    UIWindow *win = [WGPCommon activeKeyWindow];
    return win ? [self findEditableTextViewInView:win] : nil;
}

+ (nullable NSString *)currentInputDraftInVC:(nullable UIViewController *)chatVC {
    UITextView *tv = [self activeChatInputTextViewInVC:chatVC];
    return tv.text;
}

+ (BOOL)fillInputDraft:(NSString *)text inChatVC:(nullable UIViewController *)chatVC {
    UITextView *tv = [self activeChatInputTextViewInVC:chatVC];
    if (!tv) return NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        tv.text = text;
        if (tv.delegate && [tv.delegate respondsToSelector:@selector(textViewDidChange:)]) {
            [tv.delegate textViewDidChange:tv];
        }
        [[NSNotificationCenter defaultCenter] postNotificationName:UITextViewTextDidChangeNotification object:tv];
        [tv becomeFirstResponder];
    });
    return YES;
}

+ (BOOL)tryRegisterWithWCPluginsMgrTitle:(NSString *)title version:(NSString *)version controllerClassName:(NSString *)clsName {
    Class mgrCls = objc_getClass("WCPluginsMgr");
    if (!mgrCls) return NO;
    SEL sharedSel = NSSelectorFromString(@"sharedInstance");
    SEL regSel = NSSelectorFromString(@"registerControllerWithTitle:version:controller:");
    if (![mgrCls respondsToSelector:sharedSel]) return NO;
    id mgr = ((id (*)(id, SEL))objc_msgSend)(mgrCls, sharedSel);
    if (!mgr || ![mgr respondsToSelector:regSel]) return NO;
    @try {
        ((void (*)(id, SEL, id, id, id))objc_msgSend)(mgr, regSel, title, version, clsName);
        return YES;
    } @catch (__unused NSException *e) {
        return NO;
    }
}

+ (void)notifyWCGlassRefreshMirrors {
    // Dynamically find WCGlass config class implementing `sharedConfig` + `wclg_refreshAtomicMirrorsNow`
    unsigned int clsCount = 0;
    Class *classes = objc_copyClassList(&clsCount);
    if (!classes) return;
    SEL sharedSel = NSSelectorFromString(@"sharedConfig");
    SEL refreshSel = NSSelectorFromString(@"wclg_refreshAtomicMirrorsNow");
    for (unsigned int i = 0; i < clsCount; i++) {
        Class cls = classes[i];
        if (class_getInstanceMethod(cls, refreshSel) && class_getClassMethod(cls, sharedSel)) {
            @try {
                id cfg = ((id (*)(id, SEL))objc_msgSend)(cls, sharedSel);
                if (cfg) {
                    ((void (*)(id, SEL))objc_msgSend)(cfg, refreshSel);
                }
            } @catch (__unused NSException *e) {}
            break;
        }
    }
    free(classes);
}

@end
