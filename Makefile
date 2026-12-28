
TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = HMOODExternal

HMOODExternal_INFO_PLIST = $(THEOS_PROJECT_DIR)/HMOODExternal/Info.plist

# SAFE DIAGNOSTICS ONLY
HMOODExternal_FILES = \
    Sources/main.m \
    Sources/AppDelegate.m \
    Sources/RootViewController.m

HMOODExternal_CFLAGS = \
    -Wno-deprecated-declarations

HMOODExternal_OBJCFLAGS = \
    $(HMOODExternal_CFLAGS) -fobjc-arc

HMOODExternal_FRAMEWORKS = \
    UIKit Foundation

include $(THEOS_MAKE_PATH)/application.mk
