// 通用圆角设置页：写入 WcMax 原样源码 CornerHooks.xm 读取的 com.wechat.enhance 键。
// Hook 在 layoutSubviews 读取这些值；颜色以 NSKeyedArchiver 归档 UIColor 存储，
// 与 WCStyleCachedColor 的读取方式保持一致。写入后清颜色缓存并广播材质变更通知。
#import "ICC.h"
#import <UIKit/UIKit.h>
#import "WcMax/Hooks/WcMaxStyleColorCache.h"
#import "WcMax/Controllers/WcMaxMaterialStore.h"

NSString *const ICCWcMaxSuite = @"com.wechat.enhance";

static NSString * const kAvatarCornerEnabledKey   = @"kAvatarCornerEnabled";
static NSString * const kAvatarCornerPercentKey   = @"kAvatarCornerPercent";
static NSString * const kAvatarCornerModeKey      = @"kAvatarCornerMode";
static NSString * const kAvatarChatPercentKey     = @"kAvatarCornerChatPercent";
static NSString * const kAvatarOtherPercentKey    = @"kAvatarCornerOtherPercent";
static NSString * const kAvatarBorderEnabledKey   = @"kAvatarBorderEnabled";
static NSString * const kAvatarBorderWidthKey     = @"kAvatarBorderWidth";
static NSString * const kAvatarBorderColorKey     = @"kAvatarBorderColor";

static NSString * const kSearchCornerEnabledKey   = @"kSearchCornerEnabled";
static NSString * const kSearchCornerRadiusKey    = @"kSearchCornerRadius";
static NSString * const kSearchBorderEnabledKey   = @"kSearchBorderEnabled";
static NSString * const kSearchBorderWidthKey     = @"kSearchBorderWidth";
static NSString * const kSearchBorderColorKey     = @"kSearchBorderColor";

static NSString * const kSlideCornerEnabledKey    = @"kSlideMenuCornerEnabled";
static NSString * const kSlideCornerRadiusKey     = @"kSlideMenuCornerRadius";
static NSString * const kSlideBorderEnabledKey    = @"kSlideMenuBorderEnabled";
static NSString * const kSlideBorderWidthKey      = @"kSlideMenuBorderWidth";
static NSString * const kSlideBorderColorKey      = @"kSlideMenuBorderColor";

static NSString * const kAlbumCornerEnabledKey    = @"kAlbumCornerEnabled";
static NSString * const kAlbumCornerRadiusKey     = @"kAlbumCornerRadius";
static NSString * const kAlbumBorderEnabledKey    = @"kAlbumBorderEnabled";
static NSString * const kAlbumBorderWidthKey      = @"kAlbumBorderWidth";
static NSString * const kAlbumBorderColorKey      = @"kAlbumBorderColor";

static NSString * const kMomentsCornerEnabledKey  = @"kMomentsCornerEnabled";
static NSString * const kMomentsCornerRadiusKey   = @"kMomentsCornerRadius";
static NSString * const kMomentsBorderEnabledKey  = @"kMomentsBorderEnabled";
static NSString * const kMomentsBorderWidthKey    = @"kMomentsBorderWidth";
static NSString * const kMomentsBorderColorKey    = @"kMomentsBorderColor";

static NSString * const kEmoticonCornerEnabledKey = @"kEmoticonCornerEnabled";
static NSString * const kEmoticonCornerRadiusKey  = @"kEmoticonCornerRadius";
static NSString * const kEmoticonBorderEnabledKey = @"kEmoticonBorderEnabled";
static NSString * const kEmoticonBorderWidthKey   = @"kEmoticonBorderWidth";
static NSString * const kEmoticonBorderColorKey   = @"kEmoticonBorderColor";

static NSString * const kInputToolCornerEnabledKey = @"kInputToolCornerEnabled";
static NSString * const kInputToolCornerRadiusKey  = @"kInputToolCornerRadius";
static NSString * const kInputToolBorderEnabledKey = @"kInputToolBorderEnabled";
static NSString * const kInputToolBorderWidthKey   = @"kInputToolBorderWidth";
static NSString * const kInputToolBorderColorKey   = @"kInputToolBorderColor";

static NSString * const kChatNavCornerEnabledKey  = @"kChatNavBarCornerEnabled";
static NSString * const kChatNavCornerRadiusKey   = @"kChatNavBarCornerRadius";
static NSString * const kChatNavBorderEnabledKey  = @"kChatNavBarBorderEnabled";
static NSString * const kChatNavBorderWidthKey    = @"kChatNavBarBorderWidth";
static NSString * const kChatNavBorderColorKey    = @"kChatNavBarBorderColor";

static NSString * const kInputBoxCornerEnabledKey = @"kInputBoxCornerEnabled";
static NSString * const kInputBoxCornerRadiusKey  = @"kInputBoxCornerRadius";
static NSString * const kInputBoxBorderEnabledKey = @"kInputBoxBorderEnabled";
static NSString * const kInputBoxBorderWidthKey   = @"kInputBoxBorderWidth";
static NSString * const kInputBoxBorderColorKey   = @"kInputBoxBorderColor";


// C 结构体在 ARC 下不能持有 strong 对象；以字符串常量指针存储，使用时再转换。
typedef struct {
    const char *label;
    const char *enabledKey;
    const char *radiusKey;
    NSInteger defaultRadius;
    const char *borderEnabledKey;
    const char *borderWidthKey;
    const char *borderColorKey;
} ICCGCRawSpec;

static const ICCGCRawSpec kSpecs[] = {
    { "头像",         "kAvatarCornerEnabled",   "kAvatarCornerPercent",  100, "kAvatarBorderEnabled",   "kAvatarBorderWidth",   "kAvatarBorderColor" },
    { "首页搜索框",   "kSearchCornerEnabled",   "kSearchCornerRadius",    18, "kSearchBorderEnabled",   "kSearchBorderWidth",   "kSearchBorderColor" },
    { "左滑菜单",     "kSlideMenuCornerEnabled","kSlideMenuCornerRadius",  8, "kSlideMenuBorderEnabled","kSlideMenuBorderWidth", "kSlideMenuBorderColor" },
    { "相册选择",     "kAlbumCornerEnabled",    "kAlbumCornerRadius",     20, "kAlbumBorderEnabled",    "kAlbumBorderWidth",    "kAlbumBorderColor" },
    { "朋友圈图片",   "kMomentsCornerEnabled",  "kMomentsCornerRadius",   15, "kMomentsBorderEnabled",  "kMomentsBorderWidth",  "kMomentsBorderColor" },
    { "表情包",       "kEmoticonCornerEnabled", "kEmoticonCornerRadius",  18, "kEmoticonBorderEnabled", "kEmoticonBorderWidth", "kEmoticonBorderColor" },
    { "底部输入工具栏","kInputToolCornerEnabled","kInputToolCornerRadius", 25, "kInputToolBorderEnabled","kInputToolBorderWidth", "kInputToolBorderColor" },
    { "顶部导航栏",   "kChatNavBarCornerEnabled","kChatNavBarCornerRadius",30, "kChatNavBarBorderEnabled","kChatNavBarBorderWidth","kChatNavBarBorderColor" },
    { "输入框",       "kInputBoxCornerEnabled", "kInputBoxCornerRadius",  15, "kInputBoxBorderEnabled", "kInputBoxBorderWidth", "kInputBoxBorderColor" },
};
static const NSUInteger kSpecCount = sizeof(kSpecs) / sizeof(kSpecs[0]);

typedef NS_ENUM(NSInteger, ICCGCRow) {
    ICCGCRowEnable = 0,
    ICCGCRowRadius,
    ICCGCRowAvatarMode,
    ICCGCRowChatPercent,
    ICCGCRowOtherPercent,
    ICCGCRowBorderEnable,
    ICCGCRowBorderWidth,
    ICCGCRowBorderColor,
};

static NSUserDefaults *ICCGCDefaults(void) {
    return [[NSUserDefaults alloc] initWithSuiteName:ICCWcMaxSuite];
}
static NSString *ICCGCString(const char *text) {
    return text ? [NSString stringWithUTF8String:text] : nil;
}
static NSInteger ICCGCInt(NSUserDefaults *d, NSString *key, NSInteger fallback) {
    id raw = [d objectForKey:key];
    return [raw isKindOfClass:NSNumber.class] ? [raw integerValue] : fallback;
}
static double ICCGCDouble(NSUserDefaults *d, NSString *key, double fallback) {
    id raw = [d objectForKey:key];
    return [raw isKindOfClass:NSNumber.class] ? [raw doubleValue] : fallback;
}
static UIColor *ICCGCcolorFromDefaults(NSUserDefaults *d, NSString *key) {
    NSData *data = [d objectForKey:key];
    if (![data isKindOfClass:NSData.class]) return nil;
    return [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:nil];
}
static NSString *ICCGChexOfColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return @"#FFFFFF";
    return [NSString stringWithFormat:@"#%02X%02X%02X",
            (int)round(r * 255), (int)round(g * 255), (int)round(b * 255)];
}
static BOOL ICCGChexToColor(NSString *raw, UIColor **out) {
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

@interface ICCGeneralCornerController ()
- (void)promptIntKey:(NSString *)key title:(NSString *)title min:(NSInteger)min max:(NSInteger)max current:(NSInteger)current;
- (void)promptColorKey:(NSString *)key title:(NSString *)title;
- (void)invalidInput;
@end

@implementation ICCGeneralCornerController

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"通用圆角";
}

- (NSArray<NSNumber *> *)rowsForSpec:(NSUInteger)index {
    NSUserDefaults *d = ICCGCDefaults();
    NSString *enabledKey = ICCGCString(kSpecs[index].enabledKey);
    NSMutableArray *rows = [NSMutableArray arrayWithObject:@(ICCGCRowEnable)];
    if (![d boolForKey:enabledKey]) return rows;
    [rows addObject:@(ICCGCRowRadius)];
    if (index == 0) {
        [rows addObject:@(ICCGCRowAvatarMode)];
        if (ICCGCInt(d, kAvatarCornerModeKey, 0) == 2) {
            [rows addObject:@(ICCGCRowChatPercent)];
            [rows addObject:@(ICCGCRowOtherPercent)];
        }
    }
    [rows addObject:@(ICCGCRowBorderEnable)];
    if ([d boolForKey:ICCGCString(kSpecs[index].borderEnabledKey)]) {
        [rows addObject:@(ICCGCRowBorderWidth)];
        [rows addObject:@(ICCGCRowBorderColor)];
    }
    return rows;
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return (NSInteger)kSpecCount; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self rowsForSpec:(NSUInteger)section].count;
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return ICCGCString(kSpecs[(NSUInteger)section].label);
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"头像圆角百分比范围 0–100；其余元素为圆角半径（像素），关闭后恢复微信默认。";
    return @"开启后设置半径（像素）与边框；边框颜色输入 #RRGGBB。改动即时生效。";
}

- (void)commit {
    NSUserDefaults *d = ICCGCDefaults();
    [d synchronize];
    WCStyleResetColorCache();
    [NSNotificationCenter.defaultCenter postNotificationName:WcMaxThemeMaterialDidChangeNotification object:nil];
    [self.tableView reloadData];
}
- (void)saveBool:(BOOL)value key:(NSString *)key {
    [ICCGCDefaults() setBool:value forKey:key];
    [self commit];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSUInteger specIndex = (NSUInteger)indexPath.section;
    ICCGCRow row = (ICCGCRow)[self rowsForSpec:specIndex][(NSUInteger)indexPath.row].integerValue;
    NSUserDefaults *d = ICCGCDefaults();
    const ICCGCRawSpec *spec = &kSpecs[specIndex];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (row == ICCGCRowEnable || row == ICCGCRowBorderEnable || row == ICCGCRowAvatarMode) {
        UISwitch *toggle = [UISwitch new];
        if (row == ICCGCRowEnable) {
            cell.textLabel.text = @"启用";
            toggle.on = [d boolForKey:ICCGCString(spec->enabledKey)];
            toggle.tag = (NSInteger)specIndex * 100;
            [toggle addTarget:self action:@selector(enableChanged:) forControlEvents:UIControlEventValueChanged];
        } else if (row == ICCGCRowBorderEnable) {
            cell.textLabel.text = @"边框";
            toggle.on = [d boolForKey:ICCGCString(spec->borderEnabledKey)];
            toggle.tag = (NSInteger)specIndex * 100;
            [toggle addTarget:self action:@selector(borderChanged:) forControlEvents:UIControlEventValueChanged];
        } else {
            cell.textLabel.text = @"聊天/其他头像分开设置";
            toggle.on = (ICCGCInt(d, kAvatarCornerModeKey, 0) == 2);
            [toggle addTarget:self action:@selector(avatarModeChanged:) forControlEvents:UIControlEventValueChanged];
        }
        toggle.accessibilityLabel = cell.textLabel.text;
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (row == ICCGCRowRadius) {
        cell.textLabel.text = specIndex == 0 ? @"圆角百分比" : @"圆角半径";
        NSInteger value = ICCGCInt(d, ICCGCString(spec->radiusKey), spec->defaultRadius);
        cell.detailTextLabel.text = specIndex == 0 ?
            [NSString stringWithFormat:@"%ld%%", (long)value] :
            [NSString stringWithFormat:@"%ld px", (long)value];
    } else if (row == ICCGCRowChatPercent) {
        cell.textLabel.text = @"聊天头像百分比";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%",
            (long)ICCGCInt(d, kAvatarChatPercentKey, 50)];
    } else if (row == ICCGCRowOtherPercent) {
        cell.textLabel.text = @"其他头像百分比";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%",
            (long)ICCGCInt(d, kAvatarOtherPercentKey, 50)];
    } else if (row == ICCGCRowBorderWidth) {
        cell.textLabel.text = @"边框宽度";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%.1f px",
            ICCGCDouble(d, ICCGCString(spec->borderWidthKey), 2.0)];
    } else {
        cell.textLabel.text = @"边框颜色";
        UIColor *color = ICCGCcolorFromDefaults(d, ICCGCString(spec->borderColorKey));
        cell.detailTextLabel.text = ICCGChexOfColor(color ?: [UIColor colorWithWhite:0.85 alpha:1]);
    }
    return cell;
}

- (void)enableChanged:(UISwitch *)toggle {
    NSUInteger index = (NSUInteger)toggle.tag / 100;
    [self saveBool:toggle.on key:ICCGCString(kSpecs[index].enabledKey)];
}
- (void)borderChanged:(UISwitch *)toggle {
    NSUInteger index = (NSUInteger)toggle.tag / 100;
    [self saveBool:toggle.on key:ICCGCString(kSpecs[index].borderEnabledKey)];
}
- (void)avatarModeChanged:(UISwitch *)toggle {
    [ICCGCDefaults() setInteger:(toggle.on ? 2 : 1) forKey:kAvatarCornerModeKey];
    [self commit];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSUInteger specIndex = (NSUInteger)indexPath.section;
    ICCGCRow row = (ICCGCRow)[self rowsForSpec:specIndex][(NSUInteger)indexPath.row].integerValue;
    const ICCGCRawSpec *spec = &kSpecs[specIndex];
    if (row == ICCGCRowRadius) {
        NSInteger max = (specIndex == 0) ? 100 : 50;
        [self promptIntKey:ICCGCString(spec->radiusKey) title:(specIndex == 0 ? @"头像圆角百分比" : @"圆角半径")
                       min:0 max:max current:ICCGCInt(ICCGCDefaults(), ICCGCString(spec->radiusKey), spec->defaultRadius)];
    } else if (row == ICCGCRowChatPercent) {
        [self promptIntKey:kAvatarChatPercentKey title:@"聊天头像百分比" min:0 max:100
                   current:ICCGCInt(ICCGCDefaults(), kAvatarChatPercentKey, 50)];
    } else if (row == ICCGCRowOtherPercent) {
        [self promptIntKey:kAvatarOtherPercentKey title:@"其他头像百分比" min:0 max:100
                   current:ICCGCInt(ICCGCDefaults(), kAvatarOtherPercentKey, 50)];
    } else if (row == ICCGCRowBorderWidth) {
        NSString *key = ICCGCString(spec->borderWidthKey);
        double current = ICCGCDouble(ICCGCDefaults(), key, 2.0);
        __weak typeof(self) weak = self;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"边框宽度"
            message:@"输入宽度（0.0 - 5.0 像素）" preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeDecimalPad;
            field.text = [NSString stringWithFormat:@"%.1f", current];
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            double value = alert.textFields.firstObject.text.doubleValue;
            if (!isfinite(value) || value < 0 || value > 5) { [weak invalidInput]; return; }
            [ICCGCDefaults() setDouble:value forKey:key];
            [weak commit];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
    } else if (row == ICCGCRowBorderColor) {
        [self promptColorKey:ICCGCString(spec->borderColorKey) title:@"边框颜色 #RRGGBB"];
    }
}

- (void)promptIntKey:(NSString *)key title:(NSString *)title min:(NSInteger)min max:(NSInteger)max current:(NSInteger)current {
    __weak typeof(self) weak = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:[NSString stringWithFormat:@"输入 %ld - %ld 的整数", (long)min, (long)max]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%ld", (long)current];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSInteger value = text.integerValue;
        if (!text.length || value < min || value > max) { [weak invalidInput]; return; }
        [ICCGCDefaults() setInteger:value forKey:key];
        [weak commit];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)promptColorKey:(NSString *)key title:(NSString *)title {
    NSData *data = [ICCGCDefaults() objectForKey:key];
    UIColor *current = nil;
    if ([data isKindOfClass:NSData.class])
        current = [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:nil];
    __weak typeof(self) weak = self;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"输入 #RRGGBB" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = ICCGChexOfColor(current ?: [UIColor colorWithWhite:0.85 alpha:1]);
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIColor *color = nil;
        if (!ICCGChexToColor(alert.textFields.firstObject.text, &color)) { [weak invalidInput]; return; }
        NSData *encoded = [NSKeyedArchiver archivedDataWithRootObject:color requiringSecureCoding:YES error:nil];
        if (!encoded.length) { [weak invalidInput]; return; }
        [ICCGCDefaults() setObject:encoded forKey:key];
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
