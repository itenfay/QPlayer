//
//  QPHomeView.m
//
//  Created by Tenfay on 2017/6/28. ( https://github.com/itenfay/QPlayer )
//  Copyright © 2017 Tenfay. All rights reserved.
//

#import "QPHomeView.h"

@interface QPHomeView ()
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIButton *emptyStateButton;
@property (nonatomic, copy) HomeReloadDataBlock reloadDataBlock;
@end

@implementation QPHomeView

- (instancetype)init
{
    self = [super init];
    if (self) {
        [self setup];
    }
    return self;
}

- (void)setup
{
    self.backgroundColor = [UIColor clearColor];
}

- (void)buildView
{
    [self setupTableView];
    [self setupRefreshHeader];
    [self setupEmptyState];
}

- (void)setupTableView
{
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.dataSource      = _adapter;
    self.tableView.delegate        = _adapter;
    self.tableView.separatorStyle  = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight       = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 50.f;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    //[self.tableView registerClass:QPFileTableViewCell.class forCellReuseIdentifier:@"QPFileCellIdentifier"];
    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 0;
    }
    if (@available(iOS 26.0, *)) {
        self.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAlways;
    }
    [self.tableView autoresizing];
    [self addSubview:self.tableView];
}

- (void)setupRefreshHeader
{
    @QPWeakify(self);
    [self.tableView setupRefreshHeader:^{
        [weak_self loadNewData];
    }];
}

- (void)setupEmptyState
{
    UIImageView *imageView = [[UIImageView alloc] initWithImage:QPImageNamed(@"icon_data_empty")];
    imageView.contentMode = UIViewContentModeScaleAspectFit;

    UILabel *label = [[UILabel alloc] init];
    label.text = @"暂无本地资源，点击刷新";
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = UIColor.grayColor;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;

    UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[imageView, label]];
    content.axis = UILayoutConstraintAxisVertical;
    content.alignment = UIStackViewAlignmentCenter;
    content.spacing = 12.f;
    content.userInteractionEnabled = NO;
    content.translatesAutoresizingMaskIntoConstraints = NO;

    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityLabel = label.text;
    button.hidden = YES;
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [button addTarget:self action:@selector(onTapEmptyState) forControlEvents:UIControlEventTouchUpInside];
    [button addSubview:content];
    [self addSubview:button];
    self.emptyStateButton = button;

    UILayoutGuide *safeArea = self.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [button.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
        [button.centerYAnchor constraintEqualToAnchor:safeArea.centerYAnchor],
        [button.widthAnchor constraintLessThanOrEqualToAnchor:safeArea.widthAnchor constant:-32.f],
        [content.leadingAnchor constraintEqualToAnchor:button.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:button.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:button.topAnchor],
        [content.bottomAnchor constraintEqualToAnchor:button.bottomAnchor],
    ]];
}

- (void)onTapEmptyState
{
    if (![self.tableView isRefreshing:QPRefreshPositionHeader]) {
        [self.tableView beginRefreshing:QPRefreshPositionHeader];
    }
}

- (void)updateEmptyState
{
    self.emptyStateButton.hidden = self.adapter.dataSource.count > 0;
}

- (void)reloadData:(HomeReloadDataBlock)block
{
    _reloadDataBlock = block;
}

- (void)loadNewData
{
    [self delayToScheduleTask:1.5 completion:^{
        [self endRefreshing];
    }];
    !_reloadDataBlock ?: _reloadDataBlock();
}

- (UITableView *)tableView
{
    if (!_tableView) {
        CGRect frame;
        if (@available(iOS 26.0, *)) {
            frame = self.bounds;
        } else {
            frame = CGRectMake(0, 0, QPScreenWidth, self.height - QPTabBarHeight);
        }
        _tableView   = [[UITableView alloc] initWithFrame:frame style:UITableViewStylePlain];
    }
    return _tableView;
}

- (void)endRefreshing
{
    if ([self.tableView isRefreshing:QPRefreshPositionHeader]) {
        [self.tableView endRefreshing:QPRefreshPositionHeader];
    }
}

- (void)reloadUI
{
    [self.tableView reloadData];
    [self updateEmptyState];
}

@end
