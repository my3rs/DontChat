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

.PHONY: help dev build install deps test clean _check-pi _stop

# 显示常用命令说明
help:
	@echo "DontChat 可用命令："
	@echo "  make dev      启动 macOS 本地开发模式（支持热重载）"
	@echo "  make build    构建 macOS Release 应用"
	@echo "  make install  构建 Release 版本、安装到 $(INSTALL_APP) 并启动运行"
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

# 中止所有正在运行的 dontchat 进程及其子进程（如 pi）
_stop:
	@pids="$$(pgrep -x "$(PRODUCT_NAME)" 2>/dev/null || true)"; \
	if [ -n "$$pids" ]; then \
		echo "检测到运行中的 $(PRODUCT_NAME) 进程（PID: $$(echo $$pids | tr '\n' ' ' | sed 's/ $$//')），正在中止..."; \
		child_pids=""; \
		for pid in $$pids; do \
			c="$$(pgrep -P "$$pid" 2>/dev/null || true)"; \
			if [ -n "$$c" ]; then \
				child_pids="$$child_pids $$c"; \
			fi; \
		done; \
		all_pids="$$pids $$child_pids"; \
		kill -TERM $$all_pids 2>/dev/null || true; \
		i=0; \
		while [ $$i -lt 30 ]; do \
			alive=""; \
			for pid in $$all_pids; do \
				if kill -0 "$$pid" 2>/dev/null; then \
					alive="$$alive $$pid"; \
				fi; \
			done; \
			if [ -z "$$alive" ]; then \
				break; \
			fi; \
			sleep 0.1; \
			i=$$((i + 1)); \
		done; \
		for pid in $$all_pids; do \
			if kill -0 "$$pid" 2>/dev/null; then \
				kill -KILL "$$pid" 2>/dev/null || true; \
			fi; \
		done; \
		echo "已中止旧进程"; \
	fi

# 构建 Release 版本、中止旧进程、安装到系统应用目录并启动运行
install: build
	@if [ ! -d "$(APP_BUNDLE)" ]; then \
		echo "[错误] 未找到构建产物：$(APP_BUNDLE)" >&2; \
		exit 1; \
	fi
	@$(MAKE) --no-print-directory _stop
	@mkdir -p "$(INSTALL_DIR)"
	@rm -rf "$(INSTALL_APP)"
	ditto "$(APP_BUNDLE)" "$(INSTALL_APP)"
	@echo "安装完成：$(INSTALL_APP)"
	@echo "正在启动 $(APP_NAME)..."
	open "$(INSTALL_APP)"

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
