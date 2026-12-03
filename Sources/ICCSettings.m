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

// Icon whitelist editor, kept in this translation unit so the compiled
// source set stays fixed. Uses only the shared preference API; no logging, no sampling.
@interface ICCNameListController : UITableViewController
@property(nonatomic, copy) NSArray<NSString *> *names;
@end
@implementation ICCNameListController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"图标白名单";
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)refresh {
    NSDictionary *rules = ICCPreferenceValues()[ICCNameRulesKey];
    NSArray *keys = [rules isKindOfClass:NSDictionary.class] ? [rules allKeys] : @[];
    self.names = [keys sortedArrayUsingSelector:@selector(compare:)];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 2; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return self.names.count ?: 1;
    return 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"图标名称与大小", @""][section];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"只有名单中的图标会按设定大小缩放，其余图标保持原样。名称不区分大小写，自动忽略扩展名与 @2x/@3x。";
    return @"";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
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
    return indexPath.section == 0 && self.names.count > 0;
}
- (void)tableView:(__unused UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 0 || (NSUInteger)indexPath.row >= self.names.count) return;
    NSMutableDictionary *rules = [ICCPreferenceValues()[ICCNameRulesKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    [rules removeObjectForKey:self.names[(NSUInteger)indexPath.row]];
    if (!ICCSavePreference(ICCNameRulesKey, rules)) { [self showSaveError]; return; }
    [self refresh];
}
- (void)promptRule:(NSString *)initialName percent:(NSInteger)percent {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:initialName ? @"编辑图标" : @"添加图标"
        message:@"输入图标资源名与大小百分比（10–500，可独立控制，不受其他开关限制）" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"图标名称，如 icons_filled_more2";
        field.text = initialName ?: @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"百分比 10–500";
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%ld", (long)percent];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *name = ICCNormalizeIconName(alert.textFields[0].text);
        NSInteger value = alert.textFields[1].text.integerValue;
        if (!name || value < 10 || value > 500) { [weakSelf showInvalidName]; return; }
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
        message:@"图标名可含字母、数字、下划线与连字符，且至少一个字母或数字；大小需为 10–500，可独立控制。" preferredStyle:UIAlertControllerStyleAlert];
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
    if (indexPath.section == 0) {
        if (!self.names.count) return;
        NSString *name = self.names[indexPath.row];
        NSInteger percent = [ICCPreferenceValues()[ICCNameRulesKey][name] integerValue];
        [self promptRule:name percent:percent];
        return;
    }
    [self promptRule:nil percent:100];
}
@end

@class ICCDyeWhitelistController;

// Random-mode whitelist editor: icon names that keep their original color.
@interface ICCDyeWhitelistController : UITableViewController
@property(nonatomic, copy) NSArray<NSString *> *names;
@end
@implementation ICCDyeWhitelistController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"随机染色白名单";
    self.navigationItem.rightBarButtonItem = self.editButtonItem;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)refresh {
    NSArray *white = ICCPreferenceValues()[ICCDyeWhitelistKey];
    self.names = [white isKindOfClass:NSArray.class] ? white : @[];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 3; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (self.names.count ?: 1) : 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"保留原色的图标" : (section == 2 ? @"批量导入" : @"");
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"名单中的图标在随机模式下不使用随机颜色，保持微信原始颜色。";
    if (section == 2) return @"每行一个图标资源名，自动去重，最多保留 200 个。";
    return @"";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"wl"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"wl"];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.text = self.names.count ? self.names[(NSUInteger)indexPath.row] : @"暂无条目";
        if (!self.names.count) cell.textLabel.textColor = UIColor.tertiaryLabelColor;
        else cell.textLabel.textColor = UIColor.labelColor;
        return cell;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"wladd"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"wladd"];
    cell.textLabel.text = indexPath.section == 1 ? @"添加图标名称" : @"批量导入名称";
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.textColor = UIColor.systemBlueColor;
    return cell;
}
- (BOOL)tableView:(__unused UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 0 && self.names.count > 0;
}
- (void)tableView:(__unused UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 0 ||
        (NSUInteger)indexPath.row >= self.names.count) return;
    NSMutableArray *white = [ICCPreferenceValues()[ICCDyeWhitelistKey] mutableCopy] ?: [NSMutableArray array];
    [white removeObjectAtIndex:(NSUInteger)indexPath.row];
    if (!ICCSavePreference(ICCDyeWhitelistKey, white)) [self saveError];
    [self refresh];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) { [self promptAdd]; return; }
    if (indexPath.section == 2) { [self promptImportNames]; return; }
    if (!self.names.count) { [self promptAdd]; return; }
    NSString *name = self.names[(NSUInteger)indexPath.row];
    __weak typeof(self) weak = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        NSMutableArray *white = [ICCPreferenceValues()[ICCDyeWhitelistKey] mutableCopy] ?: [NSMutableArray array];
        [white removeObject:name];
        if (!ICCSavePreference(ICCDyeWhitelistKey, white)) [weak saveError];
        [weak refresh];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:indexPath];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)promptAdd {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加图标名称"
        message:@"输入微信图标资源名" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"icons_filled_home";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"添加" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = ICCNormalizeIconName(alert.textFields.firstObject.text);
        if (!name) { [weak invalid]; return; }
        NSMutableArray *white = [ICCPreferenceValues()[ICCDyeWhitelistKey] mutableCopy] ?: [NSMutableArray array];
        if (![white containsObject:name]) [white addObject:name];
        if (!ICCSavePreference(ICCDyeWhitelistKey, white)) [weak saveError];
        [weak refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)promptImportNames {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"批量导入名称"
        message:@"每行一个图标资源名，如 icons_filled_home" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"icons_filled_home\nicons_filled_search";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"导入" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        NSMutableArray *white = [ICCPreferenceValues()[ICCDyeWhitelistKey] mutableCopy] ?: [NSMutableArray array];
        NSUInteger found = 0;
        for (NSString *piece in [text componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]) {
            if (piece.length == 0) continue;
            NSString *name = ICCNormalizeIconName(piece);
            if (!name) continue;
            ++found;
            if (white.count >= 200 || [white containsObject:name]) continue;
            [white addObject:name];
        }
        if (!found) { [weak invalid]; return; }
        if (!ICCSavePreference(ICCDyeWhitelistKey, white)) { [weak saveError]; return; }
        [weak refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)invalid {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入无效"
        message:@"图标名可含字母、数字、下划线与连字符，且至少一个字母或数字。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)saveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存"
        message:@"偏好写入未成功，已重新读取当前配置。请稍后重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
    [self refresh];
}
@end

// SVG dye settings. Editable color slots (HEX), a per-mode color mapping, a
// random-mode whitelist and batch color import. Uses only the shared preference
// API; all names/colors are validated before persistence.
@interface ICCDyeController : UITableViewController
@end
@interface ICCDyeController ()
@property(nonatomic, strong) NSArray<NSString *> *whitelist;
@property(nonatomic, strong) NSArray<NSString *> *mapNames;
@end
@implementation ICCDyeController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"SVG 图标染色";
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
        name:ICCPreferencesChangedNotification object:nil];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reload]; }
- (void)reload {
    NSDictionary *values = ICCPreferenceValues();
    NSDictionary *map = values[ICCDyeMapKey];
    NSArray *names = [map isKindOfClass:NSDictionary.class] ? [map allKeys] : @[];
    self.mapNames = [names sortedArrayUsingSelector:@selector(compare:)];
    NSArray *white = values[ICCDyeWhitelistKey];
    self.whitelist = [white isKindOfClass:NSArray.class] ? white : @[];
    [self.tableView reloadData];
}
- (NSInteger)mode { return [ICCPreferenceValues()[ICCDyeModeKey] integerValue]; }
- (BOOL)enabled { return [ICCPreferenceValues()[ICCDyeEnabledKey] boolValue]; }

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 4; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case 0: return 2;                       // switch + mode
        case 1: return self.mode == 0 ? (NSInteger)ICCDyeSlotCount() + 1 // random slots + whitelist entry
                                      : (NSInteger)self.mapNames.count + 1; // specific map + add
        case 2: return 2;                       // import random / import specific
        default: return 1;                      // clear cache
    }
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"染色系统";
    if (section == 1) return self.mode == 0 ? @"随机颜色" : @"指定颜色映射";
    if (section == 2) return @"批量导入";
    return @"";
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"关闭后所有 SVG 图标使用微信原始颜色。随机模式把图标稳定分配到启用的颜色槽；指定模式按图标名使用你设定的颜色。";
    if (section == 1) return self.mode == 0 ? @"留空表示关闭该槽。同一图标每次都分配到同一个颜色槽。" : @"为每个图标名指定一个颜色，未列出的图标保留原色。";
    if (section == 2) return @"每行一个颜色，支持 #RGB / #RRGGBB / #RRGGBBAA；最多取前 8 个有效颜色。";
    return @"清除内存中的颜色对象缓存，下次使用会按当前配置重建。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *values = ICCPreferenceValues();
    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.numberOfLines = 0;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"启用 SVG 染色";
            UISwitch *toggle = [UISwitch new];
            toggle.on = self.enabled;
            toggle.accessibilityLabel = cell.textLabel.text;
            [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"颜色模式";
            cell.detailTextLabel.text = self.mode == 0 ? @"随机" : @"指定";
            cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }
    if (indexPath.section == 1 && self.mode == 0) {
        if (indexPath.row < (NSInteger)ICCDyeSlotCount()) {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"randomslot"] ?:
                [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"randomslot"];
            NSArray *slots = values[ICCDyeRandomColorsKey];
            NSString *hex = indexPath.row < (NSInteger)((NSArray *)slots).count ? slots[(NSUInteger)indexPath.row] : @"";
            cell.textLabel.text = [NSString stringWithFormat:@"颜色 %lu", (unsigned long)(indexPath.row + 1)];
            cell.detailTextLabel.text = ICCDyeIsValidHex(hex) ? hex : @"未设置";
            cell.detailTextLabel.textColor = ICCDyeIsValidHex(hex) ? UIColor.secondaryLabelColor : UIColor.tertiaryLabelColor;
            cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"white"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"white"];
        cell.textLabel.text = @"随机染色白名单";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 个图标", (unsigned long)self.whitelist.count];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 1 && self.mode == 1) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"map"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"map"];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        if (indexPath.row < (NSInteger)self.mapNames.count) {
            NSString *name = self.mapNames[(NSUInteger)indexPath.row];
            cell.textLabel.text = name;
            cell.detailTextLabel.text = ((NSDictionary *)values[ICCDyeMapKey])[name];
        } else {
            cell.textLabel.text = @"添加图标与颜色";
            cell.detailTextLabel.text = @"";
            cell.textLabel.textColor = UIColor.systemBlueColor;
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.textLabel.text = indexPath.row == 0 ? @"导入随机颜色" : @"导入指定颜色";
        cell.textLabel.textColor = UIColor.systemBlueColor;
        return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.textLabel.text = @"清除颜色缓存";
    cell.textLabel.textColor = UIColor.systemRedColor;
    return cell;
}

- (BOOL)tableView:(__unused UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && self.mode == 1 && (NSUInteger)indexPath.row < self.mapNames.count;
}
- (void)tableView:(__unused UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 1 ||
        self.mode != 1 || (NSUInteger)indexPath.row >= self.mapNames.count) return;
    NSMutableDictionary *map = [ICCPreferenceValues()[ICCDyeMapKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    [map removeObjectForKey:self.mapNames[(NSUInteger)indexPath.row]];
    if (!ICCSavePreference(ICCDyeMapKey, map)) [self saveError];
    [self reload];
}

- (void)enabledChanged:(UISwitch *)toggle {
    if (!ICCSavePreference(ICCDyeEnabledKey, @(toggle.on))) [self saveError];
    [self reload];
}
- (void)chooseMode {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"颜色模式" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSInteger mode = 0; mode <= 1; ++mode) {
        NSString *title = mode == 0 ? @"随机" : @"指定";
        __weak typeof(self) weak = self;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if (!ICCSavePreference(ICCDyeModeKey, @(mode))) [weak saveError];
            [weak reload];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.tableView;
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)editRandomSlot:(NSUInteger)index {
    NSArray *slots = ICCPreferenceValues()[ICCDyeRandomColorsKey];
    NSString *current = index < slots.count ? slots[index] : @"";
    [self promptHexTitle:[NSString stringWithFormat:@"颜色 %lu（留空关闭）", (unsigned long)(index + 1)]
                 current:current done:^(NSString *hex) {
        NSMutableArray *next = [slots mutableCopy] ?: [NSMutableArray array];
        while (next.count < ICCDyeSlotCount()) [next addObject:@""];
        next[index] = hex;
        if (!ICCSavePreference(ICCDyeRandomColorsKey, next)) [self saveError];
        [self reload];
    }];
}
- (void)promptHexTitle:(NSString *)title current:(NSString *)current done:(void (^)(NSString *hex))done {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"输入 #RGB / #RRGGBB / #RRGGBBAA，留空关闭" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current ?: @"";
        field.placeholder = @"#FF9500";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length == 0) { done(@""); return; }
        NSString *hex = ICCDyeNormalizeHex(text);
        if (!hex) { [self invalidHex]; return; }
        done(hex);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)promptMap:(NSString *)initialName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:initialName ? @"编辑映射" : @"添加图标与颜色"
        message:@"输入图标资源名与颜色（#RRGGBB）" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"图标名称，如 icons_filled_home";
        field.text = initialName ?: @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"#FF9500";
        NSDictionary *map = ICCPreferenceValues()[ICCDyeMapKey];
        field.text = initialName ? (map[initialName] ?: @"") : @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *name = ICCNormalizeIconName(alert.textFields[0].text);
        NSString *hex = ICCDyeNormalizeHex(alert.textFields[1].text);
        if (!name || !hex) { [weak invalidHex]; return; }
        NSMutableDictionary *map = [ICCPreferenceValues()[ICCDyeMapKey] mutableCopy] ?: [NSMutableDictionary dictionary];
        if (initialName && ![initialName isEqualToString:name]) [map removeObjectForKey:initialName];
        map[name] = hex;
        if (!ICCSavePreference(ICCDyeMapKey, map)) [weak saveError];
        [weak reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)editWhitelist {
    ICCDyeWhitelistController *list = [ICCDyeWhitelistController new];
    [self.navigationController pushViewController:list animated:YES];
}
- (void)importColors:(BOOL)random {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:(random ? @"导入随机颜色" : @"导入指定颜色")
        message:@"每行一个颜色，最多前 8 个有效颜色" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"#FF0000 #00FF00 #0000FF";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"导入" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        NSArray *lines = [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
        NSMutableArray *hexes = [NSMutableArray array];
        for (NSString *line in lines) {
            NSString *hex = ICCDyeNormalizeHex(line);
            if (hex) [hexes addObject:hex];
            if (hexes.count >= ICCDyeSlotCount()) break;
        }
        if (!hexes.count) { [weak invalidHex]; return; }
        NSMutableArray *slots = [NSMutableArray arrayWithCapacity:ICCDyeSlotCount()];
        for (NSUInteger i = 0; i < ICCDyeSlotCount(); ++i) [slots addObject:(i < hexes.count ? hexes[i] : @"")];
        NSString *key = random ? ICCDyeRandomColorsKey : ICCDyeSpecificColorsKey;
        if (!ICCSavePreference(key, slots)) [weak saveError];
        [weak reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)clearCache {
    ICCDyeResetColorCache();
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已清除" message:@"颜色缓存已清空"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)invalidHex {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入无效"
        message:@"请使用 #RGB / #RRGGBB / #RRGGBBAA 格式，图标名为字母数字下划线连字符。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)saveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存"
        message:@"偏好写入未成功，已重新读取当前配置。请稍后重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
    [self reload];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) { if (indexPath.row == 1) [self chooseMode]; return; }
    if (indexPath.section == 1) {
        if (self.mode == 0) {
            if (indexPath.row < (NSInteger)ICCDyeSlotCount()) [self editRandomSlot:(NSUInteger)indexPath.row];
            else [self editWhitelist];
        } else {
            NSString *name = (NSUInteger)indexPath.row < self.mapNames.count ? self.mapNames[(NSUInteger)indexPath.row] : nil;
            [self promptMap:name];
        }
        return;
    }
    if (indexPath.section == 2) { [self importColors:indexPath.row == 0]; return; }
    if (indexPath.section == 3) { [self clearCache]; return; }
}
@end

@interface ICCSettingsController ()
@property(nonatomic) BOOL iccPreferenceRefreshScheduled;
@end

@implementation ICCSettingsController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"DD的图标自定义";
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
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 8; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSInteger count = (NSInteger)[self keysForSection:section].count;
    if (section == 2) count += 1;
    if (section == 4 || section == 5 || section == 6) return 1;
    return count > 0 ? count : 1;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"总开关", @"会话与列表", @"界面图标", @"SVG 图标染色", @"列表圆角（WcMax）", @"通用圆角（WcMax）", @"气泡圆角（WcMax）", @"恢复默认"][section];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *values = ICCPreferenceValues();
    if ([self isNameListRow:indexPath]) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"namelist"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"namelist"];
        cell.textLabel.text = @"图标白名单";
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        NSDictionary *rules = values[ICCNameRulesKey];
        NSUInteger count = [rules isKindOfClass:NSDictionary.class] ? ((NSDictionary *)rules).count : 0;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 个图标", (unsigned long)count];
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
        cell.textLabel.text = @"启用DD的图标自定义";
        UISwitch *toggle = [UISwitch new]; toggle.on = [values[@"enabled"] boolValue];
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 4) {
        cell.textLabel.text = @"列表圆角";
        cell.detailTextLabel.text = ICCListCornerEnabledStatus() ? @"已启用" : @"未启用";
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 5) {
        cell.textLabel.text = @"通用圆角";
        cell.detailTextLabel.text = @"头像·搜索框·左滑菜单·相册·朋友圈·表情·工具栏·导航栏·输入框";
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 6) {
        cell.textLabel.text = @"气泡圆角";
        cell.detailTextLabel.text = @"气泡颜色与圆角（浅色/深色、消息类型开关）";
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 3) {
        cell.textLabel.text = @"SVG 图标染色";
        cell.detailTextLabel.text = [values[ICCDyeEnabledKey] boolValue] ? @"已启用" : @"未启用";
        cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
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
    if (indexPath.section == 3) {
        [self.navigationController pushViewController:[ICCDyeController new] animated:YES];
        return;
    }
    if (indexPath.section == 4) {
        [self.navigationController pushViewController:[ICCListCornerController new] animated:YES];
        return;
    }
    if (indexPath.section == 5) {
        [self.navigationController pushViewController:[ICCGeneralCornerController new] animated:YES];
        return;
    }
    if (indexPath.section == 6) {
        [self.navigationController pushViewController:[ICCBubbleCornerController new] animated:YES];
        return;
    }
    if (indexPath.section != 7) return;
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
