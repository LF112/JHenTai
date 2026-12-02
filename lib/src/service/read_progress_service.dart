import 'package:get/get.dart';
import 'package:jhentai/src/enum/config_enum.dart';
import 'package:jhentai/src/extension/get_logic_extension.dart';
import 'package:jhentai/src/service/jh_service.dart';
import 'package:jhentai/src/service/local_config_service.dart';

ReadProgressService readProgressService = ReadProgressService();

class ReadProgressService extends GetxController with JHLifeCircleBeanErrorCatch implements JHLifeCircleBean {
  ReadProgressService({LocalConfigService? config}) : _config = config ?? localConfigService;

  final LocalConfigService _config;

  static const String readProgressUpdateId = 'readProgress';

  @override
  List<JHLifeCircleBean> get initDependencies => super.initDependencies..addAll([_config]);

  /// Cache for read progress: gid -> readIndex
  final Map<String, int> _progressCache = {};

  @override
  Future<void> doInitBean() async {
    Get.put(this, permanent: true);
  }

  @override
  Future<void> doAfterBeanReady() async {}

  // Queue operations so a read started before reset cannot repopulate the
  // cleared cache, and a write made before reset cannot restore old progress.
  Future<void> _pending = Future.value();

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<int> getReadProgress(int gid) => _serialize(() async {
        final key = gid.toString();
        final cached = _progressCache[key];
        if (cached != null) {
          return cached;
        }

        final data = await _config.read(configKey: ConfigEnum.readIndexRecord, subConfigKey: key);
        return _progressCache[key] = int.tryParse(data ?? '') ?? 0;
      });

  Future<void> deleteReadProgress(String recordKey) => _serialize(() async {
        await _config.delete(configKey: ConfigEnum.readIndexRecord, subConfigKey: recordKey);
        _progressCache.remove(recordKey);
        updateSafely(['$readProgressUpdateId::$recordKey']);
      });

  Future<void> updateReadProgress(String recordKey, int index) => _serialize(() async {
        await _config.write(configKey: ConfigEnum.readIndexRecord, subConfigKey: recordKey, value: index.toString());
        _progressCache[recordKey] = index;
        updateSafely(['$readProgressUpdateId::$recordKey']);
      });

  /// Reset downloaded, archived, local, and online galleries; keep all files
  /// and unrelated configuration intact.
  Future<void> resetAllReadProgress() => _serialize(() async {
        await _config.deleteWithAllSubKeys(configKey: ConfigEnum.readIndexRecord);
        final ids = _progressCache.keys.map((key) => '$readProgressUpdateId::$key').toList();
        _progressCache.clear();
        updateSafely(ids);
      });
}
