TARGET = iphone:clang:latest:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

TWEAK_NAME = OzonPrank
OzonPrank_FILES = Tweak.xm
OzonPrank_FRAMEWORKS = UIKit

Filter = ru.ozon.fintech.finance

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 Ozon || true"
