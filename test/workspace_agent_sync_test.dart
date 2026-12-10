import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/workspace/default_workspace.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('默认工作区路径解析', () {
    test('解析出 ~/Documents/DontChat默认项目 并支持主目录路径折叠', () async {
      final path = await resolveDefaultWorkspacePath(
        environment: {'HOME': '/Users/tester'},
      );
      expect(path, '/Users/tester/Documents/DontChat默认项目');

      expect(
        formatWorkspaceDisplayPath(null, environment: {'HOME': '/Users/tester'}),
        kDefaultWorkspaceDisplayPath,
      );
      expect(
        formatWorkspaceDisplayPath(
          '/Users/tester/Workspace/demo',
          environment: {'HOME': '/Users/tester'},
        ),
        '~/Workspace/demo',
      );
    });

    test('ConversationThread.copyWith 支持清空自定义工作区恢复默认', () {
      final thread = ConversationThread(
        id: 't1',
        title: '测试对话',
        updatedAt: DateTime(2026),
        messages: const [],
        agentEnabled: true,
        workingDirectory: '/Users/tester/Workspace/demo',
      );

      final kept = thread.copyWith(agentEnabled: false);
      expect(kept.agentEnabled, isFalse);
      expect(kept.workingDirectory, '/Users/tester/Workspace/demo');

      final reset = kept.copyWith(clearWorkingDirectory: true);
      expect(reset.workingDirectory, isNull);
    });
  });

  group('本地工具与工作区主从联动', () {
    test('状态层：关闭本地工具时暂存工作区，重开自动恢复，传 null 可恢复默认工作区', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);

      // 初始为仅对话且无自定义工作区
      expect(container.read(appStateProvider).activeThread.agentEnabled, isFalse);
      expect(
        container.read(appStateProvider).activeThread.workingDirectory,
        isNull,
      );

      // 绑定自定义工作区时自动开启本地工具
      notifier.setActiveThreadWorkingDirectory('/Users/tester/Workspace/demo');
      expect(container.read(appStateProvider).activeThread.agentEnabled, isTrue);
      expect(
        container.read(appStateProvider).activeThread.workingDirectory,
        '/Users/tester/Workspace/demo',
      );

      // 关闭本地工具时记住自定义工作区
      notifier.toggleActiveThreadAgentMode();
      expect(container.read(appStateProvider).activeThread.agentEnabled, isFalse);
      expect(
        container.read(appStateProvider).activeThread.workingDirectory,
        '/Users/tester/Workspace/demo',
      );

      // 再次开启本地工具自动恢复原工作区
      notifier.toggleActiveThreadAgentMode();
      expect(container.read(appStateProvider).activeThread.agentEnabled, isTrue);
      expect(
        container.read(appStateProvider).activeThread.workingDirectory,
        '/Users/tester/Workspace/demo',
      );

      // 传 null 恢复默认工作区，同时保持本地工具开启
      notifier.setActiveThreadWorkingDirectory(null);
      expect(container.read(appStateProvider).activeThread.agentEnabled, isTrue);
      expect(
        container.read(appStateProvider).activeThread.workingDirectory,
        isNull,
      );
    });

    testWidgets('界面层：仅对话隐藏工作区，开启本地工具展示默认工作区与菜单',
        (WidgetTester tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 960, height: 760, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final agentToggle = find.byKey(const ValueKey('agent_mode_toggle_pill'));
      final workspacePill = find.byKey(const ValueKey('workspace_selector_pill'));

      // 1. 初始仅对话模式：隐藏工作区胶囊
      expect(find.text('仅对话'), findsOneWidget);
      expect(workspacePill, findsNothing);

      // 2. 开启本地工具：显示默认工作区胶囊
      await tester.tap(agentToggle);
      await tester.pumpAndSettle();
      expect(find.text('本地工具'), findsOneWidget);
      expect(workspacePill, findsOneWidget);
      expect(find.text('默认工作区'), findsOneWidget);

      // 点击默认工作区弹出菜单：默认状态下没有「恢复默认工作区」项
      await tester.tap(workspacePill);
      await tester.pumpAndSettle();
      expect(find.text(kDefaultWorkspaceDisplayPath), findsOneWidget);
      expect(
        find.byKey(const ValueKey('workspace_pick_directory_option')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace_open_finder_option')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('workspace_reset_default_option')),
        findsNothing,
      );

      // 关闭菜单（再次点击胶囊）
      await tester.tap(workspacePill);
      await tester.pumpAndSettle();

      // 3. 绑定自定义目录：胶囊显示目录名；关闭本地工具后隐藏；重开自动恢复
      container
          .read(appStateProvider.notifier)
          .setActiveThreadWorkingDirectory('/Users/tester/Workspace/my-app');
      await tester.pumpAndSettle();
      expect(find.text('my-app'), findsOneWidget);

      await tester.tap(agentToggle);
      await tester.pumpAndSettle();
      expect(find.text('仅对话'), findsOneWidget);
      expect(workspacePill, findsNothing);

      await tester.tap(agentToggle);
      await tester.pumpAndSettle();
      expect(workspacePill, findsOneWidget);
      expect(find.text('my-app'), findsOneWidget);

      // 4. 在工作区菜单中点击「恢复默认工作区」
      await tester.tap(workspacePill);
      await tester.pumpAndSettle();
      final resetOption =
          find.byKey(const ValueKey('workspace_reset_default_option'));
      expect(resetOption, findsOneWidget);

      await tester.tap(resetOption);
      await tester.pumpAndSettle();
      expect(find.text('默认工作区'), findsOneWidget);
    });
  });
}
