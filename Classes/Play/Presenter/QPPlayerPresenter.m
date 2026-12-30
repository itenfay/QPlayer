//
//  QPPlayerPresenter.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/2.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPPlayerPresenter.h"
#import "QPPlayerController.h"

@interface QPAVPlayerManager : ZFAVPlayerManager
@property (nonatomic, weak) AVPlayer *startedPlayer;
@end

@implementation QPAVPlayerManager

- (void)play
{
    AVPlayer *player = self.player;
    BOOL startingItem = player && player != self.startedPlayer;
    if (startingItem) {
        player.automaticallyWaitsToMinimizeStalling = YES;
        if (player.currentItem.status == AVPlayerItemStatusReadyToPlay) {
            self.startedPlayer = player;
        }
    }
    [super play];
    if (startingItem && !self.assetURL.isFileURL) {
        [player playImmediatelyAtRate:self.rate];
    }
}

- (void)bufferingSomeSecond
{
    // ZFPlayer calls this on an empty buffer. AVPlayer now handles recovery.
}

- (BOOL)isPlaying
{
    AVPlayer *player = self.player;
    return player ? player.timeControlStatus != AVPlayerTimeControlStatusPaused : [super isPlaying];
}

@end

@interface QPPlayerPresenter ()
@property (nonatomic, strong) ZFPlayerController *player;
@end

@implementation QPPlayerPresenter

- (ZFPlayerController *)player
{
    if (!_player) {
        QPPlayerController *vc = [self playViewController];
        if ((vc.model.isLocalVideo && vc.model.isMediaPlayerPlayback) || vc.model.isMediaPlayerPlayback) {
            //KSYMediaPlayerManager *playerManager = [[KSYMediaPlayerManager alloc] init];
            // 默认是硬解码
            //playerManager.player.videoDecoderMode = QPPlayerHardDecoding() == 1
            //? MPMovieVideoDecoderMode_Hardware
            //: MPMovieVideoDecoderMode_Software;
            //_player = [ZFPlayerController playerWithPlayerManager:playerManager containerView:vc.containerView];
        } else if (vc.model.isIJKPlayerPlayback) {
            ZFIJKPlayerManager *playerManager = [[ZFIJKPlayerManager alloc] init];
            [self configureIJKPlayer:playerManager forModel:vc.model];
            _player = [ZFPlayerController playerWithPlayerManager:playerManager containerView:vc.containerView];
        } else {
            ZFAVPlayerManager *playerManager = [[QPAVPlayerManager alloc] init];
            _player = [ZFPlayerController playerWithPlayerManager:playerManager containerView:vc.containerView];
        }
    }
    return _player;
}

- (void)takeCoverImageWithURL:(NSURL *)aURL
{
    // For KSYMediaPlayer.
    //UIImage *thumbnail = self.tf_videoThumbnailImage(aURL, 3, 107, 60);
    
    //@QPWeakify(self);
    //[self tf_takeThumbnailWithURL:aURL forTime:3 completionHandler:^(UIImage *image) {
    //    @QPStrongify(self);
    //    dispatch_async(dispatch_get_main_queue(), ^{
    //        [strong_self configureControlView:image];
    //    });
    //}];
    
    [self configureControlView:nil];
}

- (void)configureControlView:(UIImage *)coverImage
{
    QPPlayerController *vc = [self playViewController];
    UIImage *defaultThumbnail = QPImageNamed(@"default_thumbnail");
    [vc.controlView showTitle:self.videoTitleByDeletingExtension
               coverURLString:vc.model.coverUrl
             placeholderImage:coverImage ?: defaultThumbnail
               fullScreenMode:ZFFullScreenModeAutomatic];
}

- (NSString *)videoTitleByDeletingExtension
{
    QPPlayerController *vc = [self playViewController];
    if ([vc.model.videoTitle containsString:@"://"]) {
        return vc.model.videoTitle;
    }
    return [vc.model.videoTitle stringByDeletingPathExtension];
}

- (QPPlayerController *)playViewController
{
    return (QPPlayerController *)_viewController;
}

- (void)prepareToPlay
{
    QPPlayerController *vc = [self playViewController];
    NSString *videoUrl = vc.model.videoUrl;
    
    NSURL *aURL = vc.model.isLocalVideo
        ? [NSURL fileURLWithPath:videoUrl]
        : [NSURL URLWithString:videoUrl];
    [self takeCoverImageWithURL:aURL];
    
    [QPAppDelegate.pipContext check];
    [QPAppDelegate.pipContext setPresenter:self];
    [QPAppDelegate.pipContext configPlayerModel:vc.model];
    
    [self playWithURL:aURL];
}

- (void)seekToTime:(NSTimeInterval)time
{
    [self seekToTime:time completionHandler:^(BOOL finished) {}];
}

- (void)seekToTime:(NSTimeInterval)time completionHandler:(void (^)(BOOL))completionHandler
{
    [self.player seekToTime:time completionHandler:completionHandler];
}

- (void)enterPortraitFullScreen
{
    [self.player enterPortraitFullScreen:YES animated:YES completion:NULL];
}

- (void)playWithURL:(NSURL *)aURL
{
    QPPlayerController *vc     = [self playViewController];
    self.player.controlView    = vc.controlView;
    self.player.WWANAutoPlay   = QPCarrierNetworkAllowed();
    self.player.shouldAutoPlay = YES;
    
    self.player.playerApperaPercent      = 0.0;
    self.player.playerDisapperaPercent   = 1.0;
    self.player.allowOrentitaionRotation = YES; // 是否允许自动全屏，NO不允许
    self.player.pauseWhenAppResignActive = NO;  // 设置退到后台继续播放
    //self.player.resumePlayRecord = YES; // 是否内存缓存播放
    
    [self onListenPlayerCallback:vc];
    self.player.assetURL = aURL;
    
    if (vc.model.seekToTime > 0) {
        [self seekToTime:vc.model.seekToTime completionHandler:NULL];
    } else {
        if (QPAutomaticallySkipTitles()) {
            //默认2min
            [self seekToTime:QPGetSkipTitlesSeconds() completionHandler:NULL];
        }
    }
}

- (void)onListenPlayerCallback:(QPPlayerController *)vc {
    //Force the user interface orientation to rotate landscape left.
    //self.player.orientationObserver.supportInterfaceOrientation = ZFInterfaceOrientationMaskAllButUpsideDown;
    //[self.player rotateToOrientation:UIInterfaceOrientationLandscapeLeft animated:NO completion:NULL];
    @zf_weakify(self)
    vc.controlView.backBtnClickCallback = ^{
        @zf_strongify(self)
        [self.player rotateToOrientation:UIInterfaceOrientationPortrait animated:YES completion:NULL];
    };
    self.player.orientationWillChange = ^(ZFPlayerController * _Nonnull player, BOOL isFullScreen) {
        QPLog(@"[I] isFullScreen=%@", isFullScreen ? @"YES" : @"NO");
        QPAppDelegate.allowOrentitaionRotation = isFullScreen;
    };
    self.player.orientationDidChanged = ^(ZFPlayerController * _Nonnull player, BOOL isFullScreen) {
        QPLog(@"[I] isFullScreen=%@", isFullScreen ? @"YES" : @"NO");
        @zf_strongify(self)
        NSArray<UIWindow *> *windows = [self tf_activeWindows];
        QPPlayerController *vc = [self playViewController];
        // 使用YYTextView转屏失败
        for (UIWindow *window in windows) {
            if ([window isKindOfClass:NSClassFromString(@"YYTextEffectWindow")]) {
                window.hidden = isFullScreen;
            }
        }
        if (!isFullScreen) {
            for (UIWindow *window in windows) {
                if ([window isKindOfClass:ZFLandscapeWindow.class]) {
                    window.hidden = YES;
                }
            }
        }
        if (self.player.orientationObserver.fullScreenMode == ZFFullScreenModePortrait) {
            vc.controlView.showCustomStatusBar = NO;
        } else {
            vc.controlView.showCustomStatusBar = YES;
        }
        [vc needsStatusBarAppearanceUpdate];
        //[vc needsUpdateOfSupportedInterfaceOrientations];
    };
    self.player.playerLoadStateChanged = ^(id<ZFPlayerMediaPlayback> _Nonnull asset, ZFPlayerLoadState loadState) {
        QPLog(@"[I] loadState=%zi", loadState);
    };
    self.player.playerPlayStateChanged = ^(id<ZFPlayerMediaPlayback> _Nonnull asset, ZFPlayerPlaybackState playState) {
        QPLog(@"[I] playState=%zi", playState);
    };
    self.player.playerDidToEnd = ^(id<ZFPlayerMediaPlayback> _Nonnull asset) {
        QPLog(@"[I] asset=%@", asset);
    };
    self.player.playerPlayFailed = ^(id<ZFPlayerMediaPlayback> _Nonnull asset, id _Nonnull error) {
        QPLog(@"[I] asset=%@, error=%@", asset, error);
    };
    self.player.playerPlayTimeChanged = ^(id<ZFPlayerMediaPlayback> _Nonnull asset, NSTimeInterval currentTime, NSTimeInterval duration) {
        QPLog(@"[I] asset=%@, currentTime=%.2f, duration=%.2f", asset, currentTime, duration);
        //[weak_self takeThumbnailImageAtSpecifiedTime:currentTime];
    };
    self.player.playerBufferTimeChanged = ^(id<ZFPlayerMediaPlayback> _Nonnull asset, NSTimeInterval bufferTime) {
        QPLog(@"[I] asset=%@, bufferTime=%.2f", asset, bufferTime);
    };
}

- (void)takeThumbnailImageAtSpecifiedTime:(NSTimeInterval)currentTime
{
    if (currentTime > .5 && currentTime < 2) {
        QP_Run_OnMainThread(^{
            UIImage *thumbnailImage = [self.player.currentPlayerManager thumbnailImageAtCurrentTime];
            [self configureControlView:thumbnailImage];
        });
    }
}

#pragma mark - IJKFFOptions

- (void)configureIJKPlayer:(ZFIJKPlayerManager *)manager forModel:(QPPlayerModel *)model
{
    IJKFFOptions *options = manager.options;
    [options setPlayerOptionIntValue:QPPlayerHardDecoding() forKey:@"videotoolbox"];
    [options setCodecOptionIntValue:IJK_AVDISCARD_DEFAULT forKey:@"skip_loop_filter"];
    [options setCodecOptionIntValue:IJK_AVDISCARD_DEFAULT forKey:@"skip_frame"];

    if (model.isLocalVideo) {
        return;
    }

    NSString *scheme = [NSURL URLWithString:model.videoUrl].scheme.lowercaseString;
    if ([scheme hasPrefix:@"rtsp"]) {
        [options setFormatOptionValue:@"tcp" forKey:@"rtsp_transport"];
    }

    if ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) {
        // Keep IJK's default probing and buffering for HTTP video and HLS.
        [options setFormatOptionIntValue:15 * 1000 * 1000 forKey:@"rw_timeout"];
        [options setFormatOptionIntValue:1 forKey:@"reconnect"];
        [options setFormatOptionIntValue:2 forKey:@"reconnect_delay_max"];
        if (model.webUserAgent.length > 0) {
            [options setFormatOptionValue:model.webUserAgent forKey:@"user_agent"];
        }
        if (model.webReferer.length > 0) {
            [options setFormatOptionValue:model.webReferer forKey:@"referer"];
        }
    }
}

@end
