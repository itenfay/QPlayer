//
//  QPDropListViewPresenter.m
//  QPlayer
//
//  Created by Tenfay on 2023/3/2.
//  Copyright © 2023 Tenfay. All rights reserved.
//

#import "QPDropListViewPresenter.h"
#import "QPDropListViewCell.h"
#import "QPDropListView.h"

NSString *const kResourceBundle   = @"QPDropListView.bundle";
NSString *const kDropListDataFile = @"DropListViewData.dat";

@implementation QPDropListViewPresenter

- (QPDropListView *)dropListView
{
    return (QPDropListView*)_view;
}

- (NSString *)customBundlePath
{
    // QPDropListView.bundle
    NSString *path = [NSBundle.mainBundle pathForResource:kResourceBundle ofType:nil];
    NSString *bundlePath = [NSBundle bundleWithPath:path].bundlePath;
    return bundlePath;
}

- (NSURL *)documentsURL
{
    return [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
}

- (NSURL *)channelOverridesURL
{
    return [self.documentsURL URLByAppendingPathComponent:@"LiveChannelOverrides.plist"];
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)bundledChannelsWithFileName:(NSString *)fileName
{
    NSURL *url = [NSBundle.mainBundle URLForResource:fileName withExtension:nil];
    return url ? [NSArray arrayWithContentsOfURL:url error:nil] : nil;
}

- (NSDictionary<NSString *, NSString *> *)channelOverrides
{
    NSURL *overridesURL = self.channelOverridesURL;
    NSDictionary<NSString *, NSString *> *savedOverrides = [NSDictionary dictionaryWithContentsOfURL:overridesURL error:nil];
    if (savedOverrides) {
        return savedOverrides;
    }

    NSURL *legacyURL = [self.documentsURL URLByAppendingPathComponent:kDropListDataFile];
    NSArray *savedChannels = [NSArray arrayWithContentsOfURL:legacyURL error:nil];
    if (savedChannels.count == 0) {
        return @{};
    }

    // Older versions copied the whole default list into Documents before applying user edits.
    NSArray<NSDictionary<NSString *, NSString *> *> *legacyDefaults = [self bundledChannelsWithFileName:@"LegacyDropListViewData.dat"];
    if (legacyDefaults.count == 0) {
        return @{};
    }
    NSMutableDictionary<NSString *, NSString *> *legacySources = [NSMutableDictionary dictionaryWithCapacity:legacyDefaults.count];
    for (NSDictionary<NSString *, NSString *> *channel in legacyDefaults) {
        [legacySources addEntriesFromDictionary:channel];
    }

    NSMutableDictionary<NSString *, NSString *> *overrides = [NSMutableDictionary dictionary];
    for (id entry in savedChannels) {
        if (![entry isKindOfClass:NSDictionary.class] || [entry count] != 1) {
            continue;
        }
        NSDictionary *channel = entry;
        id title = channel.allKeys.firstObject;
        id url = channel[title];
        if ([title isKindOfClass:NSString.class] && [url isKindOfClass:NSString.class] &&
            [url length] > 0 && ![url isEqualToString:legacySources[title]]) {
            overrides[title] = url;
        }
    }
    if (![overrides writeToURL:overridesURL atomically:YES]) {
        QPLog(@"Unable to migrate live channel overrides");
    }
    return overrides;
}

- (NSArray<NSDictionary<NSString *, NSString *> *> *)channelList
{
    NSArray<NSDictionary<NSString *, NSString *> *> *defaults = [self bundledChannelsWithFileName:kDropListDataFile];
    NSMutableDictionary<NSString *, NSString *> *overrides = [self channelOverrides].mutableCopy;
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *channels = [NSMutableArray arrayWithCapacity:defaults.count + overrides.count];
    for (NSDictionary<NSString *, NSString *> *channel in defaults) {
        NSString *title = channel.allKeys.firstObject;
        NSString *customURL = overrides[title];
        [channels addObject:customURL ? @{title: customURL} : channel];
        [overrides removeObjectForKey:title];
    }

    // Keep user-edited channels even when they are no longer bundled.
    for (NSString *title in [overrides.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
        [channels addObject:@{title: overrides[title]}];
    }
    return channels;
}

- (NSString *)titleForSourceURL:(NSString *)url
{
    for (NSDictionary<NSString *, NSString *> *channel in [self channelList]) {
        NSString *title = channel.allKeys.firstObject;
        if ([channel[title] isEqualToString:url]) {
            return title;
        }
    }
    return url;
}

- (void)updateValue:(NSString *)value forChannel:(NSString *)title
{
    if (title.length == 0 || value.length == 0) {
        return;
    }
    NSMutableDictionary<NSString *, NSString *> *overrides = [self channelOverrides].mutableCopy;
    overrides[title] = value;
    if (![overrides writeToURL:self.channelOverridesURL atomically:YES]) {
        QPLog(@"Unable to save live channel override for %@", title);
    }
}

- (void)loadData
{
    [QPHudUtils showActivityMessageInWindow:@"加载中，请稍等"];
    [self fetchDataSource];
    [self delayToScheduleTask:0.3 completion:^{
        [QPHudUtils hideHUD];
        [[self dropListView] refreshUI];
    }];
}

- (void)fetchDataSource
{
    [[self dropListView].adapter.dataSource removeAllObjects];
    
    for (NSDictionary<NSString *, NSString *> *dict in [self channelList]) {
        QPDropListModel *model = [[QPDropListModel alloc] init];
        model.m_title = dict.allKeys.firstObject;
        model.m_content = dict.allValues.firstObject;
        model.sortName = model.m_title;
        [[self dropListView].adapter.dataSource addObject:model];
    }
}

- (UITableViewCell *)cellForRowAtIndexPath:(NSIndexPath *)indexPath forAdapter:(QPListViewAdapter *)adapter
{
    static NSString *cellID = @"DropListViewCellIdentifier";
    
    QPDropListView *dropListView = [self dropListView];
    QPDropListViewCell *cell = [dropListView.m_tableView dequeueReusableCellWithIdentifier:cellID];
    if (!cell) {
        UINib *nib = [UINib nibWithNibName:NSStringFromClass([QPDropListViewCell class]) bundle:nil];
        cell = [nib instantiateWithOwner:nil options:nil].firstObject;
    }
    cell.contentView.backgroundColor = UIColor.clearColor;
    cell.backgroundColor = UIColor.clearColor;
    cell.selectionStyle  = UITableViewCellSelectionStyleNone;
    
    [[self dropListView].adapter bindModelTo:cell
                                 atIndexPath:indexPath
                                    withView:_view];
    
    return cell;
}

- (void)selectCell:(BaseModel *)model atIndexPath:(NSIndexPath *)indexPath forAdapter:(QPListViewAdapter *)adapter
{
    QPDropListModel *_model = (QPDropListModel *)model;
    QPLog(@"title=%@, content=%@", _model.m_title, _model.m_content);
    !self.onSelectRowHandler ?:
    self.onSelectRowHandler(indexPath.row, _model.m_title, _model.m_content);
}

@end
