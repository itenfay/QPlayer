//
//  QPLivePresenter.h
//  QPlayer
//
//  Created by Tenfay on 2023/3/2.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPWebPresenter.h"

@interface QPLivePresenter : QPWebPresenter

- (void)openChannelWithTitle:(NSString *)title urlString:(NSString *)urlString didOpenWebsite:(void (^)(void))didOpenWebsite;

@end
