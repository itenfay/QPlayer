//
//  QPLivePresenter.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/2.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPLivePresenter.h"

@implementation QPLivePresenter

- (void)openChannelWithTitle:(NSString *)title urlString:(NSString *)urlString didOpenWebsite:(void (^)(void))didOpenWebsite
{
    NSURL *url = [NSURL URLWithString:urlString];
    NSString *host = url.host.lowercaseString;
    NSString *path = url.path;
    BOOL isBroadcasterPage = ([host isEqualToString:@"tv.cctv.com"] && [path hasPrefix:@"/live/"]) ||
                             ([host isEqualToString:@"news.hbtv.com.cn"] && [path hasPrefix:@"/app/tv/"]) ||
                             ([host isEqualToString:@"m.yangshipin.cn"] && [path isEqualToString:@"/tv"]) ||
                             [host isEqualToString:@"live.jstv.com"];
    if (isBroadcasterPage) {
        [self.viewController loadRequestWithUrl:urlString];
        if (didOpenWebsite) {
            didOpenWebsite();
        }
        return;
    }

    QPPlayerType playerType = QPPlayerUseIJKPlayer() ? QPPlayerTypeIJKPlayer : QPPlayerTypeZFPlayer;
    [self.playbackContext playVideoWithTitle:title urlString:urlString playerType:playerType];
}

@end
