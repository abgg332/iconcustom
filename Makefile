TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = roothide
INSTALL_TARGET_PROCESSES = WeChat

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = DD的图标自定义
DD的图标自定义_FILES = Sources/ICCCoreRuntime.m Sources/ICCExtraRuntime.m Sources/ICCDyeRuntime.m Sources/ICCRuntime.m Sources/ICCPreferences.m Sources/ICCSettings.m Sources/ICCListCornerSettings.m Sources/ICCGeneralCornerSettings.m Sources/ICCBubbleCornerSettings.m Sources/ICCRegistration.m Sources/WcMax/WcMaxInfra.m Sources/WcMax/Hooks/ListCornerHooks.xm Sources/WcMax/Hooks/CornerHooks.xm Sources/WcMax/Hooks/BubbleStyleHooks.xm
DD的图标自定义_CFLAGS = -fobjc-arc -Wall -Wextra -Werror
DD的图标自定义_FRAMEWORKS = UIKit Foundation QuartzCore
DD的图标自定义_LIBRARIES = substrate
include $(THEOS_MAKE_PATH)/tweak.mk
