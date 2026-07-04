import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../data/models/sentence_model.dart';
import '../data/repositories/sentence_repository.dart';

/// 句子列表状态（不可变）
class SentenceListState {
  /// 原始句子数据（未排序）
  final List<Sentence> sentences;

  /// 排序后的句子列表（用于 UI 展示和播放导航）
  final List<Sentence> sortedSentences;

  /// 当前排序模式
  final SortMode sortMode;

  /// 是否正在加载
  final bool isLoading;

  /// 错误信息（加载失败时）
  final String? errorMessage;

  const SentenceListState({
    this.sentences = const [],
    this.sortedSentences = const [],
    this.sortMode = SortMode.blueBook,
    this.isLoading = false,
    this.errorMessage,
  });

  SentenceListState copyWith({
    List<Sentence>? sentences,
    List<Sentence>? sortedSentences,
    SortMode? sortMode,
    bool? isLoading,
    String? errorMessage,
  }) {
    return SentenceListState(
      sentences: sentences ?? this.sentences,
      sortedSentences: sortedSentences ?? this.sortedSentences,
      sortMode: sortMode ?? this.sortMode,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

/// SentenceRepository Provider
final sentenceRepositoryProvider = Provider<SentenceRepository>((ref) {
  return SentenceRepository();
});

/// 句子列表状态管理
///
/// 负责从 Repository 加载句子数据，管理排序模式。
/// 默认按小蓝本顺序排序。
class SentenceListNotifier extends Notifier<SentenceListState> {
  @override
  SentenceListState build() {
    // 启动时异步加载数据并恢复排序模式
    _loadDataWithSortMode();
    return const SentenceListState(isLoading: true);
  }

  /// 从 Repository 加载句子数据，并恢复上次保存的排序模式
  Future<void> _loadDataWithSortMode() async {
    // 先从 SharedPreferences 加载排序模式
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(AppConstants.keySortMode);
    final sortMode = savedMode == 'level' ? SortMode.level : SortMode.blueBook;

    try {
      final repository = ref.read(sentenceRepositoryProvider);
      final sentences = await repository.loadSentences();
      final sorted = _sortSentences(sentences, sortMode);
      state = SentenceListState(
        sentences: sentences,
        sortedSentences: sorted,
        sortMode: sortMode,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: '数据加载失败: $e',
      );
    }
  }

  /// 切换排序模式
  void setSortMode(SortMode mode) {
    if (mode == state.sortMode) return;
    final sorted = _sortSentences(state.sentences, mode);
    state = state.copyWith(sortMode: mode, sortedSentences: sorted);
    // 持久化排序模式
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString(
        AppConstants.keySortMode,
        mode == SortMode.level ? 'level' : 'blueBook',
      );
    });
  }

  /// 按指定模式排序句子列表
  List<Sentence> _sortSentences(List<Sentence> sentences, SortMode mode) {
    final sorted = List<Sentence>.from(sentences);
    switch (mode) {
      case SortMode.blueBook:
        sorted.sort((a, b) => a.blueBookOrder.compareTo(b.blueBookOrder));
      case SortMode.level:
        sorted.sort((a, b) => a.levelOrder.compareTo(b.levelOrder));
    }
    return sorted;
  }
}

/// 句子列表 Provider
final sentenceListProvider =
    NotifierProvider<SentenceListNotifier, SentenceListState>(SentenceListNotifier.new);
