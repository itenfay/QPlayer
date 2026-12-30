//
//  QPWebPlaybackContext.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/9.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPWebPlaybackContext.h"
#import "OCGumbo.h"
#import "OCGumbo+Query.h"
#import "QPWebVideoListView.h"

@interface QPWebPlaybackContext ()
@property (nonatomic, weak) QPWebVideoListView *videoListView;
@end

static NSURL *QPWebHTTPURL(NSString *value)
{
    NSURL *url = [NSURL URLWithString:value];
    NSString *scheme = url.scheme.lowercaseString;
    return url.host.length && ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) ? url : nil;
}

@implementation QPWebPlaybackContext

- (instancetype)initWithAdapter:(QPWKWebViewAdapter *)adapter viewController:(BaseViewController *)viewController
{
    if (self = [super init]) {
        self.adapter = adapter;
        self.controller = viewController;
        self.playerType = QPPlayerTypeZFPlayer;
    }
    return  self;
}

//- (void)queryVideoCurrentSrcByJavaScript
//{
//    // currentSrc: 只能返回视频地址，不能设置，并且要等到视频加载好了并且可以播放时才能获取到
//    NSString *js = @"document.querySelector('video').currentSrc";
//    QPLog(@"js=%@", js);
//    @QPWeakify(self);
//    [self.adapter.webView evaluateJavaScript:js completionHandler:^(id _Nullable response, NSError * _Nullable error) {
//        if (error) {
//            QPLog(@"error=%zi, %@", error.code, error.localizedDescription);
//        }
//        if ([weak_self handleJSResp:response]) {
//            QPLog(@"js ok(currentSrc).");
//        }
//    }];
//}

//- (void)queryVideoUrlByJavaScript
//{
//    NSString *js = @"document.getElementsByTagName('video')[0].src";
//    QPLog(@"js=%@", js);
//    @QPWeakify(self);
//    [self.adapter.webView evaluateJavaScript:js completionHandler:^(id _Nullable response, NSError * _Nullable error) {
//        if(error) {
//            QPLog(@"error=%zi, %@", error.code, error.localizedDescription);
//        }
//        if ([weak_self handleJSResp:response]) {
//            QPLog(@"js ok(src).");
//        }
//    }];
//}

- (void)queryVideoUrlByCustomJavaScript
{
    [self.videoListView removeFromSuperview];
    WKWebView *webView = self.adapter.webView;
    NSURL *pageURL = webView.URL;
    NSString *title = webView.title;
    NSString *jsPath = [NSBundle.mainBundle pathForResource:@"jsquery_video_srcy" ofType:@"js"];
    NSString *jsString = jsPath ? [NSString stringWithContentsOfFile:jsPath encoding:NSUTF8StringEncoding error:NULL] : nil;
    if (jsString.length == 0) {
        return;
    }
    @QPWeakify(self);
    [webView evaluateJavaScript:jsString completionHandler:^(id _Nullable response, NSError * _Nullable error) {
        if (error) {
            QPLog(@"jsString error=%zi, %@.", error.code, error.localizedDescription);
            return;
        }
        if ([pageURL isEqual:weak_self.adapter.webView.URL] && [response isKindOfClass:NSDictionary.class]) {
            [weak_self handleVideoSources:response forPage:pageURL title:title];
        }
    }];
}

- (void)handleVideoSources:(NSDictionary *)response forPage:(NSURL *)pageURL title:(NSString *)title
{
    NSArray *sources = response[@"urls"];
    if (![sources isKindOfClass:NSArray.class]) {
        return;
    }
    NSMutableArray<NSString *> *urls = [NSMutableArray array];
    for (id source in sources) {
        if ([source isKindOfClass:NSString.class] && QPWebHTTPURL(source)) {
            [urls addObject:source];
        }
    }
    NSString *userAgent = response[@"userAgent"];
    if (![userAgent isKindOfClass:NSString.class] ||
        [userAgent rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location != NSNotFound) {
        userAgent = nil;
    }
    [self showWebVideoListView:urls forPage:pageURL title:title userAgent:userAgent];
}

- (void)showWebVideoListView:(NSArray<NSString *> *)urls
                    forPage:(NSURL *)pageURL
                      title:(NSString *)pageTitle
                  userAgent:(NSString *)userAgent
{
    if (urls.count == 0) {
        return;
    }
    [self.videoListView removeFromSuperview];
    UINib *nib = [UINib nibWithNibName:NSStringFromClass([QPWebVideoListView class]) bundle:nil];
    QPWebVideoListView *webVideoListView = [nib instantiateWithOwner:nil options:nil].firstObject;
    self.videoListView = webVideoListView;
    webVideoListView.left   = 43.f;
    webVideoListView.height = 320.f;
    webVideoListView.top    = (self.adapter.webView.height - webVideoListView.height) / 2.0;
    webVideoListView.width  = self.controller.view.width - 2*webVideoListView.left;
    
    [webVideoListView autoresizing];
    [self.controller.view addSubview:webVideoListView];
    [self.controller.view bringSubviewToFront:webVideoListView];
    
    //webVideoListView.alpha = 0.f;
    webVideoListView.transform = CGAffineTransformMakeScale(0.0, 0.0);
    [UIView animateWithDuration:0.3 animations:^{
        //webVideoListView.alpha = 1.f;
        webVideoListView.transform = CGAffineTransformMakeScale(1.0, 1.0);
    } completion:^(BOOL finished) {
        webVideoListView.transform = CGAffineTransformIdentity;
    }];
    [webVideoListView.presenter loadData:urls];
    
    @QPWeakify(self);
    [webVideoListView onSelectRow:^(NSInteger selectedRow, NSString *title, NSString *content) {
        [weak_self attemptToPlayVideo:content fromPage:pageURL title:pageTitle userAgent:userAgent];
    }];
    
    [webVideoListView onCloseAction:^{}];
}

//- (BOOL)canAllowNavigation:(NSURL *)URL
//{
//    NSString *url = URL.absoluteString;
//    NSString *host = [URL host];
//    QPLog(@"host=%@", host);
//    if ([host containsString:@"zuida.com"] || [host containsString:@".zuida"] || [host containsString:@"zuida"]) {
//        if ([url containsString:@"?url="]) { // host is zuidajiexi.net
//            NSString *videoUrl = [url componentsSeparatedByString:@"?url="].lastObject;
//            [self attemptToPlayVideo:videoUrl];
//            return NO;
//        } else {
//            if (![self parse80sHtmlWithURL:URL]) {
//                [self delayToScheduleTask:1.0 completion:^{
//                    [QPHudUtils hideHUD];
//                }];
//                return YES;
//            }
//            return NO;
//        }
//    } else if ([host isEqualToString:@"jx.yingdouw.com"]) {
//        NSString *videoUrl = [url componentsSeparatedByString:@"?id="].lastObject;
//        [self attemptToPlayVideo:videoUrl];
//        return NO;
//    } else if ([host isEqualToString:@"www.boqudy.com"]) {
//        if ([url containsString:@"?videourl="]) {
//            NSString *tempStr = [url componentsSeparatedByString:@"?videourl="].lastObject;
//            NSString *videoUrl = [tempStr componentsSeparatedByString:@","].lastObject;
//            [self attemptToPlayVideo:videoUrl];
//            return NO;
//        }
//    }
//    return YES;
//}

//- (BOOL)parse80sHtmlWithURL:(NSURL *)URL
//{
//    [QPHudUtils showActivityMessageInView:@"加载中，请稍等"];
//    BOOL shouldPlay = NO;
//    NSURL *aURL = [URL copy];
//    NSString *htmlString = [NSString stringWithContentsOfURL:aURL encoding:NSUTF8StringEncoding error:NULL];
//    //QPLog(@"htmlString=%@", htmlString);
//
//    OCGumboDocument *document = [[OCGumboDocument alloc] initWithHTMLString:htmlString];
//    if (!document) {
//        return shouldPlay;
//    }
//
//    OCGumboNode *titleElement = document.Query(@"head").find(@"title").first();
//    NSString *title = titleElement.html();
//    QPLog(@"title=%@", title);
//    OCQueryObject *objArray = document.Query(@"body").find(@"script");
//    for (OCGumboNode *e in objArray) {
//        NSString *text = e.html();
//        //QPLog(@"e.text=%@", text);
//        NSString *keywords = @"var main";
//        if (text && text.length > 0 && [text containsString:keywords]) {
//            NSArray *argArray = [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@";\""]];
//            for (int i = 0; i < argArray.count; i++) {
//                NSString *arg = [argArray objectAtIndex:i];
//                //QPLog(@"arg=%@", arg);
//                if ([arg containsString:keywords]) {
//                    shouldPlay = YES;
//                    int index = (i+1);
//                    if (index < argArray.count) {
//                        NSString *tempUrl  = [argArray objectAtIndex:index];
//                        NSString *videoUrl = [tempUrl componentsSeparatedByString:@"?"].firstObject;
//                        videoUrl = [NSString stringWithFormat:@"%@://%@%@", aURL.scheme, aURL.host, videoUrl];
//                        QPLog(@"videoUrl=%@", videoUrl);
//                        [self playVideoWithTitle:title urlString:videoUrl playerType:self.playerType];
//                    }
//                    break;
//                }
//            }
//        }
//    }
//
//    return shouldPlay;
//}

- (void)attemptToPlayVideo:(NSString *)url
                 fromPage:(NSURL *)pageURL
                    title:(NSString *)title
                userAgent:(NSString *)userAgent
{
    NSURL *mediaURL = QPWebHTTPURL(url);
    if (!mediaURL) {
        [QPHudUtils showWarnMessage:@"未获取到播放地址，不能播放！"];
        return;
    }
    QPPlayerType playerType = QPPlayerUseIJKPlayer() ? QPPlayerTypeIJKPlayer : self.playerType;
    if (playerType != QPPlayerTypeIJKPlayer) {
        [self playVideoWithTitle:title urlString:url playerType:playerType];
        return;
    }

    QPPlayerModel *model = [[QPPlayerModel alloc] init];
    model.videoTitle = title;
    model.videoUrl = url;
    model.isIJKPlayerPlayback = YES;
    model.webUserAgent = userAgent;
    NSString *pageScheme = pageURL.scheme.lowercaseString;
    if (pageURL.host.length &&
        ([pageScheme isEqualToString:@"http"] ||
         ([pageScheme isEqualToString:@"https"] && [mediaURL.scheme.lowercaseString isEqualToString:@"https"]))) {
        NSURLComponents *origin = [[NSURLComponents alloc] init];
        origin.scheme = pageScheme;
        origin.host = pageURL.host;
        origin.port = pageURL.port;
        origin.path = @"/";
        model.webReferer = origin.string;
    }
    QPPlaybackContext *context = [[QPPlaybackContext alloc] init];
    [context playVideoWithModel:model];
}

- (void)playVideoWithTitle:(NSString *)title urlString:(NSString *)urlString
{
    [self playVideoWithTitle:title urlString:urlString playerType:_playerType];
}

- (void)playVideoWithTitle:(NSString *)title urlString:(NSString *)urlString playerType:(QPPlayerType)type
{
    QPPlaybackContext *context = QPPlaybackContext.alloc.init;
    [context playVideoWithTitle:title urlString:urlString playerType:type];
}

@end
