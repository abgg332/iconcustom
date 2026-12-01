// Settings screens for the three WcMax visual feature groups.
#import "ICC.h"
#import <objc/runtime.h>

@interface ICCVisualController : UITableViewController
@property(nonatomic) NSInteger visualStyle; // 0 bubble, 1 list, 2 corners
@end

static NSArray<NSArray<NSString *> *> *ICCCornerModules(void) {
    return @[
        @[@"avatar", @"头像圆角", @"0"],
        @[@"album", @"相册圆角", @"16"],
        @[@"search", @"搜索框圆角", @"12"],
        @[@"slidemenu", @"侧滑菜单圆角", @"14"],
        @[@"moments", @"朋友圈圆角", @"12"],
        @[@"emoticon", @"表情面板圆角", @"10"],
        @[@"inputtool", @"输入工具栏圆角", @"12"],
        @[@"chatnavbar", @"聊天导航栏圆角", @"12"],
        @[@"inputbox", @"输入框圆角", @"10"]
    ];
}

static char ICCVisualKeySlot;

@implementation ICCVisualController
- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) _visualStyle = (NSInteger)style;
    return self;
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    ICCReloadPreferences();
    [self.tableView reloadData];
}
- (NSString *)title {
    if (_visualStyle == 0) return @"气泡圆角";
    if (_visualStyle == 1) return @"列表圆角";
    return @"圆角相关";
}
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView {
    return _visualStyle == 2 ? (NSInteger)ICCCornerModules().count : (_visualStyle == 0 ? 4 : 3);
}
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (_visualStyle == 0) return ((NSNumber *)@[@2, @2, @2, @2][(NSUInteger)section]).integerValue;
    if (_visualStyle == 1) return ((NSNumber *)@[@4, @4, @4][(NSUInteger)section]).integerValue;
    return 5;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (_visualStyle == 0) return @[@"气泡圆角", @"圆角与类型", @"发送方气泡颜色", @"接收方气泡颜色"][(NSUInteger)section];
    if (_visualStyle == 1) return @[@"列表圆角", @"间距与背景", @"边框"][(NSUInteger)section];
    return ICCCornerModules()[(NSUInteger)section][1];
}
- (NSString *)keyForSection:(NSInteger)section row:(NSInteger)row {
    if (_visualStyle == 0) {
        if (section == 0) return row == 0 ? ICCBubbleEnabledKey : ICCBubbleRadiusKey;
        if (section == 1) return row == 0 ? ICCBubbleRadiusKey : ICCBubbleKindsKey;
        if (section == 2) return row == 0 ? ICCBubbleSenderLightKey : ICCBubbleSenderDarkKey;
        return row == 0 ? ICCBubbleReceiverLightKey : ICCBubbleReceiverDarkKey;
    }
    if (_visualStyle == 1) {
        if (section == 0) return @[ICCListEnabledKey, ICCListRadiusKey, ICCListMarginKey, ICCListBgLightKey][(NSUInteger)row];
        if (section == 1) return @[ICCListTopSpacingKey, ICCListNormalSpacingKey, ICCListBorderWidthKey, ICCListBgDarkKey][(NSUInteger)row];
        return @[ICCListBorderEnabledKey, ICCListBorderWidthKey, ICCListBorderLightKey, ICCListBorderDarkKey][(NSUInteger)row];
    }
    NSString *slug = ICCCornerModules()[(NSUInteger)section][0];
    return @[ICCCornerEnabledPrefix, ICCCornerRadiusPrefix, ICCCornerBorderPrefix,
             ICCCornerBorderWidthPrefix, ICCCornerColorPrefix][(NSUInteger)row] ?:
        [ICCCornerEnabledPrefix stringByAppendingString:slug];
}
- (NSString *)displayKeyForSection:(NSInteger)section row:(NSInteger)row {
    if (_visualStyle != 2) return [self keyForSection:section row:row];
    NSString *slug = ICCCornerModules()[(NSUInteger)section][0];
    NSString *prefix = @[ICCCornerEnabledPrefix, ICCCornerRadiusPrefix, ICCCornerBorderPrefix,
                         ICCCornerBorderWidthPrefix, ICCCornerColorPrefix][(NSUInteger)row];
    return [prefix stringByAppendingString:slug];
}
- (NSString *)labelForSection:(NSInteger)section row:(NSInteger)row {
    if (_visualStyle == 0) return @[@[@"启用气泡圆角", @"圆角半径"],
                              @[@"圆角半径", @"允许的消息类型"],
                              @[@"浅色模式颜色", @"深色模式颜色"],
                              @[@"浅色模式颜色", @"深色模式颜色"]][(NSUInteger)section][(NSUInteger)row];
    if (_visualStyle == 1) return @[@[@"启用列表圆角", @"圆角半径", @"左右内收", @"浅色背景色"],
                              @[@"置顶会话顶部间距", @"普通会话间距", @"边框宽度", @"深色背景色"],
                              @[@"启用边框", @"边框宽度", @"浅色边框色", @"深色边框色"]][(NSUInteger)section][(NSUInteger)row];
    return @[@"启用圆角", @"圆角半径", @"启用描边", @"描边宽度", @"描边颜色"][(NSUInteger)row];
}
- (BOOL)isSwitchKey:(NSString *)key {
    return [key isEqualToString:ICCBubbleEnabledKey] || [key isEqualToString:ICCListEnabledKey] ||
           [key isEqualToString:ICCListBorderEnabledKey] ||
           [key hasPrefix:ICCCornerEnabledPrefix] || [key hasPrefix:ICCCornerBorderPrefix];
}
- (BOOL)isColorKey:(NSString *)key {
    return [key hasPrefix:ICCCornerColorPrefix] || [key isEqualToString:ICCBubbleSenderLightKey] ||
           [key isEqualToString:ICCBubbleSenderDarkKey] || [key isEqualToString:ICCBubbleReceiverLightKey] ||
           [key isEqualToString:ICCBubbleReceiverDarkKey] || [key isEqualToString:ICCListBgLightKey] ||
           [key isEqualToString:ICCListBgDarkKey] || [key isEqualToString:ICCListBorderLightKey] ||
           [key isEqualToString:ICCListBorderDarkKey];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *key = [self displayKeyForSection:indexPath.section row:indexPath.row];
    NSDictionary *values = ICCPreferenceValues();
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"visual"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"visual"];
    cell.textLabel.text = [self labelForSection:indexPath.section row:indexPath.row];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.accessoryView = nil;
    if ([self isSwitchKey:key]) {
        UISwitch *toggle = [UISwitch new];
        toggle.on = [values[key] boolValue];
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        objc_setAssociatedObject(toggle, &ICCVisualKeySlot, key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        id value = values[key];
        if ([self isColorKey:key]) {
            NSString *hex = [value isKindOfClass:NSString.class] ? (NSString *)value : @"";
            cell.detailTextLabel.text = hex.length ? hex : @"未设置";
            UIView *swatch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
            UIColor *color = UIColor.clearColor;
            // Decode manually (hex strings are stored in ICC prefs).
            NSString *digits = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
            if (digits.length >= 6) {
                unsigned rgb = 0;
                [[NSScanner scannerWithString:[digits substringToIndex:6]] scanHexInt:&rgb];
                color = [UIColor colorWithRed:((rgb >> 16) & 0xff) / 255.0
                                       green:((rgb >> 8) & 0xff) / 255.0
                                        blue:(rgb & 0xff) / 255.0 alpha:1];
            }
            swatch.backgroundColor = color;
            swatch.layer.cornerRadius = 4;
            swatch.layer.borderWidth = 1;
            swatch.layer.borderColor = UIColor.separatorColor.CGColor;
            cell.accessoryView = swatch;
        } else {
            cell.detailTextLabel.text = [value description] ?: @"";
        }
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)switchChanged:(UISwitch *)toggle {
    NSString *key = objc_getAssociatedObject(toggle, &ICCVisualKeySlot);
    if (key) ICCSavePreference(key, @(toggle.on));
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *key = [self displayKeyForSection:indexPath.section row:indexPath.row];
    if ([self isSwitchKey:key]) return;
    NSString *title = [self labelForSection:indexPath.section row:indexPath.row];
    BOOL color = [self isColorKey:key];
    BOOL kinds = [key isEqualToString:ICCBubbleKindsKey];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:color ? @"输入 #RRGGBB 或 #RRGGBBAA" : (kinds ? @"逗号分隔的消息类型关键词，留空表示全部" : @"输入数值（0–200）") preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [ICCPreferenceValues()[key] description] ?: @"";
        field.accessibilityLabel = title;
    }];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (color && !ICCDyeIsValidHex(text)) return;
        if (!color && !kinds && (!text.length || text.integerValue < 0 || text.integerValue > 200)) return;
        if (kinds && text.length > 200) return;
        id value = color ? ICCDyeNormalizeHex(text) : (kinds ? (id)text : (id)@(text.integerValue));
        if (!ICCSavePreference(key, value)) [weakSelf showSaveError];
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showSaveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存" message:@"偏好写入未成功，请重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
