import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dontchat/app.dart';
import 'package:dontchat/data/network/provider_probe_service.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 用于组件测试的假远端模型拉取服务
class _FakeProviderProbeService extends ProviderProbeService {
  _FakeProviderProbeService(this.remoteModels);

  final List<ModelInfo> remoteModels;

  @override
  Future<List<ModelInfo>> fetchModels(ProviderConfig provider) async {
    return remoteModels
        .map(
          (m) => ModelInfo(
            id: m.id,
            name: m.name,
            providerId: provider.id,
            providerName: provider.name,
            isLocal: provider.isLocal,
            supportsThinking: m.supportsThinking,
            enabled: true,
          ),
        )
        .toList();
  }
}

/// 用于验证 Dio 返回超过 50 个模型时不截断且能去重的测试适配器
class _StaticJsonHttpAdapter implements HttpClientAdapter {
  _StaticJsonHttpAdapter(this.payload);

  final Map<String, dynamic> payload;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('ProviderProbeService.fetchModels 返回超过 50 个模型且自动去重', () async {
    final dio = Dio()
      ..httpClientAdapter = _StaticJsonHttpAdapter({
        'data': [
          for (var i = 1; i <= 65; i++) {'id': 'model-$i'},
          {'id': 'model-1'}, // 重复项应被去重
        ],
      });
    final service = ProviderProbeService(dio: dio);
    const provider = ProviderConfig(
      id: 'openai',
      name: 'OpenAI',
      description: 'OpenAI',
      badgeText: 'O',
      baseUrl: 'https://api.openai.com/v1',
      apiKeyEnvVar: 'OPENAI_API_KEY',
      models: [],
    );

    final models = await service.fetchModels(provider);
    expect(models.length, 65);
    expect(models.first.id, 'model-1');
    expect(models.last.id, 'model-65');
  });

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

    // 首次启动无预置供应商，先通过状态添加一个测试供应商再打开模型页
    final notifier = container.read(appStateProvider.notifier);
    notifier.addCustomProvider(
      name: 'OpenAI',
      baseUrl: 'https://api.openai.com/v1',
      apiKey: '',
      apiFormat: ProviderApiFormat.openaiCompatible,
    );
    notifier.openSettings(SettingsTab.models);
    await tester.pumpAndSettle();

    expect(find.text('删除所有'), findsOneWidget);
    expect(find.text('新建'), findsOneWidget);
    expect(find.text('获取模型列表'), findsOneWidget);
    // 已移除连接配置区重复的「刷新列表」按钮
    expect(find.text('刷新列表'), findsNothing);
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

  testWidgets('获取模型列表弹窗默认全部关闭，支持搜索、选择加入与全量同步管理',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeService = _FakeProviderProbeService(const [
      ModelInfo(
        id: 'claude-sonnet-4',
        name: 'Claude Sonnet 4',
        providerId: 'anthropic',
        providerName: 'Anthropic',
      ),
      ModelInfo(
        id: 'claude-haiku-3.5',
        name: 'Claude Haiku 3.5',
        providerId: 'anthropic',
        providerName: 'Anthropic',
      ),
      ModelInfo(
        id: 'claude-opus-4',
        name: 'Claude Opus 4',
        providerId: 'anthropic',
        providerName: 'Anthropic',
      ),
    ]);

    final container = ProviderContainer(
      overrides: [
        providerProbeServiceProvider.overrideWithValue(fakeService),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DontChatApp(),
      ),
    );
    await tester.pumpAndSettle();

    final notifier = container.read(appStateProvider.notifier);
    notifier.addCustomProvider(
      name: 'Anthropic',
      baseUrl: 'https://api.anthropic.com/v1',
      apiKey: '',
      apiFormat: ProviderApiFormat.anthropic,
    );
    notifier.openSettings(SettingsTab.models);
    await tester.pumpAndSettle();

    // 1. 首次点击「获取模型列表」弹出弹窗，默认全部关闭（已选 0 / 3）
    await tester.tap(find.text('获取模型列表'));
    await tester.pumpAndSettle();

    expect(find.text('选择要加入的模型'), findsOneWidget);
    expect(find.text('已选 0 / 3'), findsOneWidget);
    expect(find.text('未做更改'), findsOneWidget);

    // 直接保存时不应加入任何模型
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(container.read(appStateProvider).selectedProvider!.models, isEmpty);

    // 2. 再次打开，使用搜索过滤并勾选两个模型保存
    await tester.tap(find.text('获取模型列表'));
    await tester.pumpAndSettle();

    final searchField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == '搜索模型名称或 Model ID...',
    );
    await tester.enterText(searchField, 'sonnet');
    await tester.pumpAndSettle();

    expect(find.text('Claude Sonnet 4'), findsOneWidget);
    expect(find.text('Claude Haiku 3.5'), findsNothing);

    await tester.tap(find.bySemanticsLabel('选择 claude-sonnet-4'));
    await tester.pumpAndSettle();
    expect(find.text('将新增 1 个'), findsOneWidget);

    // 清空搜索再选一个
    await tester.tap(find.byTooltip('清空搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('选择 claude-haiku-3.5'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 / 3'), findsOneWidget);
    expect(find.text('将新增 2 个'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    var models = container.read(appStateProvider).selectedProvider!.models;
    expect(
      models.map((m) => m.id).toList(),
      ['claude-sonnet-4', 'claude-haiku-3.5'],
    );
    expect(container.read(appStateProvider).activeModel?.id, 'claude-sonnet-4');

    // 修改已加入模型的别名与思考能力，并额外手动新建一个不在远端列表中的本地模型
    final providerId = container.read(appStateProvider).selectedProviderId;
    notifier.updateProviderModelAt(
      providerId,
      0,
      name: '主力 Sonnet',
      supportsThinking: true,
    );
    notifier.addProviderModel(
      providerId,
      name: '私有微调',
      id: 'my-custom-finetune',
    );
    await tester.pumpAndSettle();

    // 3. 第三次打开弹窗：已加入的两个默认开启，未加入的 Opus 默认关闭
    await tester.tap(find.text('获取模型列表'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 / 3'), findsOneWidget);
    expect(find.text('已加入'), findsNWidgets(2));

    // 关闭 Haiku，开启 Opus -> 变更摘要应为「将新增 1 个，移除 1 个」
    await tester.tap(find.bySemanticsLabel('选择 claude-haiku-3.5'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('选择 claude-opus-4'));
    await tester.pumpAndSettle();
    expect(find.text('将新增 1 个，移除 1 个'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    models = container.read(appStateProvider).selectedProvider!.models;
    expect(
      models.map((m) => m.id).toList(),
      ['claude-sonnet-4', 'my-custom-finetune', 'claude-opus-4'],
    );
    // 保留原有自定义别名与思考能力
    expect(models.first.name, '主力 Sonnet');
    expect(models.first.supportsThinking, isTrue);
  });

  testWidgets('首次启动无预置供应商，点击添加按钮弹出协议菜单并自动预填对应官方 Base URL',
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

    // 1. 验证首次启动零预置供应商
    expect(container.read(appStateProvider).providers, isEmpty);
    expect(container.read(appStateProvider).selectedProvider, isNull);

    container.read(appStateProvider.notifier).openSettings(SettingsTab.models);
    await tester.pumpAndSettle();

    expect(find.text('暂无供应商'), findsOneWidget);
    expect(find.text('暂无模型供应商'), findsOneWidget);

    // 2. 点击空状态引导卡片上的「添加供应商」按钮，直接弹出 3 种协议选择菜单
    await tester.tap(
      find.byKey(const ValueKey('empty_state_add_provider_button')),
    );
    await tester.pumpAndSettle();

    expect(find.text('OpenAI 兼容'), findsOneWidget);
    expect(find.text('Anthropic'), findsOneWidget);
    expect(find.text('Google Gemini'), findsOneWidget);

    // 3. 选择「Anthropic」协议，验证打开的弹窗自动预填 Anthropic 官方 Base URL
    await tester.tap(
      find.byKey(const ValueKey('add_provider_format_anthropic')),
    );
    await tester.pumpAndSettle();

    expect(find.text('添加 Anthropic 供应商'), findsOneWidget);
    final anthropicUrlField = tester.widget<TextField>(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.controller?.text == 'https://api.anthropic.com/v1',
      ),
    );
    expect(anthropicUrlField.controller?.text, 'https://api.anthropic.com/v1');

    // 输入名称并提交添加
    final nameField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == '例如：Anthropic / Claude',
    );
    await tester.enterText(nameField, '我的 Claude');
    await tester.pumpAndSettle();

    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    final providersAfterFirst = container.read(appStateProvider).providers;
    expect(providersAfterFirst.length, 1);
    expect(providersAfterFirst.first.name, '我的 Claude');
    expect(providersAfterFirst.first.apiFormat, ProviderApiFormat.anthropic);
    expect(providersAfterFirst.first.baseUrl, 'https://api.anthropic.com/v1');
    expect(providersAfterFirst.first.apiKeyEnvVar, 'ANTHROPIC_API_KEY');

    // 4. 再点击中列顶部的「+」按钮，选择「Google Gemini」，验证自动预填 Gemini 官方地址
    await tester.tap(
      find.byKey(const ValueKey('add_provider_column_button')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('add_provider_format_googleGemini')),
    );
    await tester.pumpAndSettle();

    expect(find.text('添加 Google Gemini 供应商'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.controller?.text ==
                'https://generativelanguage.googleapis.com/v1beta',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });

  test('自定义供应商按所选 ProviderApiFormat 发送对应鉴权头或查询参数', () async {
    RequestOptions? capturedOptions;
    final dio = Dio()
      ..httpClientAdapter = _CapturingHttpAdapter((options) {
        capturedOptions = options;
        return {'data': []};
      });
    final service = ProviderProbeService(dio: dio);

    // 自定义 ID 选择 Anthropic 格式 -> 使用 x-api-key 头
    await service.pingProvider(
      const ProviderConfig(
        id: 'custom_1001',
        name: 'Claude Proxy',
        description: 'Anthropic接口',
        badgeText: 'C',
        baseUrl: 'https://claude.proxy.example/v1',
        apiKeyEnvVar: 'ANTHROPIC_API_KEY',
        apiFormat: ProviderApiFormat.anthropic,
        apiKey: 'sk-ant-test',
        isCustom: true,
        models: [],
      ),
    );
    expect(capturedOptions?.headers['x-api-key'], 'sk-ant-test');
    expect(capturedOptions?.headers['anthropic-version'], '2023-06-01');
    expect(capturedOptions?.headers['Authorization'], isNull);

    // 自定义 ID 选择 Google Gemini 格式 -> 使用 ?key= 查询参数
    await service.pingProvider(
      const ProviderConfig(
        id: 'custom_1002',
        name: 'Gemini Proxy',
        description: 'Google Gemini接口',
        badgeText: 'G',
        baseUrl: 'https://gemini.proxy.example/v1beta',
        apiKeyEnvVar: 'GEMINI_API_KEY',
        apiFormat: ProviderApiFormat.googleGemini,
        apiKey: 'AIza-test',
        isCustom: true,
        models: [],
      ),
    );
    expect(capturedOptions?.queryParameters['key'], 'AIza-test');
    expect(capturedOptions?.headers['Authorization'], isNull);
  });
}

class _CapturingHttpAdapter implements HttpClientAdapter {
  _CapturingHttpAdapter(this.handler);

  final Map<String, dynamic> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final payload = handler(options);
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
