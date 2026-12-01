// 界面圆角设置页：由 ICCRoundSpecs 表驱动，键名与运行时一一对应。
#import "ICC.h"

@interface ICCRoundController ()
- (void)promptRadius:(NSString *)key title:(NSString *)title current:(NSInteger)current apply:(void (^ _Nullable)(void))done;
- (void)showBorderSettings:(NSUInteger)idx;
- (void)promptColor:(NSString *)key title:(NSString *)title;
- (void)invalidInput;
- (void)saveError;
@end

@implementation ICCRoundController
- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (NSUInteger)specCount { NSUInteger n = 0; ICCRoundSpecs(&n); return n; }
- (NSString *)sectionTitle:(NSInteger)section {
    if (section == 0) return @"总开关";
    if (section == 1) return @"全局圆角";
    return @"各界面元素";
}
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView { return 3; }
- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 1;
    if (section == 1) return 2;
    return (NSInteger)[self specCount];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self sectionTitle:section];
}
- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"关闭后所有界面圆角恢复微信默认。改动即时生效，无需重启微信。";
    if (section == 1) return @"开启“统一圆角”可一键给所有界面套用同一半径；各元素若单独开启则优先使用自己的半径。";
    return @"每个界面元素可单独开关圆角、设置半径；支持边框的元素还能设浅色/深色边框色与宽度。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *v = ICCPreferenceValues();
    if (indexPath.section == 0) {
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"master"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"master"];
        cell.textLabel.text = @"启用界面圆角";
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        UISwitch *toggle = [UISwitch new];
        toggle.on = [v[ICCRoundMasterKey] boolValue];
        toggle.accessibilityLabel = cell.textLabel.text;
        [toggle addTarget:self action:@selector(masterChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
            cell.textLabel.text = @"统一圆角（应用到全部界面）";
            cell.textLabel.numberOfLines = 0;
            cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
            UISwitch *toggle = [UISwitch new];
            toggle.on = [v[ICCRoundGlobalEnabledKey] boolValue];
            [toggle addTarget:self action:@selector(globalChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            return cell;
        }
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"globalRadius"] ?:
            [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"globalRadius"];
        cell.textLabel.text = @"统一圆角半径";
        cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ px", v[ICCRoundGlobalRadiusKey]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    NSUInteger idx = (NSUInteger)indexPath.row;
    const ICCRoundSpec *spec = ICCRoundSpecs(NULL);
    const ICCRoundSpec *s = &spec[idx];
    NSString *prefix = [NSString stringWithUTF8String:s->key];
    BOOL on = [v[ICCRoundKey(prefix, @"Enabled")] boolValue];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"elem"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"elem"];
    cell.textLabel.text = [NSString stringWithUTF8String:s->label];
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    NSInteger radius = [v[ICCRoundKey(prefix, @"Radius")] integerValue];
    BOOL border = [v[ICCRoundKey(prefix, @"BorderEnabled")] boolValue];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld px%@", (long)radius, border ? @" · 有边框" : @""];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    UISwitch *toggle = [UISwitch new];
    toggle.on = on;
    toggle.tag = (NSInteger)idx;
    toggle.accessibilityLabel = cell.textLabel.text;
    [toggle addTarget:self action:@selector(elementChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (void)masterChanged:(UISwitch *)toggle {
    if (!ICCSavePreference(ICCRoundMasterKey, @(toggle.on))) [self saveError];
}
- (void)globalChanged:(UISwitch *)toggle {
    if (!ICCSavePreference(ICCRoundGlobalEnabledKey, @(toggle.on))) [self saveError];
}
- (void)elementChanged:(UISwitch *)toggle {
    const ICCRoundSpec *spec = ICCRoundSpecs(NULL);
    NSString *prefix = [NSString stringWithUTF8String:spec[(NSUInteger)toggle.tag].key];
    if (!ICCSavePreference(ICCRoundKey(prefix, @"Enabled"), @(toggle.on))) [self saveError];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == 1) {
        [self promptRadius:ICCRoundGlobalRadiusKey title:@"统一圆角半径" current:
         [ICCPreferenceValues()[ICCRoundGlobalRadiusKey] integerValue] apply:nil];
        return;
    }
    if (indexPath.section != 2) return;
    NSUInteger idx = (NSUInteger)indexPath.row;
    const ICCRoundSpec *spec = ICCRoundSpecs(NULL);
    const ICCRoundSpec *s = &spec[idx];
    NSString *prefix = [NSString stringWithUTF8String:s->key];
    NSString *label = [NSString stringWithUTF8String:s->label];
    __weak typeof(self) weak = self;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:label message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"设置圆角半径" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weak promptRadius:ICCRoundKey(prefix, @"Radius") title:label current:
         [ICCPreferenceValues()[ICCRoundKey(prefix, @"Radius")] integerValue] apply:nil];
    }]];
    if (s->hasBorder) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"边框设置" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [weak showBorderSettings:idx];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptRadius:(NSString *)key title:(NSString *)title current:(NSInteger)current apply:(void (^ _Nullable)(void))done {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"输入圆角半径（0–60 像素），0 表示使用默认/全局值" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%ld", (long)current];
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = alert.textFields.firstObject.text ?: @"";
        NSInteger value = text.integerValue;
        if (text.length == 0 || value < 0 || value > 60) { [weak invalidInput]; return; }
        if (!ICCSavePreference(key, @(value))) { [weak saveError]; return; }
        if (done) done();
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showBorderSettings:(NSUInteger)idx {
    const ICCRoundSpec *spec = ICCRoundSpecs(NULL);
    NSString *prefix = [NSString stringWithUTF8String:spec[idx].key];
    NSString *label = [NSString stringWithUTF8String:spec[idx].label];
    NSDictionary *v = ICCPreferenceValues();
    BOOL on = [v[ICCRoundKey(prefix, @"BorderEnabled")] boolValue];
    NSInteger width = [v[ICCRoundKey(prefix, @"BorderSize")] integerValue];
    NSString *light = v[ICCRoundKey(prefix, @"ColorLight")] ?: @"";
    NSString *dark = v[ICCRoundKey(prefix, @"ColorDark")] ?: @"";
    NSString *msg = [NSString stringWithFormat:@"%@ 边框\n启用：%@\n宽度：%ld px\n浅色：%@\n深色：%@",
        label, on ? @"开" : @"关", (long)width, light.length ? light : @"未设置", dark.length ? dark : @"未设置"];
    __weak typeof(self) weak = self;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"边框设置" message:msg preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:(on ? @"关闭边框" : @"开启边框") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        if (!ICCSavePreference(ICCRoundKey(prefix, @"BorderEnabled"), @(!on))) [weak saveError];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"边框宽度" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weak promptRadius:ICCRoundKey(prefix, @"BorderSize") title:@"边框宽度" current:width apply:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"浅色模式颜色" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weak promptColor:ICCRoundKey(prefix, @"ColorLight") title:@"浅色边框颜色 #RRGGBB"];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"深色模式颜色" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weak promptColor:ICCRoundKey(prefix, @"ColorDark") title:@"深色边框颜色 #RRGGBB"];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.tableView;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptColor:(NSString *)key title:(NSString *)title {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
        message:@"支持 #RGB / #RRGGBB / #RRGGBBAA，留空清除" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = ICCPreferenceValues()[key] ?: @"";
        field.placeholder = @"#FF9500";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak typeof(self) weak = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length == 0) {
            if (!ICCSavePreference(key, @"")) [weak saveError];
            return;
        }
        NSString *hex = ICCDyeNormalizeHex(text);
        if (!hex) { [weak invalidInput]; return; }
        if (!ICCSavePreference(key, hex)) [weak saveError];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)invalidInput {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入无效"
        message:@"请输入合法数值或颜色（#RGB / #RRGGBB / #RRGGBBAA）。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)saveError {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置未保存"
        message:@"偏好写入未成功，请稍后重试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
