TARGET_DYLIB = WCGlassPlus.dylib
SDK = $(shell xcrun --sdk iphoneos --show-sdk-path)
CC = $(shell xcrun --sdk iphoneos --find clang++)
LIPO = $(shell xcrun --find lipo)
OTOOL = $(shell xcrun --find otool)

SRCS = src/WGPCommon.mm \
       src/WGPGlassUI.mm \
       src/WGPWeChatBridge.mm \
       src/WGPBubbleEngine.mm \
       src/WGPBackdropEngine.mm \
       src/WGPMotionHaptics.mm \
       src/WGPPrivacyGuard.mm \
       src/WGPSystemTools.mm \
       src/WGPExportAndCalendar.mm \
       src/WGPAICopilot.mm \
       src/WGPDiagnostics.mm \
       src/WGPBackupManager.mm \
       src/WGPBubbleStudio.mm \
       src/WGPSubPages.mm \
       src/WGPControlCenter.mm \
       src/WGPMain.mm

COMMON_FLAGS = -isysroot $(SDK) \
               -miphoneos-version-min=14.0 \
               -fobjc-arc \
               -std=c++17 \
               -O2 \
               -Wall \
               -Wno-unused-parameter \
               -dynamiclib \
               -install_name @rpath/$(TARGET_DYLIB) \
               -Isrc \
               -framework UIKit \
               -framework Foundation \
               -framework CoreGraphics \
               -framework QuartzCore \
               -framework UniformTypeIdentifiers \
               -framework PhotosUI \
               -framework LocalAuthentication \
               -framework EventKit

all: $(TARGET_DYLIB)

build_arm64:
	@mkdir -p build
	$(CC) -arch arm64 $(COMMON_FLAGS) $(SRCS) -o build/$(TARGET_DYLIB).arm64

build_arm64e:
	@mkdir -p build
	$(CC) -arch arm64e $(COMMON_FLAGS) $(SRCS) -o build/$(TARGET_DYLIB).arm64e

$(TARGET_DYLIB): build_arm64 build_arm64e
	$(LIPO) -create build/$(TARGET_DYLIB).arm64 build/$(TARGET_DYLIB).arm64e -output $(TARGET_DYLIB)
	codesign --force --sign - $(TARGET_DYLIB)
	$(LIPO) -info $(TARGET_DYLIB)
	$(OTOOL) -L $(TARGET_DYLIB)

clean:
	rm -rf build $(TARGET_DYLIB)

.PHONY: all build_arm64 build_arm64e clean
