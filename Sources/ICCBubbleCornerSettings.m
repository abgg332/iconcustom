// 气泡圆角设置页：写入 WcMax 原样源码 BubbleStyleHooks.xm 读取的 com.wechat.enhance 键。
// 颜色以 NSKeyedArchiver 归档 UIColor 存储，与 WCStyleCachedColor 读取方式一致；
// 写入后清颜色缓存并广播 WcMaxThemeMaterialDidChangeNotification，Hook 会刷新可见气泡。
#import "ICC.h"
#import <UIKit/UIKit.h>
#import "WcMax/Hooks/WcMaxStyleColorCache.h"
#import "WcMax/Controllers/WcMaxMaterialStore.h"

static NSString * const kBubbleCornerEnabledKey   = @"kBubbleCornerEnabled";
static NSString * const kBubbleCornerRadiusKey    = @"kBubbleCornerRadius";
static NSString * const kBubbleSenderColorLightKey = @"kBubbleSenderColorLight";
static NSString * const kBubbleReceiverColorLightKey = @"kBubbleReceiverColorLight";
static NSString * const kBubbleSenderColorDarkKey   = @"kBubbleSenderColorDark";
static NSString * const kBubbleReceiverColorDarkKey = @"kBubbleReceiverColorDark";
static NSString * const kBubbleEnableTextKey       = @"kBubbleEnableText";
static NSString * const kBubbleEnableCardKey       = @"kBubbleEnableCard";
static NSString * const kBubbleEnableLocationKey   = @"kBubbleEnableLocation";
static NSString * const kBubbleEnableMergeForwardKey = @"kBubbleEnableMergeForward";
static NSString * const kBubbleEnableTransferKey   = @"kBubbleEnableTransfer";
static NSString * const kBubbleEnableRedPacketKey  = @"kBubbleEnableRedPacket";

static NSUserDefaults *ICCBCDefaults(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:ICCWcMaxSuite];
}
static UIColor *ICCBCcolorFromDefaults(NSString *key, UIColor *fallback) {
    NSData *data = [ICCBCDefaults() objectForKey:key];
    if (![data isKindOfClass:NSData.class]) return fallback;
    return [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:nil] ?: fallback;
}
static NSString *ICCBChexOfColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return @"#FFFFFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)round(r * 255), (int)round(g * 255), (int)round(b * 255)];
}
static BOOL ICCBChexToColor(NSString *raw, UIColor **out) {
    if (![raw isKindOfClass:NSString.class]) return NO;
    NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([text hasPrefix:@"#"]) text = [text substringFromIndex:1];
    if (text.length != 6) return NO;
    NSString *allowed = @"0123456789abcdefABCDEF";
    for (NSUInteger i = 0; i < text.length; ++i)
        if (![allowed containsString:[text substringWithRange:NSMakeRange(i, 1)]]) return NO;
    unsigned int value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:text];
    if (![scanner scanHexInt:&value]) return NO;
    *out = [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                           green:((value >> 8) & 0xFF) / 255.0
                            blue:(value & 0xFF) / 255.0 alpha:1.0];
    return YES;
}

@interface ICCBubbleCornerController ()
- (void)promptRadius;
- (void)promptColorKey:(NSString *)key title:(NSString *)title fallback:(UIColor *)fallback;
- (void)invalidInput;
@end

@implementation ICCBubbleCornerController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"气泡圆角";
}

- (void)commit {
    NSUserDefaults *d = ICCBCDefaults();
    [d synchronize];
    WCStyleResetColorCache();
    [NSNotificationCenter.defaultCenter postNotificationName:WcMaxThemeMaterialDidChangeNotification object:nil];
    [self.tableView reloadData];
}
- (void)saveBool:(BOOL)value key:(NSString *)key {
    [ICCBCDefaults() setBool:value forKey:key];
    [self commit];
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 4; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    BOOL enabled = [ICCBCDefaults() boolForKey:kBubbleCornerEnabledKey];
    if (section == 0) return 1;
    if (!enabled) return 0;
    if (section == 1) return 1;
    if (section == 2) return 6;
    return 4;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"总开关", @"圆角", @"生效的消息类型", @"气泡颜色"][(NSUInteger)section];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"开启后可自定义气泡颜色与圆角，各消息类型需单独勾选。";
    if (section == 1) return @"圆角程度范围 0 - 30 像素。";
    if (section == 2) return @"未勾选的消息类型保持微信默认样式。";
    return @"浅色/深色模式下发送方与接收方气泡颜色，输入 #RRGGBB。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUserDefaults *d = ICCBCDefaults();
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (indexPath.section == 0) {
        cell.textLabel.text = @"启用气泡圆角";
        UISwitch *toggle = [UISwitch new];
        toggle.on = [d boolForKey:kBubbleCornerEnabledKey];
        [toggle addTarget:self action:@selector(enableChanged:) forControlEvents:UIControlEventValueChanged];
        toggle.accessibilityLabel = cell.textLabel.text;
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 1) {
        cell.textLabel.text = @"圆角程度";
        CGFloat radius = [d objectForKey:kBubbleCornerRadiusKey] ? [d floatForKey:kBubbleCornerRadiusKey] : 18.0;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%.1f px", radius];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if (indexPath.section == 2) {
        NSArray *titles = @[@"通用类型（文本/语音/图片/视频等）", @"名片消息", @"位置消息", @"合并转发", @"微信转账", @"微信红包"];
        NSArray *keys = @[kBubbleEnableTextKey, kBubbleEnableCardKey, kBubbleEnableLocationKey,
                          kBubbleEnableMergeForwardKey, kBubbleEnableTransferKey, kBubbleEnableRedPacketKey];
        cell.textLabel.text = titles[(NSUInteger)indexPath.row];
        UISwitch *toggle = [UISwitch new];
        toggle.on = [d boolForKey:keys[(NSUInteger)indexPath.row]];
        toggle.tag = indexPath.row;
        [toggle addTarget:self action:@selector(typeChanged:) forControlEvents:UIControlEventValueChanged];
        toggle.accessibilityLabel = cell.textLabel.text;
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        NSArray *titles = @[@"浅色·发送方", @"浅色·接收方", @"深色·发送方", @"深色·接收方"];
        NSArray *keys = @[kBubbleSenderColorLightKey, kBubbleReceiverColorLightKey,
                          kBubbleSenderColorDarkKey, kBubbleReceiverColorDarkKey];
        NSArray *fallbacks = @[[UIColor colorWithRed:59/255.0 green:130/255.0 blue:246/255.0 alpha:1],
                               [UIColor colorWithRed:243/255.0 green:244/255.0 blue:246/255.0 alpha:1],
                               [UIColor colorWithRed:96/255.0 green:165/255.0 blue:250/255.0 alpha:1],
                               [UIColor colorWithRed:55/255.0 green:65/255.0 blue:81/255.0 alpha:1]];
        cell.textLabel.text = titles[(NSUInteger)indexPath.row];
        UIColor *color = ICCBCcolorFromDefaults(keys[(NSUInteger)indexPath.row], fallbacks[(NSUInteger)indexPath.row]);
        cell.detailTextLabel.text = ICCBChexOfColor(color);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)enableChanged:(UISwitch *)toggle { [self saveBool:toggle.on key:kBubbleCornerEnabledKey]; }
- (void)typeChanged:(UISwitch *)toggle {
    NSArray *keys = @[kBubbleEnableTextKey, kBubbleEnableCardKey, kBubbleEnableLocationKey,
                      kBubbleEnableMergeForwardKey, kBubbleEnableTransferKey, kBubbleEnableRedPacketKey];
    [self saveBool:toggle.on key:keys[(NSUInteger)toggle.tag]];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) { [self promptRadius]; return; }
    if (indexPath.section == 3) {
        NSArray *keys = @[kBubbleSenderColorLightKey, kBubbleReceiverColorLightKey,
                          kBubbleSenderColorDarkKey, kBubbleReceiverColorDarkKey];
        NSArray *fallbacks = @[[UIColor colorWithRed:59/255.0 green:130/255.0 blue:246/255.0 alpha:1],
                               [UIColor colorWithRed:243/255.0 green:244/255.0 blue:246/255.0 alpha:1],
                               [UIColor colorWithRed:96/255.0 green:165/255.0 blue:250/255.0 alpha:1],
                               [UIColor colorWithRed:55/255.0 green:65/255.0 blue:81/255.0 alpha:1]];
        NSString *title = @[@"浅色·发送方气泡颜色", @"浅色·接收方气泡颜色",
                            @"深色·发送方气泡颜色", @"深色·接收方气泡颜色"][(NSUInteger)indexPath.row];
        [self promptColorKey:keys[(NSUInteger)indexPath.row] title:title fallback:fallbacks[(NSUInteger)indexPath.row]];
    }
}

- (void)promptRadius {
    NSUserDefaults *d = ICCBCDefaults();
    CGFloat current = [d objectForKey:kBubbleCornerRadiusKey] ? [d floatForKey:kBubbleCornerRadiusKey] : 18.0;
    __weak typeof(self) weak = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"圆角程度"
        message:@"输入 0 - 30 像素" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.text = [NSString stringWithFormat:@"%.1f", current];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        double value = alert.textFields.firstObject.text.doubleValue;
        if (!isfinite(value) || value < 0 || value > 30) { [weak invalidInput]; return; }
        [ICCBCDefaults() setFloat:(float)value forKey:kBubbleCornerRadiusKey];
        [weak commit];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptColorKey:(NSString *)key title:(NSString *)title fallback:(UIColor *)fallback {
    UIColor *current = ICCBCcolorFromDefaults(key, fallback);
    __weak typeof(self) weak = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"输入 #RRGGBB" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = ICCBChexOfColor(current);
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIColor *color = nil;
        if (!ICCBChexToColor(alert.textFields.firstObject.text, &color)) { [weak invalidInput]; return; }
        NSData *encoded = [NSKeyedArchiver archivedDataWithRootObject:color requiringSecureCoding:YES error:nil];
        if (!encoded.length) { [weak invalidInput]; return; }
        [ICCBCDefaults() setObject:encoded forKey:key];
        [weak commit];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)invalidInput {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入无效"
        message:@"请检查数值范围或 #RRGGBB 颜色格式。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
