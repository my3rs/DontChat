import 'package:dontchat/app.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
      'Provider models table supports add, inline edit, settings dialog, delete, and clear all',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DontChatApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open Settings -> Models tab
    container.read(appStateProvider.notifier).openSettings(SettingsTab.models);
    await tester.pumpAndSettle();

    expect(find.text('删除所有'), findsOneWidget);
    expect(find.text('新建'), findsOneWidget);
    expect(find.text('获取模型列表'), findsOneWidget);
    expect(find.text('Nick name'), findsOneWidget);
    expect(find.text('Model ID'), findsOneWidget);

    // Click "+ 新建" to add a new model row
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();

    final providerId = container.read(appStateProvider).selectedProviderId;
    expect(
      container.read(appStateProvider).selectedProvider!.models.length,
      1,
    );

    // Enter Nick name and Model ID inline
    final nickField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Nick name',
    );
    await tester.enterText(nickField.first, 'cheap');
    await tester.pumpAndSettle();

    final idField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'Model ID',
    );
    await tester.enterText(idField.first, 'group/cheap');
    await tester.pumpAndSettle();

    final edited =
        container.read(appStateProvider).selectedProvider!.models.first;
    expect(edited.name, 'cheap');
    expect(edited.id, 'group/cheap');
    expect(edited.providerId, providerId);

    // Open per-model settings dialog (gear icon)
    await tester.tap(find.byTooltip('模型设置').first);
    await tester.pumpAndSettle();

    expect(find.text('模型设置'), findsOneWidget);
    expect(find.text('深度思考 / 推理'), findsOneWidget);

    // Toggle reasoning switch and save
    await tester.tap(find.bySemanticsLabel('深度思考 / 推理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(
      container
          .read(appStateProvider)
          .selectedProvider!
          .models
          .first
          .supportsThinking,
      isTrue,
    );

    // Add a second row, then delete the first row via row trash icon
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();
    expect(
      container.read(appStateProvider).selectedProvider!.models.length,
      2,
    );

    await tester.tap(find.byTooltip('删除模型').first);
    await tester.pumpAndSettle();
    expect(
      container.read(appStateProvider).selectedProvider!.models.length,
      1,
    );

    // Click "删除所有" and confirm dialog
    await tester.tap(find.text('删除所有'));
    await tester.pumpAndSettle();
    expect(find.text('删除所有模型？'), findsOneWidget);

    await tester.tap(find.text('删除所有').last);
    await tester.pumpAndSettle();
    expect(container.read(appStateProvider).selectedProvider!.models, isEmpty);
  });
}
