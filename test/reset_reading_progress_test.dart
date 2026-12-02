import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:jhentai/src/database/database.dart';
import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/l18n/locale_text.dart';
import 'package:jhentai/src/pages/download/reset_reading_progress_action.dart';
import 'package:jhentai/src/service/local_config_service.dart';
import 'package:jhentai/src/service/read_progress_service.dart';
import 'package:jhentai/src/service/log.dart';

void main() {
  late AppDb db;
  late Directory logDirectory;

  setUpAll(() {
    logDirectory = Directory.systemTemp.createTempSync('jh-progress-test');
    log.logDirPath = logDirectory.path;
  });

  tearDownAll(() async {
    await log.clear();
    log.logDirPath = null;
  });
  late LocalConfigService config;
  late ReadProgressService service;

  setUp(() {
    db = AppDb.withExecutor(NativeDatabase.memory());
    config = LocalConfigService(database: db);
    service = ReadProgressService(config: config);
  });

  tearDown(() => db.close());

  test('clears cached, uncached, and local-path progress without touching other data', () async {
    await service.updateReadProgress('42', 12);
    await config.write(configKey: ConfigEnum.readIndexRecord, subConfigKey: '43', value: '9');
    await service.updateReadProgress('/local/cover.png', 6);
    await config.write(configKey: ConfigEnum.downloadPageBodyType, value: '1');

    expect(await service.getReadProgress(42), 12);
    var notified = 0;
    final unsubscribe = service.addListenerId('${ReadProgressService.readProgressUpdateId}::42', () => notified++);
    addTearDown(unsubscribe);
    await service.resetAllReadProgress();

    expect(await service.getReadProgress(42), 0);
    expect(await service.getReadProgress(43), 0);
    expect(await config.readWithAllSubKeys(configKey: ConfigEnum.readIndexRecord), isEmpty);
    expect(await config.read(configKey: ConfigEnum.downloadPageBodyType), '1');
    expect(notified, 1);
  });

  test('serializes in-flight reads and writes with reset; new progress still saves', () async {
    await config.write(configKey: ConfigEnum.readIndexRecord, subConfigKey: '42', value: '8');

    final priorRead = service.getReadProgress(42);
    final priorWrite = service.updateReadProgress('43', 9);
    final reset = service.resetAllReadProgress();
    final readAfter = service.getReadProgress(42);
    await service.updateReadProgress('44', 3);

    expect(await priorRead, 8);
    await priorWrite;
    await reset;
    expect(await readAfter, 0);
    final records = await config.readWithAllSubKeys(configKey: ConfigEnum.readIndexRecord);
    expect(records.map((record) => [record.subConfigKey, record.value]), [
      ['44', '3'],
    ]);
  });

  testWidgets('menu opens confirmation; cancel preserves data and confirm clears it', (tester) async {
    final fake = _RecordingReadProgressService();
    await tester.pumpWidget(GetMaterialApp(
      translations: LocaleText(),
      locale: const Locale('en', 'US'),
      home: Scaffold(
        appBar: AppBar(actions: [
          Builder(
            builder: (context) => PopupMenuButton<int>(
              itemBuilder: (_) => [ResetReadingProgressAction.menuItem()],
              onSelected: (_) => ResetReadingProgressAction.confirmAndReset(context, service: fake),
            ),
          ),
        ]),
      ),
    ));

    Future<void> openConfirmation() async {
      await tester.tap(find.byType(PopupMenuButton<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset reading progress').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }

    await openConfirmation();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(fake.resetCount, 0);

    await openConfirmation();
    await tester.tap(find.widgetWithText(TextButton, 'Reset reading progress'));
    await tester.pumpAndSettle();
    expect(fake.resetCount, 1);
    expect(find.text('Reading progress reset'), findsOneWidget);
  });
}

class _RecordingReadProgressService extends ReadProgressService {
  int resetCount = 0;

  @override
  Future<void> resetAllReadProgress() async {
    resetCount++;
  }
}
