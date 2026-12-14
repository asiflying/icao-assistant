import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/favorite_folder.dart';
import '../data/models/sentence_model.dart';
import 'sentence_list_provider.dart';

/// 收藏夹集合状态（不可变）
class FoldersState {
  /// 收藏夹列表（创建时间升序，与列表页展示顺序一致）
  final List<FavoriteFolder> folders;

  /// 是否已完成 SharedPreferences 首次加载
  final bool isLoaded;

  /// 所有收藏夹句子的并集（`blueBookOrder`）
  ///
  /// 一句可属多夹，因此「星标实心」判定只需判并集（R-02④）；
  /// 每个收藏夹内的顺序仍以各自 [FavoriteFolder.sentenceIds] 为准。
  final Set<int> allOrders;

  const FoldersState({
    this.folders = const <FavoriteFolder>[],
    this.isLoaded = false,
    this.allOrders = const <int>{},
  });

  /// 由收藏夹列表构造状态（自动计算并集并按创建时间升序）
  factory FoldersState.of(
    List<FavoriteFolder> folders, {
    bool isLoaded = true,
  }) {
    final sorted = List<FavoriteFolder>.of(folders)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final orders = <int>{};
    for (final folder in sorted) {
      orders.addAll(folder.sentenceIds);
    }
    return FoldersState(
      folders: sorted,
      isLoaded: isLoaded,
      allOrders: orders,
    );
  }

  /// 默认收藏夹 ID（与模型常量同源，避免调用方重复写字面量）
  static const String defaultFolderId = FavoriteFolder.defaultFolderId;

  /// 空状态（用户删光全部收藏夹后的合法状态，不再自动重建默认夹）
  bool get isEmpty => folders.isEmpty;

  /// 按 ID 取收藏夹；不存在返回 null
  FavoriteFolder? folderOf(String id) {
    for (final folder in folders) {
      if (folder.id == id) return folder;
    }
    return null;
  }
}

/// 收藏夹管理
///
/// 职责：
/// - 多收藏夹 CRUD（新建 / 重命名 / 删除）
/// - 句子的多夹归属（加入 / 移出 / 勾选切换）
/// - 夹内手动顺序（拖拽重排）与「一键按编号 / 按等级」重排
/// - 旧单收藏夹数据一次性迁移（幂等）
///
/// provider 名沿用 v2 的 `favoritesProvider`，把「收藏」从单集合
/// 升级为多夹，避免全局改名带来的遗漏风险。
class FoldersNotifier extends Notifier<FoldersState> {
  SharedPreferences? _prefs;

  /// 容器是否已释放
  ///
  /// Riverpod 2.x 的 `Ref` 没有 `mounted`（3.0 才有），只能用
  /// `ref.onDispose` 自己立旗：异步读盘返回后若容器已 dispose，
  /// 再写 `state` 会抛 `Bad state: Tried to read a provider from a
  /// ProviderContainer that was already disposed`（QA P2）。
  bool _disposed = false;

  @override
  FoldersState build() {
    ref.onDispose(() => _disposed = true);
    // 异步加载，不阻塞首帧（isLoaded=false 时 UI 显示加载态）
    _load();
    return const FoldersState();
  }

  Future<SharedPreferences> _prefsInstance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// 读取新键；缺失 / 损坏时尝试迁移，仍无数据则建空默认夹
  Future<void> _load() async {
    final prefs = await _prefsInstance();
    if (_disposed) return;
    final decoded = _decodeFolders(prefs.getString(AppConstants.keyFavoriteFolders));
    if (decoded != null) {
      // 合法（含空数组：用户删光了全部夹，属合法状态，不再自动重建）
      state = FoldersState.of(decoded);
      return;
    }
    final folders = await _createFromLegacy(prefs);
    if (_disposed) return;
    state = FoldersState.of(folders);
  }

  /// 确保已完成首次读盘
  ///
  /// 设置页的「导出收藏夹」按钮可能在用户从未打开收藏夹页时被点击 ——
  /// 此时 [build] 里的异步读盘尚未回来，直接 `ref.read` 会读到空列表，
  /// 误报「还没有可导出的收藏夹」。所有"非页面常驻"的读取方都应先 await 这里。
  Future<void> ensureLoaded() async {
    if (state.isLoaded) return;
    await _load();
  }

  /// 重新从 SharedPreferences 读取收藏夹（用户数据导入后立即刷新 UI 用）
  ///
  /// 直接重跑 [_load]：导入已把新值写进 `favorite_folders_v3`，
  /// 读盘后内存状态即与新文件一致，不需要用户重启。
  Future<void> reloadFromPrefs() async {
    await _load();
  }

  /// 从 v2 的 `favorite_ids` 迁移出「我的收藏」
  ///
  /// A3 决策：`level` 排序需要句子数据（异步），若本次读取失败，
  /// 则本进程按 `blueBookOrder` 升序运行且**不写迁移标志**（下次启动重试），
  /// 也不写新键 —— 否则下次启动会读到「顺序已错」的新键而失去重试机会。
  Future<List<FavoriteFolder>> _createFromLegacy(SharedPreferences prefs) async {
    final alreadyMigrated =
        prefs.getBool(AppConstants.keyFavoritesMigrated) ?? false;
    final legacyIds = alreadyMigrated
        ? const <int>[]
        : _decodeLegacyIds(prefs.getString(AppConstants.keyFavoriteIds));
    final legacySortMode =
        alreadyMigrated ? null : prefs.getString(AppConstants.keyFavoritesSortMode);

    var deferred = false;
    List<int> orderedIds;
    if (legacyIds.isEmpty) {
      orderedIds = const <int>[];
    } else if (legacySortMode == SortMode.level.name) {
      final sentences = await _tryLoadSentences();
      if (sentences == null) {
        // 句子数据读取失败：本次按小蓝本升序，且不置迁移标志
        deferred = true;
        orderedIds = List<int>.of(legacyIds)..sort();
      } else {
        final levelOf = <int, int>{
          for (final sentence in sentences) sentence.blueBookOrder: sentence.levelOrder,
        };
        orderedIds = List<int>.of(legacyIds)
          ..sort((a, b) {
            final levelA = levelOf[a] ?? -1;
            final levelB = levelOf[b] ?? -1;
            final compared = levelA.compareTo(levelB);
            return compared != 0 ? compared : a.compareTo(b);
          });
      }
    } else {
      orderedIds = List<int>.of(legacyIds)..sort();
    }

    final folders = <FavoriteFolder>[
      FavoriteFolder(
        id: FoldersState.defaultFolderId,
        name: '我的收藏',
        sentenceIds: orderedIds,
        createdAt: DateTime.now(),
      ),
    ];

    if (deferred) {
      debugPrint('[收藏夹] 旧数据迁移延后：句子数据不可用，本次仅内存生效');
      return folders;
    }
    await _persist(folders);
    if (!alreadyMigrated) {
      await prefs.setBool(AppConstants.keyFavoritesMigrated, true);
    }
    debugPrint('[收藏夹] 旧数据迁移完成：${orderedIds.length} 句');
    return folders;
  }

  /// 读取全部句子（失败返回 null，不抛出）
  Future<List<Sentence>?> _tryLoadSentences() async {
    // 已在 await 之后：容器可能已 dispose，此时 ref.read 会抛
    if (_disposed) return null;
    try {
      return await ref.read(sentenceRepositoryProvider).loadSentences();
    } catch (error) {
      debugPrint('[收藏夹] 句子数据读取失败：$error');
      return null;
    }
  }

  /// 解析收藏夹 JSON；缺失或损坏返回 null（交给迁移流程兜底）
  List<FavoriteFolder>? _decodeFolders(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final folders = <FavoriteFolder>[];
      for (final item in decoded) {
        if (item is Map) {
          folders.add(FavoriteFolder.fromJson(item.cast<String, dynamic>()));
        }
      }
      // 两种情况必须区分开（QA P2）：
      // - `[]`：用户确实删光了全部夹 → 合法空态，不能自动重建默认夹；
      // - 非空但一个都没解析出来：数据损坏 → 返回 null 走 §7.2 兜底
      //   （重建成 1 个空默认夹）。若这里返回空 List，会被上层误当成
      //   「用户删光了」，收藏夹将永久不可恢复。
      if (decoded.isNotEmpty && folders.isEmpty) return null;
      return folders;
    } catch (_) {
      // 脏数据静默回退（PRD §7.2：回退为 1 个空默认夹，不崩溃）
      return null;
    }
  }

  /// 解析旧键 `favorite_ids`（JSON 数组字符串）；非法时返回空集合
  List<int> _decodeLegacyIds(String? raw) {
    if (raw == null || raw.isEmpty) return const <int>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <int>[];
      return decoded.whereType<num>().map((item) => item.toInt()).toList();
    } catch (_) {
      return const <int>[];
    }
  }

  /// 写盘（列表按创建时间升序落库，保证重启后顺序稳定）
  Future<void> _persist(List<FavoriteFolder> folders) async {
    final prefs = await _prefsInstance();
    final sorted = List<FavoriteFolder>.of(folders)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    await prefs.setString(
      AppConstants.keyFavoriteFolders,
      jsonEncode(sorted.map((folder) => folder.toJson()).toList()),
    );
  }

  /// 一次性提交：先更新内存状态（UI 立即响应）再落盘
  Future<void> _commit(List<FavoriteFolder> folders) async {
    state = FoldersState.of(folders);
    await _persist(folders);
  }

  /// 替换单个收藏夹（其余保持原顺序）
  Future<void> _replace(FavoriteFolder updated) async {
    final next = state.folders
        .map((folder) => folder.id == updated.id ? updated : folder)
        .toList();
    await _commit(next);
  }

  /// 新建收藏夹
  ///
  /// [sentenceIds] 用于「从播放页新建并自动勾选」的场景（R-02⑤）。
  Future<FavoriteFolder> create(
    String name, {
    List<int> sentenceIds = const <int>[],
  }) async {
    final taken = state.folders.map((folder) => folder.name).toSet();
    // 用微秒时间戳 + 冲突自增保证 id 唯一（同一毫秒内连续新建也不会撞 id）
    var id = 'f${DateTime.now().microsecondsSinceEpoch}';
    var suffix = 1;
    while (state.folders.any((folder) => folder.id == id)) {
      id = 'f${DateTime.now().microsecondsSinceEpoch}_${suffix++}';
    }
    final folder = FavoriteFolder(
      id: id,
      name: FavoriteFolder.unique(name, taken),
      sentenceIds: List<int>.of(sentenceIds),
      createdAt: DateTime.now(),
    );
    await _commit(<FavoriteFolder>[...state.folders, folder]);
    return folder;
  }

  /// 重命名（重名自动追加序号，空名回落「未命名收藏夹」）
  Future<void> rename(String id, String name) async {
    final folder = state.folderOf(id);
    if (folder == null) return;
    final taken = state.folders
        .where((item) => item.id != id)
        .map((item) => item.name)
        .toSet();
    final nextName = FavoriteFolder.unique(name, taken);
    if (nextName == folder.name) return;
    await _replace(folder.copyWith(name: nextName));
  }

  /// 删除收藏夹（二次确认由 UI 负责）
  Future<void> remove(String id) async {
    final next = state.folders.where((folder) => folder.id != id).toList();
    if (next.length == state.folders.length) return;
    await _commit(next);
  }

  /// 拖拽重排夹内句子
  ///
  /// [newIndex] 采用「目标位置」语义（与 `ReorderableListView.onReorderItem`
  /// 一致：新 API 已经帮调用方修正了「移除后再插入」带来的偏移），
  /// 因此这里不再做 `newIndex > oldIndex ? -1` 的二次调整。
  Future<void> reorder(String id, int oldIndex, int newIndex) async {
    final folder = state.folderOf(id);
    if (folder == null) return;
    final ids = List<int>.of(folder.sentenceIds);
    if (oldIndex < 0 || oldIndex >= ids.length) return;

    final moved = ids.removeAt(oldIndex);
    ids.insert(newIndex.clamp(0, ids.length), moved);
    await _replace(folder.copyWith(sentenceIds: ids));
  }

  /// 一键重排：返回**重排前**的顺序供撤销（R-04④）
  Future<List<int>> sortBy(String id, SortMode mode) async {
    final folder = state.folderOf(id);
    if (folder == null) return const <int>[];
    final oldOrder = List<int>.of(folder.sentenceIds);
    final levelOf = <int, int>{
      for (final sentence in ref.read(sentenceListProvider).sentences)
        sentence.blueBookOrder: sentence.levelOrder,
    };
    final ids = List<int>.of(oldOrder)
      ..sort((a, b) {
        if (mode == SortMode.level) {
          final compared = (levelOf[a] ?? -1).compareTo(levelOf[b] ?? -1);
          if (compared != 0) return compared;
        }
        return a.compareTo(b);
      });
    await _replace(folder.copyWith(sentenceIds: ids));
    return oldOrder;
  }

  /// 撤销一键重排：把顺序恢复为 [oldOrder]
  Future<void> restoreOrder(String id, List<int> oldOrder) async {
    final folder = state.folderOf(id);
    if (folder == null) return;
    await _replace(folder.copyWith(sentenceIds: List<int>.of(oldOrder)));
  }

  /// 把句子追加到夹末尾（已存在则不重复）
  Future<void> addSentence(String folderId, int order) async {
    final folder = state.folderOf(folderId);
    if (folder == null) return;
    if (folder.sentenceIds.contains(order)) return;
    await _replace(
      folder.copyWith(sentenceIds: <int>[...folder.sentenceIds, order]),
    );
  }

  /// 从句中移出
  Future<void> removeSentence(String folderId, int order) async {
    final folder = state.folderOf(folderId);
    if (folder == null) return;
    final ids = List<int>.of(folder.sentenceIds)..remove(order);
    await _replace(folder.copyWith(sentenceIds: ids));
  }

  /// 勾选切换（BottomSheet 复选使用）
  Future<void> toggleSentence(String folderId, int order) async {
    final folder = state.folderOf(folderId);
    if (folder == null) return;
    if (folder.sentenceIds.contains(order)) {
      await removeSentence(folderId, order);
    } else {
      await addSentence(folderId, order);
    }
  }

  /// 句子是否属于任一收藏夹（星标实心判定）
  bool isInAnyFolder(int order) => state.allOrders.contains(order);
}

/// 收藏夹 Provider（不使用 autoDispose，切页不重复读盘）
final favoritesProvider =
    NotifierProvider<FoldersNotifier, FoldersState>(FoldersNotifier.new);

/// 某个收藏夹内的有序句子（播放列表与夹详情页的共同数据源）
///
/// 顺序严格按 [FavoriteFolder.sentenceIds]，并过滤掉数据集中已不存在的
/// `blueBookOrder`（句子被下架）—— 索引口径必须与播放器一致，
/// 因此过滤只能在这里做一次。
final folderSentencesProvider = Provider.family<List<Sentence>, String>((
  ref,
  folderId,
) {
  final folder = ref.watch(
    favoritesProvider.select((state) => state.folderOf(folderId)),
  );
  final sentences = ref.watch(
    sentenceListProvider.select((state) => state.sentences),
  );
  if (folder == null || folder.sentenceIds.isEmpty || sentences.isEmpty) {
    return const <Sentence>[];
  }
  final byOrder = <int, Sentence>{
    for (final sentence in sentences) sentence.blueBookOrder: sentence,
  };
  final result = <Sentence>[];
  for (final order in folder.sentenceIds) {
    final sentence = byOrder[order];
    if (sentence != null) result.add(sentence);
  }
  return result;
});

/// 已收藏句子的并集（列表/播放页星标判定，避免整表重建）
final favoritedOrdersProvider = Provider<Set<int>>((ref) {
  return ref.watch(favoritesProvider.select((state) => state.allOrders));
});
