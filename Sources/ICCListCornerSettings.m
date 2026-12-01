// 列表圆角设置页：对应原工程 WcMaxListCornerSwitchViewController 的键值、
// 范围与默认值（suite com.wechat.enhance）。颜色使用 NSKeyedArchiver 归档
// UIColor（确认制写入），每次写入后清颜色缓存并刷新可见列表。
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "ICC.h"
#import "WcMax/Hooks/WcMaxStyleColorCache.h"
#import "WcMax/Controllers/WcMaxAsyncNotification.h"

__attribute__((visibility("default"))) NSString * const ICCLCSuite = @"com.wechat.enhance";
__attribute__((visibility("default"))) NSString * const ICCLCEnabledKey = @"kListCornerEnabled";
__attribute__((visibility("default"))) NSString * const ICCLCRadiusKey = @"kListCornerRadius";
__attribute__((visibility("default"))) NSString * const ICCLCMarginKey = @"kListCornerMargin";
__attribute__((visibility("default"))) NSString * const ICCLCBorderEnabledKey = @"kListBorderEnabled";
__attribute__((visibility("default"))) NSString * const ICCLCInfoBorderEnabledKey = @"kInfoBorderEnabled";
__attribute__((visibility("default"))) NSString * const ICCLCBorderWidthKey = @"kListBorderWidth";
__attribute__((visibility("default"))) NSString * const ICCLCBorderLightKey = @"kListBorderColorLight";
__attribute__((visibility("default"))) NSString * const ICCLCBorderDarkKey = @"kListBorderColorDark";
__attribute__((visibility("default"))) NSString * const ICCLCBgLightKey = @"kListBackgroundColorLight";
__attribute__((visibility("default"))) NSString * const ICCLCBgDarkKey = @"kListBackgroundColorDark";
__attribute__((visibility("default"))) NSString * const ICCLCInfoBgEnabledKey = @"kInfoBackgroundEnabled";
__attribute__((visibility("default"))) NSString * const ICCLCInfoBgLightKey = @"kInfoBackgroundColorLight";
__attribute__((visibility("default"))) NSString * const ICCLCInfoBgDarkKey = @"kInfoBackgroundColorDark";

// 被原样源码 ListCornerHooks.xm 定义；写入设置后调用以刷新可见列表。
__attribute__((visibility("default"))) void WcMaxInvalidateNativeListAppearance(void);

BOOL ICCListCornerEnabledStatus(void) {
    return [[[NSUserDefaults alloc] initWithSuiteName:ICCLCSuite] boolForKey:ICCLCEnabledKey];
}

static NSUserDefaults *ICCLCDefaults(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:ICCLCSuite];
}

static NSString *ICCLCHexOfColor(UIColor *color) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) return @"#FFFFFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X%02X", (int)round(red * 255), (int)round(green * 255),
            (int)round(blue * 255), (int)round(alpha * 255)];
}

static BOOL ICCLCParseHex(NSString *raw, CGFloat *outRed, CGFloat *outGreen, CGFloat *outBlue, CGFloat *outAlpha) {
    NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if ([text hasPrefix:@"#"]) text = [text substringFromIndex:1];
    if (text.length != 6 && text.length != 8) return NO;
    NSString *allowed = @"0123456789abcdefABCDEF";
    for (NSUInteger i = 0; i < text.length; ++i)
        if (![allowed containsString:[text substringWithRange:NSMakeRange(i, 1)]]) return NO;
    NSScanner *scanner = [NSScanner scannerWithString:text];
    unsigned int red = 0, green = 0, blue = 0, alpha = 255;
    [scanner scanHexInt:&red];
    [scanner setScanLocation:2]; [scanner scanHexInt:&green];
    [scanner setScanLocation:4]; [scanner scanHexInt:&blue];
    if (text.length == 8) { [scanner setScanLocation:6]; [scanner scanHexInt:&alpha]; }
    *outRed = red / 255.0; *outGreen = green / 255.0; *outBlue = blue / 255.0; *outAlpha = alpha / 255.0;
    return YES;
}

static UIColor *ICCLCColorForDefaults(NSUserDefaults *defaults, NSString *key, UIColor *fallback) {
    NSData *data = [defaults objectForKey:key];
    if (![data isKindOfClass:NSData.class]) return fallback;
    UIColor *color = [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:nil];
    return color ?: fallback;
}

@interface ICCListCornerController ()
@property(nonatomic, assign) BOOL enabled;
@property(nonatomic, assign) BOOL borderEnabled;
@property(nonatomic, assign) BOOL infoBorderEnabled;
@property(nonatomic, assign) BOOL infoBgEnabled;
@property(nonatomic, assign) CGFloat radius;
@property(nonatomic, assign) CGFloat margin;
@property(nonatomic, assign) CGFloat borderWidth;
@property(nonatomic, copy) NSString *borderLightHex;
@property(nonatomic, copy) NSString *borderDarkHex;
@property(nonatomic, copy) NSString *bgLightHex;
@property(nonatomic, copy) NSString *bgDarkHex;
@property(nonatomic, copy) NSString *infoBgLightHex;
@property(nonatomic, copy) NSString *infoBgDarkHex;
@end

@implementation ICCListCornerController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"列表圆角";
    NSUserDefaults *ds = ICCLCDefaults();
    self.enabled = [ds boolForKey:ICCLCEnabledKey];
    self.borderEnabled = [ds boolForKey:ICCLCBorderEnabledKey];
    self.infoBorderEnabled = [ds boolForKey:ICCLCInfoBorderEnabledKey];
    self.infoBgEnabled = [ds boolForKey:ICCLCInfoBgEnabledKey];
    id rawRadius = [ds objectForKey:ICCLCRadiusKey];
    self.radius = [rawRadius isKindOfClass:NSNumber.class] ? [rawRadius doubleValue] : 18.0;
    id rawMargin = [ds objectForKey:ICCLCMarginKey];
    self.margin = [rawMargin isKindOfClass:NSNumber.class] ? [rawMargin doubleValue] : 9.0;
    id rawWidth = [ds objectForKey:ICCLCBorderWidthKey];
    self.borderWidth = [rawWidth isKindOfClass:NSNumber.class] ? [rawWidth doubleValue] : 2.0;
    self.borderLightHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCBorderLightKey, UIColor.blackColor));
    self.borderDarkHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCBorderDarkKey, UIColor.whiteColor));
    UIColor *defaultDark = [UIColor colorWithRed:25.0 / 255.0 green:25.0 / 255.0 blue:25.0 / 255.0 alpha:1.0];
    self.bgLightHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCBgLightKey, UIColor.whiteColor));
    self.bgDarkHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCBgDarkKey, defaultDark));
    self.infoBgLightHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCInfoBgLightKey, UIColor.whiteColor));
    self.infoBgDarkHex = ICCLCHexOfColor(ICCLCColorForDefaults(ds, ICCLCInfoBgDarkKey, defaultDark));
}

- (void)refresh { [self.tableView reloadData]; }

- (void)applyChange {
    WCStyleResetColorCache();
    WcMaxInvalidateNativeListAppearance();
}

- (void)saveBool:(BOOL)value key:(NSString *)key {
    NSUserDefaults *ds = ICCLCDefaults();
    [ds setBool:value forKey:key];
    [ds synchronize];
    [self applyChange];
    [self refresh];
}

- (void)saveDouble:(double)value key:(NSString *)key {
    NSUserDefaults *ds = ICCLCDefaults();
    [ds setDouble:isfinite(value) ? value : 0 forKey:key];
    [ds synchronize];
    [self applyChange];
    [self refresh];
}

- (void)saveHex:(NSString *)hex key:(NSString *)key {
    CGFloat red, green, blue, alpha;
    if (!ICCLCParseHex(hex, &red, &green, &blue, &alpha)) return;
    UIColor *color = [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:color requiringSecureCoding:YES error:nil];
    if (!data.length) return;
    NSUserDefaults *ds = ICCLCDefaults();
    [ds setObject:data forKey:key];
    [ds synchronize];
    [self applyChange];
    [self refresh];
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 3; }

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 5;
    if (section == 1) return self.borderEnabled ? 5 : 1;
    return self.infoBgEnabled ? 3 : 1;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"列表圆角", @"边框设置", @"信息卡片"][section];
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"作用于微信首页、通讯录、更多等原生列表；参数与 WcMax 一致（半径 0–30，边距 0–30）。";
    if (section == 1) return @"边框宽度 0–10；颜色使用 #RRGGBB 或 #RRGGBBAA。";
    return @"应用于“我”页面用户信息卡片。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *reuse = [NSString stringWithFormat:@"lc%ld%ld", (long)indexPath.section, (long)indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuse];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"启用列表圆角";
            UISwitch *toggle = [UISwitch new];
            toggle.on = self.enabled;
            toggle.accessibilityLabel = cell.textLabel.text;
            [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
        } else if (indexPath.row == 1) {
            cell.textLabel.text = @"圆角半径";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%.1f", self.radius];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"圆角边距";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%.1f", self.margin];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"浅色背景颜色";
            cell.detailTextLabel.text = self.bgLightHex;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"深色背景颜色";
            cell.detailTextLabel.text = self.bgDarkHex;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"圆角边框";
            UISwitch *toggle = [UISwitch new];
            toggle.on = self.borderEnabled;
            toggle.accessibilityLabel = cell.textLabel.text;
            [toggle addTarget:self action:@selector(borderEnabledChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }
        if (indexPath.row == 1) {
            cell.textLabel.text = @"卡片边框";
            UISwitch *toggle = [UISwitch new];
            toggle.on = self.infoBorderEnabled;
            toggle.accessibilityLabel = cell.textLabel.text;
            [toggle addTarget:self action:@selector(infoBorderEnabledChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
        } else if (indexPath.row == 2) {
            cell.textLabel.text = @"边框宽度";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%.1f", self.borderWidth];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else if (indexPath.row == 3) {
            cell.textLabel.text = @"浅色模式边框色";
            cell.detailTextLabel.text = self.borderLightHex;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"深色模式边框色";
            cell.detailTextLabel.text = self.borderDarkHex;
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        }
        return cell;
    }
    if (indexPath.row == 0) {
        cell.textLabel.text = @"信息卡片颜色";
        UISwitch *toggle = [UISwitch new];
        toggle.on = self.infoBgEnabled;
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(infoBgEnabledChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    cell.textLabel.text = indexPath.row == 1 ? @"浅色背景颜色" : @"深色背景颜色";
    cell.detailTextLabel.text = indexPath.row == 1 ? self.infoBgLightHex : self.infoBgDarkHex;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)enabledChanged:(UISwitch *)toggle { self.enabled = toggle.on; [self saveBool:toggle.on key:ICCLCEnabledKey]; }
- (void)borderEnabledChanged:(UISwitch *)toggle { self.borderEnabled = toggle.on; [self saveBool:toggle.on key:ICCLCBorderEnabledKey]; }
- (void)infoBorderEnabledChanged:(UISwitch *)toggle { self.infoBorderEnabled = toggle.on; [self saveBool:toggle.on key:ICCLCInfoBorderEnabledKey]; }
- (void)infoBgEnabledChanged:(UISwitch *)toggle { self.infoBgEnabled = toggle.on; [self saveBool:toggle.on key:ICCLCInfoBgEnabledKey]; }

- (void)promptNumberTitle:(NSString *)title message:(NSString *)message placeholder:(NSString *)placeholder
                 minValue:(double)minimum maxValue:(double)maximum current:(double)current
                     done:(void (^)(double))done {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.placeholder = placeholder;
        field.text = [NSString stringWithFormat:@"%.1f", current];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        double value = alert.textFields.firstObject.text.doubleValue;
        if (!isfinite(value)) value = minimum;
        if (value < minimum) value = minimum;
        if (value > maximum) value = maximum;
        done(value);
        [weakSelf refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptHexTitle:(NSString *)title current:(NSString *)current done:(void (^)(NSString *))done {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"输入 #RRGGBB 或 #RRGGBBAA" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current ?: @"";
        field.placeholder = @"#FFFFFF";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        done(alert.textFields.firstObject.text ?: @"");
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == 1) {
            [self promptNumberTitle:@"设置圆角半径" message:@"请输入圆角半径（0.0 - 30.0）"
                        placeholder:@"例如：18.0" minValue:0.0 maxValue:30.0 current:self.radius
                            done:^(double value) { self.radius = value; [self saveDouble:value key:ICCLCRadiusKey]; }];
        } else if (indexPath.row == 2) {
            [self promptNumberTitle:@"设置圆角边距" message:@"请输入圆角边距（0.0 - 30.0）"
                        placeholder:@"例如：9.0" minValue:0.0 maxValue:30.0 current:self.margin
                            done:^(double value) { self.margin = value; [self saveDouble:value key:ICCLCMarginKey]; }];
        } else if (indexPath.row == 3) {
            [self promptHexTitle:@"浅色背景颜色" current:self.bgLightHex
                            done:^(NSString *hex) { self.bgLightHex = hex; [self saveHex:hex key:ICCLCBgLightKey]; }];
        } else if (indexPath.row == 4) {
            [self promptHexTitle:@"深色背景颜色" current:self.bgDarkHex
                            done:^(NSString *hex) { self.bgDarkHex = hex; [self saveHex:hex key:ICCLCBgDarkKey]; }];
        }
        return;
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 2) {
            [self promptNumberTitle:@"设置边框宽度" message:@"请输入边框宽度（0.0 - 10.0）"
                        placeholder:@"例如：2.0" minValue:0.0 maxValue:10.0 current:self.borderWidth
                            done:^(double value) { self.borderWidth = value; [self saveDouble:value key:ICCLCBorderWidthKey]; }];
        } else if (indexPath.row == 3) {
            [self promptHexTitle:@"浅色模式边框色" current:self.borderLightHex
                            done:^(NSString *hex) { self.borderLightHex = hex; [self saveHex:hex key:ICCLCBorderLightKey]; }];
        } else if (indexPath.row == 4) {
            [self promptHexTitle:@"深色模式边框色" current:self.borderDarkHex
                            done:^(NSString *hex) { self.borderDarkHex = hex; [self saveHex:hex key:ICCLCBorderDarkKey]; }];
        }
        return;
    }
    if (indexPath.row == 1) {
        [self promptHexTitle:@"浅色背景颜色" current:self.infoBgLightHex
                        done:^(NSString *hex) { self.infoBgLightHex = hex; [self saveHex:hex key:ICCLCInfoBgLightKey]; }];
    } else if (indexPath.row == 2) {
        [self promptHexTitle:@"深色背景颜色" current:self.infoBgDarkHex
                        done:^(NSString *hex) { self.infoBgDarkHex = hex; [self saveHex:hex key:ICCLCInfoBgDarkKey]; }];
    }
}

@end
