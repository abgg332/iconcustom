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

// Icon-name black/white list editor, kept in this translation unit so the compiled
// source set stays fixed. Uses only the shared preference API; no logging, no sampling.
@interface ICCNameListController : UITableViewController
@property(nonatomic, copy) NSArray<NSString *> *names;
@end
@implementation ICCNameListController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"图标黑白名单";
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)refresh {
    NSDictionary *rules = ICCPreferenceValues()[ICCNameRulesKey];
    NSArray *keys = [rules isKindOfClass:NSDictionary.class] ? [rules allKeys] : @[];
    self.names = [keys sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 3; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (section == 1) return self.names.count ?: 1;
    return 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"匹配模式", @"图标名称与大小", @""][section];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"白名单：只按名单中的图标与大小缩放；黑名单：名单中的图标不缩放，其余按比例。";
    if (section == 1) return @"名称为微信图标资源名，不区分大小写，自动忽略扩展名与 @2x/@3x。";
    return @"";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"mode"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"mode"];
        cell.textLabel.text = @[@"关闭", @"白名单", @"黑名单"][indexPath.row];
        cell.accessoryType = ICCListMode() == indexPath.row ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        return cell;
    }
    if (indexPath.section == 1) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"rule"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"rule"];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        if (!self.names.count) {
            cell.textLabel.text = @"暂无条目";
            cell.detailTextLabel.text = @"";
        } else {
            NSString *name = self.names[indexPath.row];
            cell.textLabel.text = name;
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%%", ICCPreferenceValues()[ICCNameRulesKey][name]];
        }
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"add"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"add"];
    cell.textLabel.text = @"添加图标名称与大小";
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.textColor = UIColor.systemBlueColor;
    return cell;
}
- (BOOL)tableView:(__unused UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && self.names.count > 0;
}
- (void)tableView:(__unused UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 1 || (NSUInteger)indexPath.row >= self.names.count) return;
    NSMutableDictionary *rules = [ICCPreferenceValues()[ICCNameRulesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    [rules removeObjectForKey:self.names[(NSUInteger)indexPath.row]];
    if (!ICCSavePreference(ICCNameRulesKey, rules)) { [self showSaveError]; return; }
    [self refresh];
}
- (void)saveMode:(NSInteger)mode {
    if (!ICCSavePreference(ICCListModeKey, @(mode))) [self showSaveError];
    [self refresh];
}
- (void)promptRule:(NSString *)initialName percent:(NSInteger)percent {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:initialName ? @"编辑图标" : @"添加图标"
        message:@"输入图标资源名与大小百分比（50–150）" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"图标名称，如 icons_filled_more2";
        field.text = initialName ?: @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"百分比 50–150";
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%ld", (long)percent];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *name = ICCNormalizeIconName(alert.textFields[0].text);
        NSInteger value = alert.textFields[1].text.integerValue;
        if (!name || value < 50 || value > 150) { [weakSelf showInvalidName]; return; }
        NSMutableDictionary *rules = [ICCPreferenceValues()[ICCNameRulesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
        if (initialName && ![initialName isEqualToString:name]) [rules removeObjectForKey:initialName];
        rules[name] = @(value);
        if (!ICCSavePreference(ICCNameRulesKey, rules)) { [weakSelf showSaveError]; return; }
        [weakSelf refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showInvalidName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入无效"
        message:@"图标名仅支持字母与数字，大小需为 50–150。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showSaveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存"
        message:@"偏好写入未成功，已重新读取当前配置。请稍后重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
    [self refresh];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) { [self saveMode:indexPath.row]; return; }
    if (indexPath.section == 1) {
        if (!self.names.count) return;
        NSString *name = self.names[indexPath.row];
        NSInteger percent = [ICCPreferenceValues()[ICCNameRulesKey][name] integerValue];
        [self promptRule:name percent:percent];
        return;
    }
    [self promptRule:nil percent:100];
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
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:)
        name:ICCPreferencesChangedNotification object:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    ICCReloadPreferences();
    [self.tableView reloadData];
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
- (BOOL)isNameListRow:(NSIndexPath *)path { return path.section == 2 && (NSUInteger)path.row == [self keysForSection:2].count; }
- (void)preferencesChanged:(__unused NSNotification *)note {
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
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 4; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger count = (NSInteger)[self keysForSection:section].count;
    if (section == 2) count += 1;
    return count > 0 ? count : 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"总开关", @"会话与列表", @"界面图标", @"恢复默认"][section];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *values = ICCPreferenceValues();
    if ([self isNameListRow:indexPath]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"namelist"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"namelist"];
        cell.textLabel.text = @"图标黑白名单";
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        NSDictionary *rules = values[ICCNameRulesKey];
        NSUInteger count = [rules isKindOfClass:NSDictionary.class] ? ((NSDictionary *)rules).count : 0;
        NSInteger mode = ICCListMode();
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %lu 个图标",
            @[@"关闭", @"白名单", @"黑名单"][mode], (unsigned long)count];
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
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
    cell.textLabel.numberOfLines = 0;
    if (indexPath.section == 0) {
        cell.textLabel.text = @"启用图标自定义";
        UISwitch *toggle = [UISwitch new]; toggle.on = [values[@"enabled"] boolValue];
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.text = @"恢复全部默认设置";
        cell.textLabel.textColor = UIColor.systemRedColor;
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
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self isNameListRow:indexPath]) {
        [self.navigationController pushViewController:[ICCNameListController new] animated:YES];
        return;
    }
    if ([self isSliderSection:indexPath.section]) { [self editPercentageAtRow:indexPath]; return; }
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
