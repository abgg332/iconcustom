TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = WeChat

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = IconCustom
IconCustom_FILES = Sources/ICCCoreRuntime.m Sources/ICCExtraRuntime.m Sources/ICCDyeRuntime.m Sources/ICCRuntime.m Sources/ICCPreferences.m Sources/ICCSettings.m Sources/ICCRegistration.m
IconCustom_CFLAGS = -fobjc-arc -Wall -Wextra -Werror
IconCustom_FRAMEWORKS = UIKit Foundation QuartzCore
IconCustom_LIBRARIES = substrate
include $(THEOS_MAKE_PATH)/tweak.mk
