import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Assistant message hides avatar/model name/char count and reveals actions + time only on hover',
      (WidgetTester tester) async {
    final msg = ChatMessage(
      id: 'a_1',
      role: MessageRole.assistant,
      content: '你好，这是一条测试回复。',
      modelName: 'Claude Sonnet',
      createdAt: DateTime(2026, 12, 8, 9, 5),
      isStreaming: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: MessageTurnWidget(
              message: msg,
              modelName: 'Claude Sonnet',
              isLatest: true,
              onOpenArtifact: (_) {},
              onRegenerate: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No model name, no avatar initial badge, no character count.
    expect(find.text('Claude Sonnet'), findsNothing);
    expect(find.text('C'), findsNothing);
    expect(find.textContaining('字符'), findsNothing);

    // Timestamp is rendered inside the bottom actions row, initially hidden even for isLatest.
    final timeFinder = find.text('09:05');
    expect(timeFinder, findsOneWidget);

    final opacityFinder = find.ancestor(
      of: timeFinder,
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

    // Hover over the message turn -> actions and timestamp become visible.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.text('你好，这是一条测试回复。')));
    await tester.pumpAndSettle();

    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

    // Move mouse away -> actions and timestamp hide again.
    await gesture.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();

    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);
  });
}
