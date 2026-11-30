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
        self.assertIn('ICCListModeKey: @0', PREFS)
        self.assertIn('ICCNameRulesKey: @{}', PREFS)
        self.assertIn('NSString *ICCNormalizeIconName', PREFS)
        self.assertIn('NSInteger ICCListMode(void)', PREFS)
        self.assertIn('NSInteger ICCNameRulePercent', PREFS)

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

    def test_six_source_files_compiled(self):
        make = (ROOT / 'Makefile').read_text()
        line = re.search(r'^IconCustom_FILES\s*=\s*(.*)$', make, re.M).group(1)
        self.assertEqual(sorted(line.split()), sorted([
            'Sources/ICCCoreRuntime.m', 'Sources/ICCExtraRuntime.m', 'Sources/ICCRuntime.m',
            'Sources/ICCPreferences.m', 'Sources/ICCSettings.m', 'Sources/ICCRegistration.m']))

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
        self.assertIn('MSHookMessageEx(meta, named', EXTRA)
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
        self.assertIn('return 4;', SETTINGS)
        self.assertIn('@[@"friendScale", @"publicScale", @"toolbarScale", @"attachmentScale"]', SETTINGS)
        self.assertIn('@[@"bottomScale", @"menuScale", @"globalScale"]', SETTINGS)
        for title in ('好友头像', '公众号头像', '聊天输入栏图标', '＋面板功能图标',
                      '底栏 4 个图标', '长按菜单图标', '其他界面图标（全局）'):
            self.assertIn('@"' + title + '"', SETTINGS)
        self.assertEqual(SETTINGS.count('addTarget:self action:@selector(scaleChanged:)'), 1)
        self.assertIn('@selector(enabledChanged:)', SETTINGS)
        self.assertIn('@"图标自定义"', SETTINGS)
        self.assertIn('@"图标黑白名单"', SETTINGS)
        self.assertIn('ICCSavePreference(ICCListModeKey', SETTINGS)
        self.assertIn('ICCSavePreference(ICCNameRulesKey', SETTINGS)
        self.assertIn('ICCNormalizeIconName(alert.textFields[0].text)', SETTINGS)
        # Red-lined copy must be gone.
        for removed in ('ZuoTian · 1.0.0', '查看适配信息'):
            self.assertNotIn(removed, SETTINGS)

    def test_single_registration_entry(self):
        self.assertIn('@"图标自定义", @"1.0.0", controllerName', REGISTRATION)
        self.assertEqual(REGISTRATION.count('registerControllerWithTitle:version:controller:'), 1)
        for bundle in ('com.tencent.xin', 'com.tencent.wx', 'com.tencent.qy.xin', 'com.tencent.mm.xin'):
            self.assertIn('@"' + bundle + '"', REGISTRATION)

    def test_predecessors_cannot_coexist(self):
        self.assertIn('Conflicts: com.zuotian.customiconsize, com.zuotian.iconsizeex', CONTROL)
        self.assertIn('Package: com.zuotian.iconcustom', CONTROL)
        self.assertIn('Version: 1.0.0', CONTROL)
        self.assertIn('Name: 图标自定义', CONTROL)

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
