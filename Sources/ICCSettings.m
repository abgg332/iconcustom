#import "ICC.h"
#import <math.h>

@interface ICCScaleCell : UITableViewCell
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *valueLabel;
@property(nonatomic, strong) UISlider *slider;
@property(nonatomic, copy) NSString *preferenceKey;
@end
@implementation ICCScaleCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (!self) return nil;
    _titleLabel = [UILabel new];
    _titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _titleLabel.adjustsFontForContentSizeCategory = YES;
    _titleLabel.numberOfLines = 0;
    _valueLabel = [UILabel new];
    _valueLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _valueLabel.adjustsFontForContentSizeCategory = YES;
    _valueLabel.textColor = UIColor.secondaryLabelColor;
    [_valueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    _slider = [UISlider new];
    _slider.minimumValue = 50;
    _slider.maximumValue = 150;
    _slider.continuous = NO;
    _slider.accessibilityHint = @"调整后松开生效；轻点此行可以输入精确百分比";
    for (UIView *view in @[_titleLabel, _valueLabel, _slider]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:view];
    }
    UILayoutGuide *m = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_titleLabel.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [_titleLabel.topAnchor constraintEqualToAnchor:m.topAnchor constant:4],
        [_titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_valueLabel.leadingAnchor constant:-12],
        [_valueLabel.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [_valueLabel.centerYAnchor constraintEqualToAnchor:_titleLabel.centerYAnchor],
        [_slider.topAnchor constraintGreaterThanOrEqualToAnchor:_titleLabel.bottomAnchor constant:8],
        [_slider.topAnchor constraintGreaterThanOrEqualToAnchor:_valueLabel.bottomAnchor constant:8],
        [_slider.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [_slider.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [_slider.bottomAnchor constraintEqualToAnchor:m.bottomAnchor constant:-4]
    ]];
    return self;
}
@end

@interface ICCSettingsController ()
@property(nonatomic) BOOL iccPreferenceRefreshScheduled;
@end

@implementation ICCSettingsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"图标自定义";
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 80;
    [self.tableView registerClass:ICCScaleCell.class forCellReuseIdentifier:@"scale"];
    self.tableView.tableHeaderView = [self authorHeader];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:)
        name:ICCPreferencesChangedNotification object:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    ICCReloadPreferences();
    [self.tableView reloadData];
}
- (UIView *)authorHeader {
    UIView *header = [UIView new];
    UIImageView *avatar = [[UIImageView alloc] initWithImage:
        [UIImage imageWithContentsOfFile:[ICCResourceBundle() pathForResource:@"AuthorAvatar" ofType:@"png"]]];
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    avatar.layer.cornerRadius = 26;
    avatar.clipsToBounds = YES;
    avatar.isAccessibilityElement = NO;
    UILabel *title = [UILabel new];
    title.text = @"图标自定义";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    title.adjustsFontForContentSizeCategory = YES; title.numberOfLines = 0;
    UILabel *subtitle = [UILabel new];
    subtitle.text = @"ZuoTian · 1.0.0";
    subtitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    subtitle.adjustsFontForContentSizeCategory = YES;
    subtitle.textColor = UIColor.secondaryLabelColor;
    UIStackView *labels = [[UIStackView alloc] initWithArrangedSubviews:@[title, subtitle]];
    labels.axis = UILayoutConstraintAxisVertical; labels.spacing = 5;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[avatar, labels]];
    row.spacing = 14; row.alignment = UIStackViewAlignmentCenter;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [avatar.widthAnchor constraintEqualToConstant:52], [avatar.heightAnchor constraintEqualToConstant:52],
        [row.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:20],
        [row.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-20],
        [row.topAnchor constraintEqualToAnchor:header.topAnchor constant:20],
        [row.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-14]
    ]];
    return header;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIView *header = self.tableView.tableHeaderView;
    if (!header) return;
    CGFloat width = self.tableView.bounds.size.width;
    CGFloat height = [header systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
    if (fabs(header.frame.size.height - height) > 0.5 || fabs(header.frame.size.width - width) > 0.5) {
        header.frame = CGRectMake(0, 0, width, height);
        self.tableView.tableHeaderView = header;
    }
}
// Section 1 = conversation surfaces, section 2 = additional interface surfaces.
- (NSArray<NSString *> *)keysForSection:(NSInteger)section {
    if (section == 1) return @[@"friendScale", @"publicScale", @"toolbarScale", @"attachmentScale"];
    if (section == 2) return @[@"bottomScale", @"menuScale", @"globalScale"];
    return @[];
}
- (NSArray<NSString *> *)titlesForSection:(NSInteger)section {
    if (section == 1) return @[@"好友头像", @"公众号头像", @"聊天输入栏图标", @"＋面板功能图标"];
    if (section == 2) return @[@"底栏 4 个图标", @"长按菜单图标", @"其他界面图标（全局）"];
    return @[];
}
- (double)maximumForSection:(NSInteger)section row:(NSInteger)row {
    return (section == 1 && row < 2) ? 125.0 : 150.0;
}
- (NSString *)keyAtIndexPath:(NSIndexPath *)path {
    NSArray<NSString *> *keys = [self keysForSection:path.section];
    if (path.row < 0 || (NSUInteger)path.row >= keys.count) return nil;
    return keys[path.row];
}
- (NSString *)titleAtIndexPath:(NSIndexPath *)path {
    NSArray<NSString *> *titles = [self titlesForSection:path.section];
    if (path.row < 0 || (NSUInteger)path.row >= titles.count) return nil;
    return titles[path.row];
}
- (BOOL)isSliderSection:(NSInteger)section { return section == 1 || section == 2; }
- (void)preferencesChanged:(__unused NSNotification *)note {
    // Save posts a synchronous local notification and may receive a Darwin echo.
    // Never reload/rebind a table cell from inside its slider's event callback.
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self preferencesChanged:nil]; }); return;
    }
    if (self.iccPreferenceRefreshScheduled) return;
    self.iccPreferenceRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.iccPreferenceRefreshScheduled = NO;
        NSDictionary *values = ICCPreferenceValues();
        NSArray<NSString *> *all = [[strongSelf keysForSection:1] arrayByAddingObjectsFromArray:[strongSelf keysForSection:2]];
        for (UITableViewCell *visible in strongSelf.tableView.visibleCells) {
            if ([visible isKindOfClass:ICCScaleCell.class]) {
                ICCScaleCell *cell = (ICCScaleCell *)visible;
                if (cell.slider.tracking || ![all containsObject:cell.preferenceKey]) continue;
                NSNumber *value = values[cell.preferenceKey];
                if (cell.slider.value != value.floatValue) cell.slider.value = value.floatValue;
                cell.valueLabel.text = [NSString stringWithFormat:@"%@%%", value];
                cell.slider.accessibilityValue = cell.valueLabel.text;
                cell.slider.enabled = [values[@"enabled"] boolValue];
            } else if ([visible.accessoryView isKindOfClass:UISwitch.class]) {
                UISwitch *toggle = (UISwitch *)visible.accessoryView;
                if (!toggle.tracking) toggle.on = [values[@"enabled"] boolValue];
            }
        }
    });
}
- (void)scaleTrackingFinished:(__unused UISlider *)slider { [self preferencesChanged:nil]; }
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 5; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger count = (NSInteger)[self keysForSection:section].count;
    return count > 0 ? count : 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"总开关", @"会话与列表", @"界面图标", @"恢复默认", @"适配状态"][section];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"关闭时撤销本插件的全部缩放。七个比例默认均为 100%，不会自动改变微信外观。";
    if (section == 1) return @"100% 为微信当前大小。头像支持 50–125%（行高固定，放太大只会互相重叠），输入栏与＋面板图标支持 50–150%。松开滑块生效；轻点该行可输入百分比。只缩放已识别的图像，不改文字、消息图片或原有点击区域。";
    if (section == 2) return @"底栏指微信/通讯录/发现/我 四个标签的图标，长按菜单指长按消息弹出的操作图标，其他界面指发现页、我页面等列表里的功能图标。三者互相独立，支持 50–150%。";
    if (section == 3) return @"重置仅清除本插件的开关与七个比例，不删除微信或其他插件的数据。";
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"未知";
    return [NSString stringWithFormat:@"当前微信 %@。会话与列表沿用 8.0.54 头部结构的运行时校验；界面图标基于真机 8.0.78 的视图结构证据。两侧都在类、方法签名或结构不符时直接跳过，不猜测、不改几何。", version];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *values = ICCPreferenceValues();
    if ([self isSliderSection:indexPath.section]) {
        ICCScaleCell *cell = [tableView dequeueReusableCellWithIdentifier:@"scale" forIndexPath:indexPath];
        NSString *key = [self keyAtIndexPath:indexPath];
        cell.preferenceKey = key;
        cell.titleLabel.text = [self titleAtIndexPath:indexPath];
        cell.valueLabel.text = [NSString stringWithFormat:@"%@%%", values[key]];
        cell.slider.maximumValue = [self maximumForSection:indexPath.section row:indexPath.row];
        cell.slider.value = [values[key] floatValue];
        cell.slider.accessibilityLabel = cell.titleLabel.text;
        cell.slider.accessibilityValue = cell.valueLabel.text;
        [cell.slider removeTarget:nil action:NULL forControlEvents:UIControlEventValueChanged];
        [cell.slider addTarget:self action:@selector(scaleChanged:) forControlEvents:UIControlEventValueChanged];
        UIControlEvents finished = UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel;
        [cell.slider removeTarget:self action:@selector(scaleTrackingFinished:) forControlEvents:finished];
        [cell.slider addTarget:self action:@selector(scaleTrackingFinished:) forControlEvents:finished];
        cell.slider.enabled = [values[@"enabled"] boolValue];
        return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.numberOfLines = 0;
    if (indexPath.section == 0) {
        cell.textLabel.text = @"启用图标自定义";
        UISwitch *toggle = [UISwitch new]; toggle.on = [values[@"enabled"] boolValue];
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 3) {
        cell.textLabel.text = @"恢复全部默认设置";
        cell.textLabel.textColor = UIColor.systemRedColor;
    } else {
        NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"未知";
        cell.textLabel.text = [NSString stringWithFormat:@"微信 %@ · 查看适配信息", version];
        cell.detailTextLabel.text = ICCIsRegistered() ? @"已向微信收纳注册设置入口" : @"微信收纳注册状态待确认";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)showSaveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存"
        message:@"偏好写入未成功，已重新读取当前配置。请关闭此页后重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
    [self preferencesChanged:nil];
}
- (void)enabledChanged:(UISwitch *)toggle {
    if (!ICCSavePreference(@"enabled", @(toggle.on))) [self showSaveError];
}
- (void)scaleChanged:(UISlider *)slider {
    UIView *view = slider.superview;
    while (view && ![view isKindOfClass:ICCScaleCell.class]) view = view.superview;
    if (![view isKindOfClass:ICCScaleCell.class]) return;
    ICCScaleCell *cell = (ICCScaleCell *)view;
    NSIndexPath *path = [self.tableView indexPathForCell:cell];
    NSString *key = [cell.preferenceKey copy];
    if (!path || cell.slider != slider || ![self isSliderSection:path.section]) return;
    NSString *expected = [self keyAtIndexPath:path];
    if (!key || ![key isEqualToString:expected]) return;
    if (!ICCSavePreference(key, @(round(slider.value)))) [self showSaveError];
    [self preferencesChanged:nil];
}
- (void)editPercentageAtRow:(NSIndexPath *)path {
    if (![ICCPreferenceValues()[@"enabled"] boolValue]) return;
    NSString *key = [self keyAtIndexPath:path];
    NSString *title = [self titleAtIndexPath:path];
    if (!key || !title) return;
    NSInteger maximum = (NSInteger)[self maximumForSection:path.section row:path.row];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:[NSString stringWithFormat:@"输入 50–%ld 的整数，100 表示原大小。", (long)maximum]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [ICCPreferenceValues()[key] stringValue];
        field.accessibilityLabel = @"大小百分比";
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSCharacterSet *invalid = NSCharacterSet.decimalDigitCharacterSet.invertedSet;
        if (!text.length || [text rangeOfCharacterFromSet:invalid].location != NSNotFound ||
            text.integerValue < 50 || text.integerValue > maximum) {
            UIAlertController *error = [UIAlertController alertControllerWithTitle:@"数值超出范围"
                message:[NSString stringWithFormat:@"请输入 50–%ld 的整数。", (long)maximum] preferredStyle:UIAlertControllerStyleAlert];
            [error addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:error animated:YES completion:nil];
            return;
        }
        if (!ICCSavePreference(key, @(text.integerValue))) [weakSelf showSaveError];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showRuntimeStatus {
    UIViewController *page = [UIViewController new]; page.title = @"适配信息";
    UITextView *text = [UITextView new];
    text.editable = NO; text.alwaysBounceVertical = YES;
    text.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    text.adjustsFontForContentSizeCategory = YES;
    text.backgroundColor = UIColor.systemBackgroundColor;
    text.textContainerInset = UIEdgeInsetsMake(16, 16, 16, 16);
    NSDictionary *status = ICCRuntimeStatus() ?: @{};
    NSData *data = [NSJSONSerialization dataWithJSONObject:status options:NSJSONWritingPrettyPrinted error:NULL];
    NSString *details = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"暂时没有可用状态";
    text.text = [NSString stringWithFormat:@"当前微信：%@\n图标自定义 1.0.0，七个比例各自独立。会话与列表一侧来自 8.0.54 头部结构的运行时校验；界面图标一侧来自真机 8.0.78 的视图结构证据。两侧都在类名、方法签名或视图结构不符时直接跳过，不做猜测。计数为进程累计事件，不等于唯一视图数或渲染成功。日志不记录联系人标识、聊天、图片或视图地址。\n\n%@",
                 status[@"hostVersion"] ?: @"未知", details];
    page.view = text;
    [self.navigationController pushViewController:page animated:YES];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self isSliderSection:indexPath.section]) { [self editPercentageAtRow:indexPath]; return; }
    if (indexPath.section == 4) { [self showRuntimeStatus]; return; }
    if (indexPath.section != 3) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"恢复默认设置？"
        message:@"将关闭本插件，并把七个比例恢复为 100%。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        if (!ICCResetPreferences()) [weakSelf showSaveError];
        [weakSelf preferencesChanged:nil];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
