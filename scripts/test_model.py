#!/usr/bin/env python3
"""Offline source/model checks: not UIKit, Core Animation, CFPreferences or device execution."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
CORE = (ROOT / 'Sources/ICCCoreRuntime.m').read_text()
EXTRA = (ROOT / 'Sources/ICCExtraRuntime.m').read_text()
DYE = (ROOT / 'Sources/ICCDyeRuntime.m').read_text()
HOOKS = (ROOT / 'Sources/WcMax/Hooks/ListCornerHooks.xm').read_text()
INFRA = (ROOT / 'Sources/WcMax/WcMaxInfra.m').read_text()
LISTS = (ROOT / 'Sources/ICCListCornerSettings.m').read_text()
CORNER = (ROOT / 'Sources/WcMax/Hooks/CornerHooks.xm').read_text()
BUBBLE = (ROOT / 'Sources/WcMax/Hooks/BubbleStyleHooks.xm').read_text()
GENUI = (ROOT / 'Sources/ICCGeneralCornerSettings.m').read_text()
BUBUI = (ROOT / 'Sources/ICCBubbleCornerSettings.m').read_text()
MAKE = (ROOT / 'Makefile').read_text()
RUNTIME = (ROOT / 'Sources/ICCRuntime.m').read_text()
PREFS = (ROOT / 'Sources/ICCPreferences.m').read_text()
SETTINGS = (ROOT / 'Sources/ICCSettings.m').read_text()
REGISTRATION = (ROOT / 'Sources/ICCRegistration.m').read_text()
CONTROL = (ROOT / 'control').read_text()
SCALE_KEYS = ['friendScale', 'publicScale', 'toolbarScale', 'attachmentScale',
              'bottomScale', 'menuScale', 'globalScale']


def clamp(value, maximum=150.0):
    return round(max(50.0, min(maximum, value)))


def maximum_for(key):
    return 125.0 if key in ('friendScale', 'publicScale') else 150.0


class Model(unittest.TestCase):
    def test_preference_defaults_and_keys(self):
        for key in SCALE_KEYS:
            self.assertIn('@"' + key + '": @100', PREFS)
        self.assertIn('@"enabled": @NO', PREFS)
        self.assertIn('ICCNameRulesKey: @{}', PREFS)
        self.assertIn('NSString *ICCNormalizeIconName', PREFS)
        self.assertIn('NSInteger ICCNameRulePercent', PREFS)
        self.assertNotIn('listMode', PREFS)
        self.assertIn('addCharactersInString:@"_-"', PREFS)
        # dye defaults
        self.assertIn('ICCDyeEnabledKey: @NO', PREFS)
        self.assertIn('ICCDyeModeKey: @0', PREFS)
        self.assertIn('NSString *ICCDyeNormalizeHex', PREFS)
        self.assertIn('BOOL ICCDyeIsValidHex', PREFS)

    def test_sanitize_range_and_caps(self):
        for raw, expected in ((30, 50), (49, 50), (100, 100), (120, 120), (126, 125), (999, 125)):
            self.assertEqual(clamp(raw, maximum_for('friendScale')), expected)
        for raw, expected in ((30, 50), (100, 100), (130, 130), (151, 150), (999, 150)):
            self.assertEqual(clamp(raw, maximum_for('bottomScale')), expected)

    def test_seven_targets_in_two_modules(self):
        core = re.findall(r'ICC_INSTALL\("([^"]+)"', CORE)
        extra = re.findall(r'ICC_INSTALL\("([^"]+)"', EXTRA)
        self.assertEqual(core, ['ContactsItemView', 'CommonMessageCellView', 'MMInputToolView',
                                'SelectAttachmentView', 'NewMainFrameCell'])
        self.assertEqual(extra, ['MMTabBarItemView', 'MMMenuItemView', 'MMTableViewCell'])
        self.assertEqual(len(set(core) | set(extra)), 8)

    def test_source_files_compiled(self):
        make = (ROOT / 'Makefile').read_text()
        line = re.search(r'^DD的图标自定义_FILES\s*=\s*(.*)$', make, re.M).group(1)
        self.assertEqual(sorted(line.split()), sorted([
            'Sources/ICCCoreRuntime.m', 'Sources/ICCExtraRuntime.m', 'Sources/ICCDyeRuntime.m',
            'Sources/WcMax/WcMaxInfra.m', 'Sources/WcMax/Hooks/ListCornerHooks.xm',
            'Sources/ICCRuntime.m', 'Sources/ICCPreferences.m', 'Sources/ICCSettings.m',
            'Sources/ICCListCornerSettings.m', 'Sources/ICCGeneralCornerSettings.m',
            'Sources/ICCBubbleCornerSettings.m', 'Sources/ICCRegistration.m',
            'Sources/WcMax/Hooks/CornerHooks.xm', 'Sources/WcMax/Hooks/BubbleStyleHooks.xm']))

    def test_scale_mapping_per_target(self):
        for key in ('friendScale', 'publicScale', 'toolbarScale', 'attachmentScale'):
            self.assertIn('c.' + key, CORE)
        for key in ('bottomScale', 'menuScale', 'globalScale'):
            self.assertIn('config.' + key, EXTRA)
        for key in SCALE_KEYS:
            self.assertIn('[values[@"' + key + '"] doubleValue] / 100.0', PREFS)

    def test_additive_presentation_only(self):
        for text in (CORE, EXTRA):
            self.assertRegex(text, r'\.additive = YES')
            self.assertRegex(text, r'\.cumulative = NO')
            self.assertIn('kCAFillModeBoth', text)
            self.assertNotRegex(text, r'removeAllAnimations')
            for forbidden in (r'\.bounds\s*=', r'\.frame\s*=', r'\.transform\s*=',
                              r'setImage:', r'setFrame:'):
                self.assertNotRegex(text, forbidden)
        self.assertNotEqual(re.search(r'ICCAnimationKey = @"([^"]+)"', CORE).group(1),
                            re.search(r'ICCAnimationKey = @"([^"]+)"', EXTRA).group(1))

    def test_fail_closed_guards(self):
        for text in (CORE, EXTRA):
            self.assertRegex(text, r"ICCABI\(\w+, 'v', 2\)")
            for marker in ('if (![NSThread isMainThread])', 'if (ICCBusy)',
                           'if (!owner.window)', 'NSHashTable weakObjectsHashTable'):
                self.assertIn(marker, text)
        self.assertIn('if (++count > 1)', EXTRA)
        self.assertIn('if (!imageView.image) continue', EXTRA)
        self.assertIn('ICCVisibleInOwner(view, owner)', EXTRA)
        self.assertIn('ICCInstallNameCapture', EXTRA)
        self.assertIn('ICCAssociateIconName', EXTRA)
        self.assertIn('ICCAssociateIconName(image, name)', DYE)
        self.assertIn('MSHookMessageEx(target, sel, hook, old)', EXTRA)
        self.assertIn('objc_getAssociatedObject(image, &ICCImageNameKey)', EXTRA)
        self.assertNotIn('imageAsset.assetName', EXTRA)
        self.assertIn('ICCPanelVisible(', CORE)
        self.assertIn('if (!((UIImageView *)image).image)', CORE)

    def test_no_privacy_or_network(self):
        combined = CORE + EXTRA + RUNTIME + PREFS + SETTINGS + REGISTRATION
        for forbidden in ('NSLog', 'os_log', 'NSURLSession', 'NSURLConnection',
                          'object_getClassName', 'keyWindow', 'connectedScenes',
                          'allWindows', 'NSUserDefaults'):
            self.assertNotIn(forbidden, combined)
        # The only allowed reflection is the plugin's own controller class name.
        self.assertEqual(REGISTRATION.count('NSStringFromClass'), 1)
        self.assertIn('NSStringFromClass(ICCSettingsController.class)', REGISTRATION)
        for forbidden in ('objc_getClassList', 'class_getName', 'method_exchangeImplementations'):
            self.assertNotIn(forbidden, combined)

    def test_ui_has_seven_sliders_and_master(self):
        self.assertIn('return 8;', SETTINGS)
        self.assertIn('@[@"friendScale", @"publicScale", @"toolbarScale", @"attachmentScale"]', SETTINGS)
        self.assertIn('@[@"bottomScale", @"menuScale", @"globalScale"]', SETTINGS)
        for title in ('好友头像', '公众号头像', '聊天输入栏图标', '＋面板功能图标',
                      '底栏 4 个图标', '长按菜单图标', '其他界面图标（全局）'):
            self.assertIn('@"' + title + '"', SETTINGS)
        self.assertEqual(SETTINGS.count('addTarget:self action:@selector(scaleChanged:)'), 1)
        self.assertIn('@selector(enabledChanged:)', SETTINGS)
        self.assertIn('@"DD的图标自定义"', SETTINGS)
        self.assertIn('@"图标白名单"', SETTINGS)
        self.assertNotIn('黑名单', SETTINGS)
        self.assertIn('ICCSavePreference(ICCNameRulesKey', SETTINGS)
        self.assertIn('ICCNormalizeIconName(alert.textFields[0].text)', SETTINGS)
        # Red-lined copy must be gone.
        for removed in ('ZuoTian · 1.3.0', '查看适配信息'):
            self.assertNotIn(removed, SETTINGS)

    def test_single_registration_entry(self):
        self.assertIn('@"DD的图标自定义", @"1.6.0", controllerName', REGISTRATION)
        self.assertEqual(REGISTRATION.count('registerControllerWithTitle:version:controller:'), 1)

    def test_dye_runtime_fail_closed(self):
        self.assertIn('objc_getClass("MMThemeManager")', DYE)
        for selector in ('svgImageNamed:color:', 'svgImageNamed:color:ignoreNotFound:',
                         'svgImageNamed:size:color:',
                         'svgImageNamed:size:color:alpha:angle:ignoreNotFound:'):
            self.assertIn(selector, DYE)
        self.assertIn('ICCDyeMethodMatches', DYE)
        self.assertIn('method_getNumberOfArguments', DYE)
        self.assertIn('MSHookMessageEx', DYE)
        self.assertIn('ICCDyeStableBucket' if False else 'ICCStableBucket', DYE)
        self.assertIn('ICCDyeColorForName', DYE)
        self.assertIn('ICCDyeResetColorCache', DYE)
        self.assertIn('objc_getClass("WCSVGImage")', DYE)
        self.assertIn('imageNamed:color:alpha:', DYE)
        self.assertIn('ICCDyeHookTarget', DYE)
        self.assertIn('imageNamed:size:color:alpha:rotate:', DYE)
        self.assertIn('Sources/WcMax/Hooks/ListCornerHooks.xm', MAKE)
        self.assertIn('Sources/WcMax/WcMaxInfra.m', MAKE)
        self.assertIn('@"列表圆角"', SETTINGS)
        self.assertIn('ICCListCornerController', SETTINGS)
        # WcMax list-corner module is present verbatim with its hooks and refresh path.
        for token in ('%hook UITableViewCell', '%hook MMTableViewCell', '%hook UITableView',
                      '%hook MMTableView', '%hook NewMainFrameViewController',
                      'PPListSectionPath', 'PPListRootApplyRowInternal',
                      'WcMaxInvalidateNativeListAppearance', 'kListCornerEnabledKey'):
            self.assertIn(token, HOOKS)
        self.assertIn('WcMaxIsForeignAppearanceClass', INFRA)
        for key in ('kListCornerEnabled', 'kListCornerRadius', 'kListCornerMargin',
                    'kListBorderEnabled', 'kInfoBorderEnabled', 'kListBorderWidth',
                    'kListBackgroundColorLight', 'kInfoBackgroundEnabled'):
            self.assertIn('@"' + key + '"', LISTS)
        self.assertIn('WcMaxInvalidateNativeListAppearance', LISTS)
        self.assertNotIn('NSLog', DYE)

    def test_dye_ui_present(self):
        self.assertIn('@"SVG 图标染色"', SETTINGS)
        self.assertIn('@"启用 SVG 染色"', SETTINGS)
        self.assertIn('@"随机染色白名单"', SETTINGS)
        self.assertIn('@"导入随机颜色"', SETTINGS)
        self.assertIn('@"清除颜色缓存"', SETTINGS)
        self.assertIn('@"批量导入名称"', SETTINGS)
        self.assertIn('promptImportNames', SETTINGS)
        self.assertIn('[ICCDyeController new]', SETTINGS)
        self.assertIn('ICCDyeNormalizeHex', SETTINGS)

    def test_makefile_compiles_dye(self):
        make = (ROOT / 'Makefile').read_text()
        self.assertIn('Sources/ICCDyeRuntime.m', make)
        for bundle in ('com.tencent.xin', 'com.tencent.wx', 'com.tencent.qy.xin', 'com.tencent.mm.xin'):
            self.assertIn('@"' + bundle + '"', REGISTRATION)

    def test_predecessors_cannot_coexist(self):
        self.assertIn('Conflicts: com.zuotian.customiconsize, com.zuotian.iconsizeex', CONTROL)
        self.assertIn('Package: com.zuotian.iconcustom', CONTROL)
        self.assertIn('Version: 1.6.0', CONTROL)
        self.assertIn('Name: DD的图标自定义', CONTROL)

    def test_legacy_values_are_imported_once(self):
        self.assertIn('@"com.zuotian.customiconsize"', PREFS)
        self.assertIn('@"com.zuotian.iconsizeex"', PREFS)
        self.assertIn('ICCSeed(ICCLegacyExtra, @"bottomPercent", @"bottomScale")', PREFS)
        self.assertIn('ICCSeed(ICCLegacyCore, @"friendScale", @"friendScale")', PREFS)
        self.assertIn('[ICCStored(ICCDomain, ICCSeededKey) boolValue]', PREFS)
        self.assertIn('ICCStore(ICCDomain, ICCSeededKey, @YES)', PREFS)

    def test_no_predecessor_prefix_left(self):
        for text in (CORE, EXTRA, RUNTIME, PREFS, SETTINGS, REGISTRATION):
            self.assertNotIn('ZTIS', text)
            self.assertNotIn('ISERuntime', text)
            self.assertNotIn('ISEPreferences', text)

    def test_interface_corners_complete(self):
        # 通用圆角：WcMax 原样 Hook，覆盖头像/搜索/左滑/相册/朋友圈/表情/工具栏/导航栏/输入框。
        for cls in ('MMHeadImageView', 'FakeHeadImageView', 'WCSearchBar', 'MenuButton',
                    'MMAssetView', 'WCImageView', 'WCImageFullScreenViewContainer', 'WCSNSNodeVideoView',
                    'WCContentItemFinderView', 'MMEmoticonView', 'EmoticonViewWithPreview',
                    'EmoticonCustomManageView', 'MMInputToolView', 'MMNewMsgContentNavBar',
                    'MMMsgContentNavBar', 'MMGrowTextView', 'MMTransparentButton'):
            self.assertIn('%hook ' + cls, CORNER)
        self.assertIn('kAvatarCornerEnabled', CORNER)
        self.assertIn('WcMaxIsForeignAppearanceView', CORNER)
        self.assertIn('WCStyleCachedColor', CORNER)
        # 气泡圆角：颜色 + 圆角 + 消息类型开关。
        for cls in ('CommonMessageCellView', 'VoiceMessageCellView', 'VoIPBubbleMessageCellView'):
            self.assertIn('%hook ' + cls, BUBBLE)
        for key in ('kBubbleCornerEnabled', 'kBubbleCornerRadius', 'kBubbleSenderColorLight',
                    'kBubbleReceiverColorDark', 'kBubbleEnableText', 'kBubbleEnableRedPacket'):
            self.assertIn(key, BUBBLE)
        self.assertIn('WcMaxThemeMaterialDidChangeNotification', BUBBLE)
        # 设置页与 Hook 键一致。
        for key in ('kAvatarCornerEnabled', 'kSearchCornerRadius', 'kSlideMenuCornerRadius',
                    'kAlbumCornerRadius', 'kMomentsCornerRadius', 'kEmoticonCornerRadius',
                    'kInputToolCornerRadius', 'kChatNavBarCornerRadius', 'kInputBoxCornerRadius'):
            self.assertIn('@"' + key + '"', GENUI)
        for key in ('kBubbleCornerEnabled', 'kBubbleSenderColorLight', 'kBubbleReceiverColorLight',
                    'kBubbleSenderColorDark', 'kBubbleReceiverColorDark', 'kBubbleEnableText'):
            self.assertIn('@"' + key + '"', BUBUI)
        self.assertIn('ICCGeneralCornerController', SETTINGS)
        self.assertIn('ICCBubbleCornerController', SETTINGS)
        self.assertNotIn('ICCRound', RUNTIME)
        self.assertNotIn('ICCRound', SETTINGS)

    def test_policy_header_compiles_and_passes(self):
        compiler = shutil.which('cc') or shutil.which('clang') or shutil.which('gcc')
        if not compiler:
            self.skipTest('no host C compiler')
        with tempfile.TemporaryDirectory() as tmp:
            binary = str(Path(tmp) / 'test_policy')
            build = subprocess.run([compiler, '-std=c11', '-Wall', '-Wextra', '-Werror',
                                    '-o', binary, str(ROOT / 'scripts/test_policy.c'), '-lm'],
                                   capture_output=True, text=True)
            self.assertEqual(build.returncode, 0, build.stderr)
            run = subprocess.run([binary], capture_output=True, text=True)
            self.assertEqual(run.returncode, 0, run.stderr)
            self.assertIn('policy ok', run.stdout)


if __name__ == '__main__':
    unittest.main(verbosity=2)
