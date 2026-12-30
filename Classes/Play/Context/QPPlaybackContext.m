//
//  QPPlaybackContext.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/9.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPPlaybackContext.h"
#import "QPPlayerController.h"

@interface QPPlaybackContext ()

@end

@implementation QPPlaybackContext

- (void)playVideoWithTitle:(NSString *)title
                 urlString:(NSString *)urlString
{
    [self playVideoWithTitle:title urlString:urlString playerType:QPPlayerTypeZFPlayer];
}

- (void)playVideoWithTitle:(NSString *)title
                 urlString:(NSString *)urlString
                playerType:(QPPlayerType)type
{
    [self playVideoWithTitle:title urlString:urlString playerType:type seekToTime:0];
}

- (void)playVideoWithTitle:(NSString *)title
                 urlString:(NSString *)urlString
                playerType:(QPPlayerType)type
                seekToTime:(NSTimeInterval)time
{
    QPPlayerModel *model = [[QPPlayerModel alloc] init];
    model.videoTitle = title;
    model.videoUrl = urlString;
    model.seekToTime = MAX(0, time);
    switch (type) {
        case QPPlayerTypeIJKPlayer:
            model.isIJKPlayerPlayback = YES;
            break;
        case QPPlayerTypeKSYMediaPlayer:
            model.isMediaPlayerPlayback = YES;
            break;
        case QPPlayerTypeZFPlayer:
        default:
            model.isZFPlayerPlayback = YES;
            break;
    }
    [self playVideoWithModel:model];
}

- (void)playVideoWithModel:(QPPlayerModel *)model
{
    [QPHudUtils hideHUD];
    if (QPPlayerIsPlaying() || !QPDetermineWhetherToPlay()) {
        return;
    }
    UINavigationController *navController = self.tf_currentNavigationController;
    if (!navController) {
        return;
    }
    QPPictureInPictureContext *ctx = QPAppDelegate.pipContext;
    if ([ctx isPictureInPictureValid]) {
        [ctx reset];
    }
    QPPlayerSavePlaying(YES);

    QPPlayerModel *playerModel = [[QPPlayerModel alloc] init];
    playerModel.isLocalVideo = model.isLocalVideo;
    playerModel.videoTitle = model.videoTitle;
    playerModel.videoUrl = model.videoUrl;
    playerModel.coverUrl = model.coverUrl;
    playerModel.isZFPlayerPlayback = model.isZFPlayerPlayback;
    playerModel.isIJKPlayerPlayback = model.isIJKPlayerPlayback;
    playerModel.isMediaPlayerPlayback = model.isMediaPlayerPlayback;
    playerModel.webUserAgent = model.webUserAgent;
    playerModel.webReferer = model.webReferer;
    playerModel.seekToTime = model.seekToTime;
    QPPlayerController *playerVC = [[QPPlayerController alloc] initWithModel:playerModel];
    [navController pushViewController:playerVC animated:YES];
}

@end
