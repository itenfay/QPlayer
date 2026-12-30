//
//  QPPictureInPictureContext.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/2.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPPictureInPictureContext.h"
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>
#import "QPPlayerController.h"
#import "QPPlaybackContext.h"
#import "EasyPlayer.h"

#import <ZFPlayer/ZFKVOController.h>

static char QPPictureInPicturePossibleContext;
static const NSTimeInterval QPPictureInPictureStartTimeout = 15.0;

@interface QPPictureInPictureContext () <AVPictureInPictureControllerDelegate, EasyPlayerDelegate>
@property (nonatomic, strong) QPPlayerModel *playerModel;
@property (nonatomic, strong) AVPictureInPictureController *pipVC;
@property (nonatomic, strong) ZFKVOController *possibilityObserver;
@property (nonatomic, strong) ZFPlayerController *inlinePlayer;
@property (nonatomic, strong) EasyPlayer *fallbackPlayer;
@property (nonatomic, strong) NSObject *startRequest;
@property (nonatomic, assign) BOOL startSubmitted;
@property (nonatomic, assign) BOOL pausedInlineForHandoff;
@end

@implementation QPPictureInPictureContext

#pragma mark - Config PlayerModel

- (void)configPlayerModel:(QPPlayerModel *)model
{
    self.playerModel = [[QPPlayerModel alloc] init];
    self.playerModel.isLocalVideo = model.isLocalVideo;
    self.playerModel.isZFPlayerPlayback = model.isZFPlayerPlayback;
    self.playerModel.isIJKPlayerPlayback = model.isIJKPlayerPlayback;
    self.playerModel.isMediaPlayerPlayback = model.isMediaPlayerPlayback;
    self.playerModel.videoTitle = model.videoTitle;
    self.playerModel.videoUrl = model.videoUrl;
    self.playerModel.coverUrl = model.coverUrl;
    self.playerModel.webUserAgent = model.webUserAgent;
    self.playerModel.webReferer = model.webReferer;
    self.playerModel.seekToTime = model.seekToTime;
}

#pragma mark - Picture in Picture

- (BOOL)isPictureInPictureValid
{
    return self.pipVC != nil || self.startRequest != nil;
}

- (BOOL)isPictureInPicturePossible
{
    return self.pipVC.isPictureInPicturePossible;
}

- (BOOL)isPictureInPictureActive
{
    return self.pipVC.isPictureInPictureActive;
}

- (BOOL)isPictureInPictureSuspended
{
    return self.pipVC.isPictureInPictureSuspended;
}

- (void)check
{
    if ([self isPictureInPictureValid]) {
        [self reset];
    }
}

- (void)startPictureInPicture
{
    if (!QPPlayerPictureInPictureEnabled()) {
        [QPHudUtils showInfoMessage:@"请在设置中开启小窗播放！"];
        return;
    }
    if (![AVPictureInPictureController isPictureInPictureSupported]) {
        [QPHudUtils showInfoMessage:@"当前设备不支持小窗播放！"];
        return;
    }
    if (!self.presenter || [self isPictureInPictureValid]) {
        return;
    }

    QPPlayerPresenter *presenter = (QPPlayerPresenter *)self.presenter;
    ZFPlayerController *inlinePlayer = presenter.player;
    if (inlinePlayer.orientationObserver.isFullScreen) {
        [QPHudUtils showErrorMessage:@"全屏不能小窗播放啦！"];
        return;
    }

    id<ZFPlayerMediaPlayback> manager = inlinePlayer.currentPlayerManager;
    if (!manager.assetURL || !inlinePlayer.containerView.window) {
        [QPHudUtils showWarnMessage:@"视频尚未准备好，请稍后再试"];
        return;
    }

    self.inlinePlayer = inlinePlayer;
    NSObject *request = [[NSObject alloc] init];
    self.startRequest = request;
    @QPWeakify(self);
    QP_After_Dispatch(QPPictureInPictureStartTimeout, ^{
        if (weak_self.startRequest == request) {
            [weak_self failToStart:@"小窗播放准备超时，请重试"];
        }
    });

    if ([manager isKindOfClass:ZFAVPlayerManager.class]) {
        ZFAVPlayerManager *avManager = (ZFAVPlayerManager *)manager;
        [self preparePictureInPictureWithLayer:avManager.avPlayerLayer];
    } else {
        [self prepareFallbackPlayerWithURL:manager.assetURL];
    }
}

- (void)preparePictureInPictureWithLayer:(AVPlayerLayer *)layer
{
    if (!layer) {
        [self failToStart:@"视频尚未准备好，请稍后再试"];
        return;
    }
    AVPictureInPictureController *controller = [[AVPictureInPictureController alloc] initWithPlayerLayer:layer];
    if (!controller) {
        [self failToStart:@"无法启动小窗播放"];
        return;
    }
    self.pipVC = controller;
    controller.delegate = self;
    self.possibilityObserver = [[ZFKVOController alloc] initWithTarget:controller];
    [self.possibilityObserver safelyAddObserver:self
                                    forKeyPath:@"pictureInPicturePossible"
                                       options:NSKeyValueObservingOptionNew
                                       context:&QPPictureInPicturePossibleContext];
    [self startPictureInPictureIfPossible];
}

- (void)startPictureInPictureIfPossible
{
    if (!self.startRequest || self.startSubmitted || !self.pipVC.isPictureInPicturePossible) {
        return;
    }
    self.startSubmitted = YES;
    [self.pipVC startPictureInPicture];
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context
{
    if (context != &QPPictureInPicturePossibleContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    @QPWeakify(self);
    QP_Run_OnMainThread(^{
        if (object == weak_self.pipVC) {
            [weak_self startPictureInPictureIfPossible];
        }
    });
}

- (void)stopPictureInPicture
{
    if (self.pipVC.isPictureInPictureActive || self.pipVC.isPictureInPictureSuspended) {
        [self.pipVC stopPictureInPicture];
    } else {
        [self reset];
    }
}

- (void)playerScreenDidCloseForPresenter:(QPPlayerPresenter *)presenter
{
    if (self.presenter == presenter) {
        self.presenter = nil;
        if (self.startSubmitted || self.pipVC.isPictureInPictureActive || self.pipVC.isPictureInPictureSuspended) {
            if (!self.fallbackPlayer) {
                // The PiP controller still uses this inline AVPlayer.
                return;
            }
            self.inlinePlayer = nil;
        } else {
            [self reset];
        }
    }
    [presenter.player stopCurrentPlayingView];
}

- (void)reset
{
    BOOL resumeInline = self.startRequest && self.pausedInlineForHandoff && self.presenter;
    self.startRequest = nil;
    self.startSubmitted = NO;
    self.pausedInlineForHandoff = NO;

    [self.possibilityObserver safelyRemoveAllObservers];
    self.possibilityObserver = nil;
    self.pipVC.delegate = nil;
    [self.pipVC stopPictureInPicture];
    self.pipVC = nil;

    self.fallbackPlayer.delegate = nil;
    [self.fallbackPlayer.player.currentItem cancelPendingSeeks];
    [self.fallbackPlayer pause];
    [self.fallbackPlayer removePlayerFrame];
    self.fallbackPlayer = nil;

    QPPlayerController *playerVC = (QPPlayerController *)((QPPlayerPresenter *)self.presenter).viewController;
    [playerVC hideOverlayLayer];
    if (resumeInline) {
        [self.inlinePlayer.currentPlayerManager play];
    }
    self.inlinePlayer = nil;
}

- (void)failToStart:(NSString *)message
{
    [self reset];
    [QPHudUtils showErrorMessage:message];
}

#pragma mark - Fallback for IJKPlayer and other playback engines

- (void)prepareFallbackPlayerWithURL:(NSURL *)url
{
    if (!QPActiveAudioSession(YES)) {
        [self failToStart:@"音频会话启动失败，无法小窗播放"];
        return;
    }

    UIView *containerView = self.inlinePlayer.containerView;
    self.fallbackPlayer = [[EasyPlayer alloc] initWithURL:url automaticallyPlays:NO];
    self.fallbackPlayer.delegate = self;
    self.fallbackPlayer.muted = YES;
    [self.fallbackPlayer showInView:containerView withFrame:containerView.bounds];
}

- (void)pauseInlineForFallback
{
    id<ZFPlayerMediaPlayback> manager = self.inlinePlayer.currentPlayerManager;
    if (manager.isPlaying) {
        self.pausedInlineForHandoff = YES;
        [manager pause];
    }
}

- (void)playerReadyToPlay:(EasyPlayer *)player
{
    if (player != self.fallbackPlayer || !self.startRequest) {
        return;
    }
    id<ZFPlayerMediaPlayback> manager = self.inlinePlayer.currentPlayerManager;
    NSTimeInterval time = manager.currentTime;
    NSTimeInterval duration = CMTimeGetSeconds(player.player.currentItem.duration);
    if (isfinite(duration) && time > 0 && time < duration) {
        [self pauseInlineForFallback];
        @QPWeakify(self);
        [player seekToTime:time completionHandler:^(BOOL finished) {
            QP_Run_OnMainThread(^{
                if (player == weak_self.fallbackPlayer) {
                    if (finished) {
                        [weak_self startFallbackPlayer:player];
                    } else {
                        [weak_self failToStart:@"无法同步小窗播放进度"];
                    }
                }
            });
        }];
    } else {
        [self startFallbackPlayer:player];
    }
}

- (void)startFallbackPlayer:(EasyPlayer *)player
{
    [player.player playImmediatelyAtRate:self.inlinePlayer.currentPlayerManager.rate];
    [self preparePictureInPictureWithLayer:player.playerLayer];
}

- (void)player:(EasyPlayer *)player didFailWithError:(NSError *)error
{
    if (player == self.fallbackPlayer) {
        QPLog(@"[PiP] fallback player error: %@", error);
        if (self.startRequest) {
            [self failToStart:@"此视频无法启动小窗播放"];
        } else {
            [self stopPictureInPicture];
        }
    }
}

#pragma mark - AVPictureInPictureControllerDelegate

- (void)pictureInPictureControllerWillStartPictureInPicture:(AVPictureInPictureController *)controller
{
    if (controller == self.pipVC && self.fallbackPlayer) {
        [self pauseInlineForFallback];
    }
}

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)controller
{
    if (controller != self.pipVC) {
        return;
    }
    self.startRequest = nil;
    self.startSubmitted = NO;
    [self.possibilityObserver safelyRemoveAllObservers];
    self.possibilityObserver = nil;

    if (self.fallbackPlayer) {
        id<ZFPlayerMediaPlayback> manager = self.inlinePlayer.currentPlayerManager;
        self.fallbackPlayer.muted = manager.isMuted;
        if (manager && !self.pausedInlineForHandoff) {
            [self.fallbackPlayer pause];
        }
        QPPlayerController *playerVC = (QPPlayerController *)((QPPlayerPresenter *)self.presenter).viewController;
        [playerVC showOverlayLayer];
    }
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)controller
{
    if (controller != self.pipVC) {
        return;
    }

    AVPlayer *fallback = self.fallbackPlayer.player;
    QPPlayerPresenter *presenter = (QPPlayerPresenter *)self.presenter;
    AVPlayer *player = controller.playerLayer.player;
    NSTimeInterval time = fallback ? CMTimeGetSeconds(fallback.currentTime) : 0;
    BOOL shouldPlay = player.timeControlStatus != AVPlayerTimeControlStatusPaused;
    [self reset];

    id<ZFPlayerMediaPlayback> manager = presenter.player.currentPlayerManager;
    if (fallback && manager) {
        if (isfinite(time) && time > 0 && time < manager.totalTime) {
            @QPWeakify(self);
            [presenter seekToTime:time completionHandler:^(BOOL finished) {
                QP_Run_OnMainThread(^{
                    if (shouldPlay && manager.isPreparedToPlay && ![weak_self isPictureInPictureValid]) {
                        [manager play];
                    }
                });
            }];
        } else if (shouldPlay) {
            [manager play];
        }
    } else if (manager.playState == ZFPlayerPlayStatePlaying && !shouldPlay) {
        [manager pause];
    } else if (manager.playState == ZFPlayerPlayStatePaused && shouldPlay) {
        [manager play];
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller failedToStartPictureInPictureWithError:(NSError *)error
{
    if (controller == self.pipVC) {
        QPLog(@"[PiP] start error: %@", error);
        [self failToStart:@"无法启动小窗播放，请重试"];
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController *)controller
 restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))completionHandler
{
    if (controller != self.pipVC) {
        completionHandler(NO);
        return;
    }
    if (self.presenter) {
        completionHandler(YES);
        return;
    }
    UINavigationController *navigationController = self.tf_currentNavigationController;
    if (!navigationController) {
        completionHandler(NO);
        return;
    }

    AVPlayerItem *item = controller.playerLayer.player.currentItem;
    NSTimeInterval time = item ? CMTimeGetSeconds(item.currentTime) : 0;
    NSTimeInterval duration = item ? CMTimeGetSeconds(item.duration) : 0;
    self.playerModel.seekToTime = isfinite(duration) && time > 0 && time < duration ? time : 0;
    QPPlayerModel *model = self.playerModel;
    [self reset];
    QPPlaybackContext *context = [[QPPlaybackContext alloc] init];
    UIViewController *previousController = navigationController.topViewController;
    [context playVideoWithModel:model];
    completionHandler(navigationController.topViewController != previousController);
}

@end
