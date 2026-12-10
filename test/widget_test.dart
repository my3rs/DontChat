import 'package:dontchat/app.dart';
import 'package:dontchat/core/theme/dontchat_colors.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  testWidgets('DontChat desktop shell renders clean initial state',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: DontChatApp()));
    await tester.pumpAndSettle();

    expect(find.text('新对话'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
  });

  testWidgets('Model dropdown animates header trigger when opened and closed',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: DontChatApp()));
    await tester.pumpAndSettle();

    final chevronFinder = find.byIcon(LucideIcons.chevronDown).first;
    final rotationFinder = find.ancestor(
      of: chevronFinder,
      matching: find.byType(AnimatedRotation),
    );
    final triggerContainerFinder = find
        .ancestor(
          of: chevronFinder,
          matching: find.byType(Container),
        )
        .first;

    // Closed state: pill radius (16), chevron pointing down
    expect(tester.widget<AnimatedRotation>(rotationFinder).turns, 0.0);
    final closedDecoration = tester
        .widget<Container>(triggerContainerFinder)
        .decoration! as BoxDecoration;
    expect(closedDecoration.borderRadius, BorderRadius.circular(16));
    expect(closedDecoration.border, isNull);
    expect(closedDecoration.boxShadow, isNull);
    expect(find.text('搜索模型或供应商...'), findsNothing);

    // 模型名称与供应商名称应上下排布且左对齐
    final headerTexts = find.descendant(
      of: triggerContainerFinder,
      matching: find.byType(Text),
    );
    expect(headerTexts, findsNWidgets(2));
    final modelRect = tester.getRect(headerTexts.at(0));
    final providerRect = tester.getRect(headerTexts.at(1));
    expect(modelRect.bottom, lessThanOrEqualTo(providerRect.top));
    expect(modelRect.left, closeTo(providerRect.left, 0.5));

    // Open dropdown: M3E tonal fill + squircle morph (10px), no border/glow
    await tester.tap(triggerContainerFinder);
    await tester.pumpAndSettle();

    expect(find.text('搜索模型或供应商...'), findsOneWidget);
    expect(find.text('云端前沿模型'), findsNothing);
    expect(find.text('本地离线模型'), findsNothing);
    expect(find.text('管理模型与 API Key'), findsNothing);
    expect(tester.widget<AnimatedRotation>(rotationFinder).turns, 0.5);
    final openDecoration = tester
        .widget<Container>(triggerContainerFinder)
        .decoration! as BoxDecoration;
    expect(openDecoration.color, DontChatColors.light.accentSoft);
    expect(
      openDecoration.borderRadius,
      BorderRadius.circular(DontChatTokens.radiusSm),
    );
    expect(openDecoration.border, isNull);
    expect(openDecoration.boxShadow, isNull);

    // Close dropdown: returns to pill radius (16) and chevron pointing down
    await tester.tap(triggerContainerFinder);
    await tester.pumpAndSettle();

    expect(find.text('搜索模型或供应商...'), findsNothing);
    expect(tester.widget<AnimatedRotation>(rotationFinder).turns, 0.0);
    final reopenedClosedDecoration = tester
        .widget<Container>(triggerContainerFinder)
        .decoration! as BoxDecoration;
    expect(reopenedClosedDecoration.borderRadius, BorderRadius.circular(16));
  });

  testWidgets(
      'Model dropdown dismisses when clicking blank area in left sidebar or message area',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: DontChatApp()));
    await tester.pumpAndSettle();

    final chevronFinder = find.byIcon(LucideIcons.chevronDown).first;
    final triggerFinder = find
        .ancestor(
          of: chevronFinder,
          matching: find.byType(Container),
        )
        .first;

    // Open dropdown, then click blank area inside the left sidebar thread list
    await tester.tap(triggerFinder);
    await tester.pumpAndSettle();
    expect(find.text('搜索模型或供应商...'), findsOneWidget);

    final sidebarRect = tester.getRect(find.byType(SidebarView));
    final sidebarBlankPoint = Offset(
      sidebarRect.left + sidebarRect.width / 2,
      sidebarRect.bottom - 120,
    );
    await tester.tapAt(sidebarBlankPoint);
    await tester.pumpAndSettle();
    expect(find.text('搜索模型或供应商...'), findsNothing);

    // Re-open dropdown, then click blank area inside the message area
    await tester.tap(triggerFinder);
    await tester.pumpAndSettle();
    expect(find.text('搜索模型或供应商...'), findsOneWidget);

    final chatRect = tester.getRect(find.byType(ChatSurface));
    final chatBlankPoint = Offset(
      chatRect.right - 80,
      chatRect.top + chatRect.height / 2,
    );
    await tester.tapAt(chatBlankPoint);
    await tester.pumpAndSettle();
    expect(find.text('搜索模型或供应商...'), findsNothing);
  });
}
