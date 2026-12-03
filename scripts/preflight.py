#!/usr/bin/env python3
"""Read-only fail-closed source/deb gates for IconCustom; reports belong outside the source tree."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import plistlib
import re
import struct
import subprocess
import sys
import tarfile

PACKAGE = 'com.zuotian.iconcustom'
VERSION = '1.6.0'
ARCH = 'iphoneos-arm64e'
DYLIB = 'Library/MobileSubstrate/DynamicLibraries/DD的图标自定义.dylib'
FILTER = 'Library/MobileSubstrate/DynamicLibraries/DD的图标自定义.plist'
BUNDLE = 'Library/Application Support/DD的图标自定义.bundle'
FILES = ['Sources/ICCCoreRuntime.m', 'Sources/ICCExtraRuntime.m', 'Sources/ICCDyeRuntime.m',
         'Sources/ICCRuntime.m', 'Sources/ICCPreferences.m', 'Sources/ICCSettings.m',
         'Sources/ICCListCornerSettings.m', 'Sources/ICCGeneralCornerSettings.m',
         'Sources/ICCBubbleCornerSettings.m', 'Sources/ICCRegistration.m',
         'Sources/WcMax/WcMaxInfra.m', 'Sources/WcMax/Hooks/ListCornerHooks.xm',
         'Sources/WcMax/Hooks/CornerHooks.xm', 'Sources/WcMax/Hooks/BubbleStyleHooks.xm']
LAYOUT = 'layout/' + BUNDLE
PAYLOAD = {DYLIB, FILTER, BUNDLE + '/AuthorAvatar.png', BUNDLE + '/Info.plist'}
BUNDLES = ['com.tencent.xin', 'com.tencent.wx', 'com.tencent.qy.xin', 'com.tencent.mm.xin']
FILTER_VALUE = {'Filter': {'Bundles': BUNDLES}}
CONFLICTS = 'com.zuotian.customiconsize, com.zuotian.iconsizeex'
# Runtime targets: four conversation/composer surfaces plus three interface surfaces.
CORE_TARGETS = ['ContactsItemView', 'CommonMessageCellView', 'MMInputToolView',
                'SelectAttachmentView', 'NewMainFrameCell']
EXTRA_TARGETS = ['MMTabBarItemView', 'MMMenuItemView', 'MMTableViewCell']
SCALE_KEYS = ['friendScale', 'publicScale', 'toolbarScale', 'attachmentScale',
              'bottomScale', 'menuScale', 'globalScale']
BANNED = re.compile(r'tao' + r'xi|com\.tao' + r'xi|example\.com|关于' + r'我们|Si' + r'leo|(?<![A-Za-z])T' + r'G(?![A-Za-z])|(?<![A-Za-z])Q' + r'Q(?![A-Za-z])', re.I)
DIAGNOSTIC = re.compile(r'\b(?:NSLog|os_log|printf|fprintf|puts|NSLogv)\s*\(')
PRIVACY = re.compile(r'object_getClassName|keyWindow|connectedScenes|allWindows|NSURLSession|NSURLConnection|writeToFile:')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def text_check(name, data, privacy=False, runtime=False):
    text = data.decode('utf-8')
    need(not BANNED.search(text), 'forbidden content: ' + name)
    if privacy:
        # Only shipped sources are scanned for privacy APIs; the audit scripts necessarily
        # name the same tokens in their deny lists.
        need(not PRIVACY.search(text), 'forbidden privacy/api usage: ' + name)
    if runtime:
        need(not DIAGNOSTIC.search(text), 'runtime logging: ' + name)
    return text


def fields(data):
    result = {}
    for line in data.decode('utf-8').splitlines():
        need(':' in line, 'invalid control line')
        key, value = line.split(':', 1)
        need(key not in result, 'duplicate control field: ' + key)
        result[key] = value.strip()
    for key, value in {'Package': PACKAGE, 'Name': 'DD的图标自定义', 'Version': VERSION,
                       'Architecture': ARCH, 'Author': 'ZuoTian', 'Maintainer': 'ZuoTian',
                       'Depends': 'mobilesubstrate', 'Conflicts': CONFLICTS}.items():
        need(result.get(key) == value, 'control mismatch: ' + key)
    text_check('control', data)
    return result


def source(root):
    required = set(FILES + ['Sources/ICC.h', 'Sources/ICCPolicy.h',
        'Sources/WcMax/Headers/WcMaxListAppearance.h', 'Sources/WcMax/Headers/WcMaxAppearanceOwnership.h',
        'Sources/WcMax/Controllers/WcMaxPerformanceTrace.h', 'Sources/WcMax/Controllers/WcMaxAsyncNotification.h',
        'Sources/WcMax/Controllers/WcMaxGroupCore.h', 'Sources/WcMax/Hooks/WcMaxStartupRecovery.h',
        'Sources/WcMax/Hooks/WcMaxCompat.h', 'Sources/WcMax/Hooks/WcMaxScrollFix.h',
        'Sources/WcMax/Hooks/WcMaxStyleColorCache.h', 'Sources/WcMax/Controllers/WcMaxMaterialStore.h',
        'Makefile', 'control',
        'DD的图标自定义.plist', LAYOUT + '/AuthorAvatar.png', LAYOUT + '/Info.plist',
        '.github/workflows/build.yml', 'scripts/preflight.py', 'scripts/test_model.py'])
    actual = {}
    for base, dirs, names in os.walk(root):
        for name in dirs + names:
            p = Path(base) / name
            need(not p.is_symlink(), 'source symlink: ' + str(p))
            if p.is_dir():
                continue
            relative = p.relative_to(root).as_posix()
            optional = relative in {'README.md'} or re.fullmatch(r'scripts/test_[A-Za-z0-9_]+\.(?:py|c)', relative)
            need(relative in required or optional, 'unexpected source file: ' + relative)
            data = p.read_bytes()
            actual[relative] = digest(data)
            if relative.endswith('.png'):
                need(data[:8] == b'\x89PNG\r\n\x1a\n', 'invalid bundle image: ' + relative)
            elif relative.endswith('.plist'):
                text_check(relative, plistlib.dumps(plistlib.loads(data)))
            else:
                shipped = relative.startswith('Sources/') or relative == 'control'
                text_check(relative, data, shipped, relative.startswith('Sources/'))
    need(required <= actual.keys(), 'missing source files: ' + ', '.join(sorted(required - actual.keys())))
    control = fields((root / 'control').read_bytes())
    need('Installed-Size' not in control, 'source hardcodes Installed-Size')
    need(plistlib.loads((root / 'DD的图标自定义.plist').read_bytes()) == FILTER_VALUE, 'WeChat-only filter required')
    bundle = plistlib.loads((root / LAYOUT / 'Info.plist').read_bytes())
    need(bundle.get('CFBundleIdentifier') == 'com.zuotian.iconcustom.resources', 'bundle identity mismatch')
    make = (root / 'Makefile').read_text()
    checks = {'TARGET': 'iphone:clang:16.5:15.0', 'ARCHS': 'arm64 arm64e',
              'THEOS_PACKAGE_SCHEME': 'roothide', 'TWEAK_NAME': 'DD的图标自定义',
              'DD的图标自定义_FILES': ' '.join(FILES),
              'DD的图标自定义_CFLAGS': '-fobjc-arc -Wall -Wextra -Werror',
              'DD的图标自定义_FRAMEWORKS': 'UIKit Foundation QuartzCore',
              'DD的图标自定义_LIBRARIES': 'substrate'}
    for key, value in checks.items():
        matches = re.findall(r'^' + re.escape(key) + r'\s*:?=\s*(.*)$', make, re.M)
        need(matches == [value], 'Makefile mismatch: ' + key)
    core = (root / 'Sources/ICCCoreRuntime.m').read_text()
    extra = (root / 'Sources/ICCExtraRuntime.m').read_text()
    need(re.findall(r'ICC_INSTALL\("([^"]+)"', core) == CORE_TARGETS, 'core hook targets mismatch')
    need(re.findall(r'ICC_INSTALL\("([^"]+)"', extra) == EXTRA_TARGETS, 'extra hook targets mismatch')
    need('ZTIS' not in core and 'ZTIS' not in extra, 'stale predecessor prefix in runtime')
    need('"ISE.h"' not in core and '"ISE.h"' not in extra, 'stale predecessor include')
    registration = (root / 'Sources/ICCRegistration.m').read_text()
    for bundle in BUNDLES:
        need('@"' + bundle + '"' in registration, 'registration gate missing bundle: ' + bundle)
    dye = (root / 'Sources/ICCDyeRuntime.m').read_text()
    need('objc_getClass("MMThemeManager")' in dye, 'dye must target MMThemeManager')
    need('svgImageNamed:size:color:alpha:angle:ignoreNotFound:' in dye, 'dye core selector missing')
    need('ICCDyeMethodMatches' in dye, 'dye signature guard missing')
    need('ICCDyeColorForName' in dye, 'dye color resolver missing')
    need('objc_getClass("WCSVGImage")' in dye, 'dye must cover direct WCSVGImage factories')
    need('imageNamed:color:alpha:' in dye, 'dye WCSVGImage alpha selector missing')
    need('ICCDyeHookTarget' in dye, 'dye metaclass resolution missing')
    need('imageNamed:size:color:alpha:rotate:' in dye, 'dye sized-theme selector missing')
    # WcMax list-corner module (verbatim source, infrastructure shimmed in-tree).
    hooks = (root / 'Sources/WcMax/Hooks/ListCornerHooks.xm').read_text()
    need('kListCornerEnabledKey' in hooks, 'list corner switch missing')
    need('%hook UITableViewCell' in hooks, 'list corner cell hook missing')
    need('%hook MMTableViewCell' in hooks, 'list corner MM cell hook missing')
    need('%hook UITableView' in hooks, 'list corner table hook missing')
    need('%hook MMTableView' in hooks, 'list corner MM table hook missing')
    need('%hook NewMainFrameViewController' in hooks, 'list corner home hook missing')
    need('PPListSectionPath' in hooks, 'list corner section path missing')
    need('PPListRootApplyRowInternal' in hooks, 'list corner row application missing')
    need('WcMaxInvalidateNativeListAppearance' in hooks, 'list corner refresh entry missing')
    need('WcMaxRefreshNativeListCorners' in hooks, 'list corner table refresh missing')
    need('com.wechat.enhance' in hooks, 'list corner suite missing')
    appearance = (root / 'Sources/WcMax/Headers/WcMaxListAppearance.h').read_text()
    need('WcMaxConfiguredListRadius' in appearance, 'list corner radius policy missing')
    need('WcMaxListSectionCornerMask' in appearance, 'list corner corner mask missing')
    need('WcMaxListEffectiveRadius' in appearance, 'list corner effective radius missing')
    infra = (root / 'Sources/WcMax/WcMaxInfra.m').read_text()
    need('WcMaxIsForeignAppearanceClass' in infra, 'appearance ownership missing')
    need('WcMaxImageIsHostExecutable' in infra, 'host image check missing')
    need('WCStyleCachedColor' in infra, 'style color cache missing')
    settings = (root / 'Sources/ICCListCornerSettings.m').read_text()
    for key in ('kListCornerEnabled', 'kListCornerRadius', 'kListCornerMargin', 'kListBorderEnabled',
                'kInfoBorderEnabled', 'kListBorderWidth', 'kListBorderColorLight', 'kListBorderColorDark',
                'kListBackgroundColorLight', 'kListBackgroundColorDark', 'kInfoBackgroundEnabled',
                'kInfoBackgroundColorLight', 'kInfoBackgroundColorDark'):
        need('@"' + key + '"' in settings, 'missing list corner setting key: ' + key)
    # General + bubble corners (WcMax verbatim hooks, infrastructure shimmed in-tree).
    corner = (root / 'Sources/WcMax/Hooks/CornerHooks.xm').read_text()
    need('%hook MMHeadImageView' in corner, 'avatar corner hook missing')
    need('%hook WCSearchBar' in corner, 'search corner hook missing')
    need('kAvatarCornerEnabled' in corner and 'kSearchCornerRadius' in corner, 'general corner keys missing')
    for cls in ('MenuButton', 'MMAssetView', 'WCImageView', 'MMEmoticonView', 'MMInputToolView',
                'MMNewMsgContentNavBar', 'MMMsgContentNavBar', 'MMGrowTextView', 'MMTransparentButton'):
        need('%hook ' + cls in corner, 'general corner missing hook target: ' + cls)
    need('WcMaxIsForeignAppearanceView' in corner, 'general corner ownership guard missing')
    bubble = (root / 'Sources/WcMax/Hooks/BubbleStyleHooks.xm').read_text()
    need('%hook CommonMessageCellView' in bubble, 'bubble corner cell hook missing')
    need('kBubbleCornerEnabled' in bubble and 'kBubbleCornerRadius' in bubble, 'bubble corner keys missing')
    need('WcMaxThemeMaterialDidChangeNotification' in bubble, 'bubble color refresh notification missing')
    gen_ui = (root / 'Sources/ICCGeneralCornerSettings.m').read_text()
    need('ICCGeneralCornerController' in gen_ui, 'general corner settings controller missing')
    for key in ('kAvatarCornerEnabled', 'kSearchCornerRadius', 'kInputToolCornerRadius', 'kChatNavBarCornerRadius'):
        need('@"' + key + '"' in gen_ui, 'general corner setting key missing: ' + key)
    bub_ui = (root / 'Sources/ICCBubbleCornerSettings.m').read_text()
    need('ICCBubbleCornerController' in bub_ui, 'bubble corner settings controller missing')
    for key in ('kBubbleCornerEnabled', 'kBubbleSenderColorLight', 'kBubbleEnableText', 'kBubbleEnableRedPacket'):
        need('@"' + key + '"' in bub_ui, 'bubble corner setting key missing: ' + key)
    prefs = (root / 'Sources/ICCPreferences.m').read_text()
    for dk in ('dyeEnabled', 'dyeMode', 'dyeRandomColors', 'dyeSpecificColors', 'dyeMap', 'dyeWhitelist'):
        need('@"' + dk + '"' in prefs, 'missing dye preference default: ' + dk)
    for key in SCALE_KEYS:
        need('@"' + key + '": @100' in prefs, 'missing preference default: ' + key)
    need('@"enabled": @NO' in prefs, 'missing master switch default')
    # Import mapping from the two predecessor packages must stay explicit.
    for legacy in (('com.zuotian.customiconsize', 'friendScale'),
                   ('com.zuotian.iconsizeex', 'bottomPercent')):
        need(legacy[0] in prefs and legacy[1] in prefs, 'missing legacy import: ' + legacy[1])
    return {'source': str(root), 'files_sha256': actual, 'compiled_sources': FILES,
            'core_targets': CORE_TARGETS, 'extra_targets': EXTRA_TARGETS,
            'dye_target': 'MMThemeManager', 'scale_keys': SCALE_KEYS, 'source_audit': 'PASS'}


def tar_members(blob, expected):
    output, seen = {}, set()
    ancestors = {'.'}
    for path in expected:
        ancestors.update(str(p) for p in PurePosixPath(path).parents)
    with tarfile.open(fileobj=io.BytesIO(blob), mode='r:') as archive:
        for member in archive:
            raw = member.name
            name = raw[2:] if raw.startswith('./') else raw
            name = name.rstrip('/') or '.'
            need(not raw.startswith('/') and '..' not in PurePosixPath(raw).parts, 'unsafe tar path: ' + raw)
            need(name not in seen, 'duplicate tar member: ' + name)
            seen.add(name)
            need(member.uid == member.gid == 0, 'non-root archive ownership: ' + name)
            need(not member.mode & 0o7022, 'unsafe archive mode: ' + name)
            if member.isdir():
                need(name in ancestors, 'unexpected package directory: ' + name)
                continue
            need(member.isfile() and name in expected, 'unexpected package member: ' + name)
            output[name] = archive.extractfile(member).read()
    need(set(output) == expected, 'package file set mismatch: ' + str(set(output) ^ expected))
    return output


def macho(data):
    need(len(data) > 8, 'empty Mach-O')
    magic, count = struct.unpack_from('>II', data)
    need(magic in (0xcafebabe, 0xcafebabf) and count == 2, 'require universal arm64 + arm64e dylib')
    archs = []
    for index in range(count):
        if magic == 0xcafebabe:
            cpu, sub, offset, size, _ = struct.unpack_from('>IIIII', data, 8 + 20 * index)
        else:
            cpu, sub, offset, size, _, _ = struct.unpack_from('>IIQQII', data, 8 + 32 * index)
        need(offset + size <= len(data) and size >= 32, 'invalid Mach-O slice bounds')
        header = struct.unpack_from('<IIIIIIII', data, offset)
        need(header[0] == 0xfeedfacf and header[1] == cpu and header[2] == sub and header[3] == 6, 'not a matching 64-bit dylib slice')
        need(cpu == 0x0100000c and sub & 0xffffff in (0, 2), 'unexpected CPU subtype')
        archs.append('arm64e' if sub & 0xffffff == 2 else 'arm64')
    need(set(archs) == {'arm64', 'arm64e'}, 'missing expected Mach-O slice')
    return archs


def deb(path, source_root):
    source_report = source(source_root)
    data = path.read_bytes()
    need(data.startswith(b'!<arch>\n'), 'invalid deb archive')
    pos, members = 8, []
    while pos < len(data):
        header = data[pos:pos + 60]
        need(len(header) == 60 and header[58:] == b'`\n', 'invalid ar header')
        name = header[:16].decode('ascii').strip().rstrip('/')
        size = int(header[48:58])
        need(pos + 60 + size <= len(data), 'truncated ar member')
        members.append(name)
        if name == 'debian-binary':
            need(data[pos + 60:pos + 60 + size] == b'2.0\n', 'unsupported deb format')
        pos += 60 + size + size % 2
    need(len(members) == 3 and members[0] == 'debian-binary' and
         re.fullmatch(r'control\.tar\.(gz|xz|zst|bz2|lzma)', members[1]) and
         re.fullmatch(r'data\.tar\.(gz|xz|zst|bz2|lzma)', members[2]), 'unexpected ar members')
    need(path.name == PACKAGE + '_' + VERSION + '_' + ARCH + '.deb', 'unexpected deb filename')
    def unpack(flag):
        return subprocess.check_output(['dpkg-deb', flag, str(path)])
    control_blob = unpack('--ctrl-tarfile')
    with tarfile.open(fileobj=io.BytesIO(control_blob), mode='r:') as archive:
        control_files = {m.name.removeprefix('./') for m in archive if m.isfile()}
    need(control_files <= {'control', 'md5sums'} and 'control' in control_files, 'control scripts or unexpected metadata')
    control = tar_members(control_blob, control_files)
    fields(control['control'])
    payload = tar_members(unpack('--fsys-tarfile'), PAYLOAD)
    need(plistlib.loads(payload[FILTER]) == FILTER_VALUE, 'package injection filter mismatch')
    need(plistlib.loads(payload[BUNDLE + '/Info.plist']).get('CFBundleIdentifier')
         == 'com.zuotian.iconcustom.resources', 'packaged bundle identity mismatch')
    need(payload[BUNDLE + '/AuthorAvatar.png'][:8] == b'\x89PNG\r\n\x1a\n', 'packaged avatar is not a PNG')
    archs = macho(payload[DYLIB])
    return {'deb': path.name, 'sha256': digest(data), 'package': PACKAGE,
            'version': VERSION, 'architecture': ARCH, 'mach_o_archs': archs,
            'payload_sha256': {k: digest(v) for k, v in payload.items()},
            'source_files_sha256': source_report['files_sha256'],
            'core_targets': CORE_TARGETS, 'extra_targets': EXTRA_TARGETS,
            'package_audit': 'PASS'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--deb', type=Path)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    root = args.source.resolve()
    if args.output:
        need(not args.output.resolve().is_relative_to(root), 'report must be outside source tree')
    result = deb(args.deb.resolve(), root) if args.deb else source(root)
    text = json.dumps(result, ensure_ascii=False, indent=2, sort_keys=True) + '\n'
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(text)
    print(text, end='')


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, KeyError, struct.error, subprocess.CalledProcessError) as error:
        print('PREFLIGHT FAILED: ' + str(error), file=sys.stderr)
        sys.exit(1)
