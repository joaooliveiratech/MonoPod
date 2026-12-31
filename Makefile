APP_NAME = MonoPod
BUNDLE_NAME = $(APP_NAME).app
BUILD_DIR = .build/release
APP_DIR = $(BUNDLE_NAME)/Contents
XCODE_DEV_DIR ?= /Applications/Xcode.app/Contents/Developer
LOCAL_BIN_DIR ?= $(HOME)/.local/bin
VERSION ?= $(shell grep "static let current" Sources/MonoPod/Domain/Version/MonoPodVersion.swift | awk -F'"' '{print $$2}')

.PHONY: all build test tour icon app run run-cli install install-local release-cask clean

all: app

build:
	DEVELOPER_DIR=$(XCODE_DEV_DIR) swift build -c release --arch arm64

test:
	DEVELOPER_DIR=$(XCODE_DEV_DIR) swift test --arch arm64

tour:
	@rm -rf .build/tour
	DEVELOPER_DIR=$(XCODE_DEV_DIR) swift build --arch arm64
	.build/debug/$(APP_NAME) --tour-capture .build/tour -AppleLocale en_US
	uv run --with pillow python scripts/tour.py

icon:
	@echo "==> Gerando AppIcon.iconset e logo.png..."
	@swift scripts/generate_icon.swift
	@echo "==> Gerando Resources/AppIcon.icns e AppIcon-Light.icns..."
	@iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
	@iconutil -c icns Resources/AppIcon-Light.iconset -o Resources/AppIcon-Light.icns


CODESIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep "Apple Development" | head -n 1 | awk -F'"' '{print $$2}')
ifeq ($(strip $(CODESIGN_IDENTITY)),)
	CODESIGN_IDENTITY = -
endif

app: icon build
	@echo "==> Criando bundle $(BUNDLE_NAME)..."
	@mkdir -p $(APP_DIR)/MacOS
	@mkdir -p $(APP_DIR)/Resources
	@cp $(BUILD_DIR)/$(APP_NAME) $(APP_DIR)/MacOS/
	@cp Resources/Info.plist $(APP_DIR)/Info.plist
	@if [ -f Resources/AppIcon.icns ]; then cp Resources/AppIcon.icns $(APP_DIR)/Resources/AppIcon.icns; fi
	@if [ -f Resources/AppIcon-Light.icns ]; then cp Resources/AppIcon-Light.icns $(APP_DIR)/Resources/AppIcon-Light.icns; fi
	@if [ -f Resources/AppIcon-Dark.png ]; then cp Resources/AppIcon-Dark.png $(APP_DIR)/Resources/AppIcon-Dark.png; fi
	@if [ -f Resources/AppIcon-Light.png ]; then cp Resources/AppIcon-Light.png $(APP_DIR)/Resources/AppIcon-Light.png; fi
	@if [ -f img/logo.png ]; then cp img/logo.png $(APP_DIR)/Resources/logo.png; fi
	@if [ -f img/logo-light.png ]; then cp img/logo-light.png $(APP_DIR)/Resources/logo-light.png; fi
	@echo "==> Assinando bundle com $(CODESIGN_IDENTITY), Hardened Runtime e Entitlements..."
	@codesign --force --options=runtime --timestamp=none \
		--sign "$(CODESIGN_IDENTITY)" \
		--entitlements Resources/Entitlements.plist \
		$(BUNDLE_NAME)
	@codesign --verify --strict --verbose=1 $(BUNDLE_NAME)
	@echo "==> $(BUNDLE_NAME) criado com sucesso!"

run: app
	@echo "==> Iniciando $(BUNDLE_NAME)..."
	open $(BUNDLE_NAME)

run-cli: build
	@echo "==> Executando binário diretamente..."
	$(BUILD_DIR)/$(APP_NAME)

install: app
	@echo "==> Encerrando instâncias antigas em execução..."
	@killall $(APP_NAME) 2>/dev/null || true
	@sleep 0.5
	@echo "==> Limpando instalações duplicadas ou antigas e caches..."
	@rm -rf /Applications/monopod.app /Applications/MonoPod.app ~/Applications/monopod.app ~/Applications/MonoPod.app
	@rm -rf ~/Library/Caches/com.antigravity.monopod
	@/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u ~/Applications/MonoPod.app 2>/dev/null || true
	@/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u ~/Applications/monopod.app 2>/dev/null || true
	@/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u $(shell pwd)/$(BUNDLE_NAME) 2>/dev/null || true
	@echo "==> Instalando $(BUNDLE_NAME) em /Applications..."
	@cp -R $(BUNDLE_NAME) /Applications/
	@touch /Applications/$(BUNDLE_NAME)
	@echo "==> Removendo bundle do repositório local para evitar duplicação no LaunchServices..."
	@rm -rf $(BUNDLE_NAME)
	@echo "==> Criando atalhos CLI em $(LOCAL_BIN_DIR)..."
	@mkdir -p $(LOCAL_BIN_DIR)
	@ln -sf /Applications/$(BUNDLE_NAME)/Contents/MacOS/$(APP_NAME) $(LOCAL_BIN_DIR)/MonoPod
	@ln -sf /Applications/$(BUNDLE_NAME)/Contents/MacOS/$(APP_NAME) $(LOCAL_BIN_DIR)/monopod
	@echo "==> Atualizando LaunchServices e caches do sistema (Dock, Finder)..."
	@/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/$(BUNDLE_NAME)
	@qlmanage -r 2>/dev/null || true
	@killall Finder 2>/dev/null || true
	@rm -rf /private/var/folders/*/*/*/com.apple.dock.iconcache 2>/dev/null || true
	@rm -rf /private/var/folders/*/*/*/com.apple.iconservices* 2>/dev/null || true
	@killall -KILL com.apple.IconServicesAgent 2>/dev/null || true
	@killall Dock 2>/dev/null || true
	@echo "==> Reiniciando $(APP_NAME) atualizado..."
	@open /Applications/$(BUNDLE_NAME)
	@echo "==> $(APP_NAME) instalado e iniciado com sucesso!"

install-local: install

release-cask:
	@bash scripts/publish_homebrew.sh

clean:
	@rm -rf .build $(BUNDLE_NAME) $(APP_NAME)-v*.zip $(APP_NAME)-v*.zip.sha256
	@echo "==> Limpeza concluída."
