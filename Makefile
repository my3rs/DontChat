# DontChat macOS 构建与开发任务配置

.DEFAULT_GOAL := help

# 基础配置（均可在命令行通过参数覆盖，例如：make install INSTALL_DIR="$HOME/Applications"）
APP_NAME     ?= DontChat
PRODUCT_NAME ?= dontchat
FLUTTER      ?= flutter
INSTALL_DIR  ?= /Applications

BUILD_DIR    := build/macos/Build/Products/Release
APP_BUNDLE   := $(BUILD_DIR)/$(PRODUCT_NAME).app
INSTALL_APP  := $(INSTALL_DIR)/$(APP_NAME).app
PI_BIN       := assets/bin/macos/pi

.PHONY: help dev build install deps test clean _check-pi

# 显示常用命令说明
help:
	@echo "DontChat 可用命令："
	@echo "  make dev      启动 macOS 本地开发模式（支持热重载）"
	@echo "  make build    构建 macOS Release 应用"
	@echo "  make install  构建并安装应用到 $(INSTALL_APP)"
	@echo "  make deps     安装 Flutter 与 macOS CocoaPods 依赖"
	@echo "  make test     运行单元测试"
	@echo "  make clean    清理构建产物"

# 检查内置 pi 二进制是否存在，缺失时仅提示，不自动下载
_check-pi:
	@if [ ! -f "$(PI_BIN)" ]; then \
		echo "[提示] 未检测到 $(PI_BIN)，如需内置 pi 请手动执行：./scripts/fetch_pi_binary.sh"; \
	fi

# 启动 macOS 本地开发环境
dev: _check-pi
	$(FLUTTER) run -d macos

# 构建 macOS Release 版本
build: _check-pi
	$(FLUTTER) build macos --release

# 构建并安装到系统应用目录（使用 ditto 保留 .app 签名与符号链接属性）
install: build
	@if [ ! -d "$(APP_BUNDLE)" ]; then \
		echo "[错误] 未找到构建产物：$(APP_BUNDLE)" >&2; \
		exit 1; \
	fi
	@mkdir -p "$(INSTALL_DIR)"
	@rm -rf "$(INSTALL_APP)"
	ditto "$(APP_BUNDLE)" "$(INSTALL_APP)"
	@echo "安装完成：$(INSTALL_APP)"

# 安装项目依赖（Dart 包 + macOS Pods）
deps:
	$(FLUTTER) pub get
	cd macos && pod install

# 运行 Flutter 测试
test:
	$(FLUTTER) test

# 清理构建缓存与产物
clean:
	$(FLUTTER) clean
