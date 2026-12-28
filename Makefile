TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = HMOODExternal
SYSROOT := $(shell xcrun --sdk iphoneos --show-sdk-path)

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = HMOODExternal
HMOODExternal_INFO_PLIST = $(THEOS_PROJECT_DIR)/HMOODExternal/Info.plist

HMOODExternal_FILES = \
    Sources/main.m \
    Sources/AppDelegate.m \
    Sources/RootViewController.m \
    Sources/MenuController.mm \
    Sources/KExt.m \
    Sources/UE4Ext.mm \
    Sources/term_bridge.m \
    Sources/terminus_bridge.m

# --- ImGui (+ Metal backend) ---
HMOODExternal_FILES += \
    Sources/ImGui/imgui.cpp \
    Sources/ImGui/imgui_draw.cpp \
    Sources/ImGui/imgui_tables.cpp \
    Sources/ImGui/imgui_widgets.cpp \
    Sources/ImGui/imgui_impl_metal.mm

# --- Terminus (iOS 27.0-27.2.1 ANE kernel r/w) ---
TERMINUS_OBJC = \
    Sources/terminus/krw/krw.m \
    Sources/terminus/krw/krw_api.m \
    Sources/terminus/krw/transport.m \
    Sources/terminus/krw/hwx_layout.m \
    Sources/terminus/krw/target_profile.m \
    Sources/terminus/krw/libkrw_conformance.m \
    Sources/terminus/krw/sandbox_token.m \
    Sources/terminus/third_party/libgrabkernel2/src/appledb.m \
    Sources/terminus/third_party/libgrabkernel2/src/grabkernel.m \
    Sources/terminus/third_party/libgrabkernel2/src/utils.m \
    Sources/terminus/third_party/partial/src/partial.m

TERMINUS_C = \
    Sources/terminus/kaslr/kaslr_slide.c \
    Sources/terminus/kaslr/leak.c \
    Sources/terminus/kpf/kpf.c

HMOODExternal_FILES += $(TERMINUS_OBJC) $(TERMINUS_C)

TERMINUS_INCLUDES = -I$(THEOS_PROJECT_DIR)/Sources/terminus/krw \
    -I$(THEOS_PROJECT_DIR)/Sources/terminus/kaslr \
    -I$(THEOS_PROJECT_DIR)/Sources/terminus/kpf \
    -I$(THEOS_PROJECT_DIR)/Sources/terminus/third_party/libgrabkernel2/include \
    -I$(THEOS_PROJECT_DIR)/Sources/terminus/third_party/partial/include \
    -Dgrab_kernelcache=terminus_grab_kernelcache

$(foreach f,$(TERMINUS_OBJC),$(eval $(f)_CFLAGS = -fobjc-arc $(TERMINUS_INCLUDES)))
Sources/terminus_bridge.m_CFLAGS = -fobjc-arc $(TERMINUS_INCLUDES)
$(foreach f,$(TERMINUS_C),$(eval $(f)_CFLAGS = $(TERMINUS_INCLUDES)))

# HWX carriers live in the binary as a __HWX segment (no bundle resources needed).
TERMINUS_HWX = read read_h12 write_max write_exact6 zero zero_h12 zero_h18
HMOODExternal_LDFLAGS += $(foreach t,$(TERMINUS_HWX),-Wl,-sectcreate,__HWX,__$(t),$(THEOS_PROJECT_DIR)/Sources/terminus/resources/$(t)_template.hwx)
HMOODExternal_LDFLAGS += -lcompression

HMOODExternal_CFLAGS = -I$(THEOS_PROJECT_DIR)/Sources \
    -I$(THEOS_PROJECT_DIR)/Sources/ImGui \
    -Wno-unused-function -Wno-unused-variable -Wno-deprecated-declarations \
    -Wno-nonportable-include-path -Wno-format \
    -Wno-incompatible-pointer-types-discards-qualifiers \
    -Wno-nontrivial-memcall
    
HMOODExternal_CCFLAGS = $(HMOODExternal_CFLAGS)
HMOODExternal_OBJCFLAGS = $(HMOODExternal_CFLAGS) -fobjc-arc
HMOODExternal_OBJCCFLAGS = $(HMOODExternal_CFLAGS) -fobjc-arc

HMOODExternal_FRAMEWORKS = UIKit Foundation Metal MetalKit QuartzCore CoreGraphics Security
HMOODExternal_LIBRARIES = z compression sandbox

include $(THEOS_MAKE_PATH)/application.mk
