import 'dart:ui';

import 'package:dontchat/core/window/window_bounds_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WindowBoundsStore', () {
    test('无保存记录时返回默认尺寸 1020x800', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final size = await WindowBoundsStore.instance.loadSize(
        preferences: prefs,
      );

      expect(size, WindowBoundsStore.defaultSize);
    });

    test('保存尺寸后再次读取应恢复上次窗口尺寸', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await WindowBoundsStore.instance.saveSize(
        const Size(1280, 860),
        preferences: prefs,
      );
      final restored = await WindowBoundsStore.instance.loadSize(
        preferences: prefs,
      );

      expect(restored, const Size(1280, 860));
    });

    test('恢复尺寸超出屏幕上限或低于最小尺寸时应正确裁剪', () async {
      SharedPreferences.setMockInitialValues({
        'dontchat_main_window_width': 2400.0,
        'dontchat_main_window_height': 400.0,
      });
      final prefs = await SharedPreferences.getInstance();

      final restored = await WindowBoundsStore.instance.loadSize(
        maxSize: const Size(1512, 940),
        preferences: prefs,
      );

      expect(restored, const Size(1512, 560));
    });

    test('记录不完整或非法值时回退到默认尺寸', () async {
      SharedPreferences.setMockInitialValues({
        'dontchat_main_window_width': -100.0,
        'dontchat_main_window_height': 900.0,
      });
      final prefs = await SharedPreferences.getInstance();

      final restored = await WindowBoundsStore.instance.loadSize(
        preferences: prefs,
      );

      expect(restored, WindowBoundsStore.defaultSize);
    });
  });
}
