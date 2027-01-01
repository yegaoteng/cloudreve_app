import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:just_audio/just_audio.dart';

import 'dart:io';

import '../core/network/cloudreve_api.dart';
import '../core/storage/media_cache.dart';
import '../models/file_item.dart';
import 'api_provider.dart';

/// 与官方 LoopMode（src/component/Viewers/MusicPlayer/MusicPlayer.tsx）一致。
enum MusicLoopMode { listRepeat, singleRepeat, shuffle, playOnce }

class MusicState {
  final List<FileItem> playlist;
  final int index;
  final bool playing;
  final Duration position;
  final Duration duration;
  final double volume;
  final double speed;
  final MusicLoopMode loopMode;
  final String? error;
  final bool loading;

  /// 当前曲目已自动重试的次数。
  final int retryCount;

  /// 最多自动重试次数（连接失败时）。
  static const int maxRetries = 3;

  const MusicState({
    this.playlist = const [],
    this.index = -1,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 0.2,
    this.speed = 1.0,
    this.loopMode = MusicLoopMode.listRepeat,
    this.error,
    this.loading = false,
    this.retryCount = 0,
  });

  FileItem? get current =>
      index >= 0 && index < playlist.length ? playlist[index] : null;

  /// 是否存在播放会话（播放中或暂停中，控制台图标据此显示）。
  bool get hasSession => playlist.isNotEmpty && index >= 0;

  MusicState copyWith({
    List<FileItem>? playlist,
    int? index,
    bool? playing,
    Duration? position,
    Duration? duration,
    double? volume,
    double? speed,
    MusicLoopMode? loopMode,
    String? error,
    bool? loading,
    int? retryCount,
    bool clearError = false,
  }) =>
      MusicState(
        playlist: playlist ?? this.playlist,
        index: index ?? this.index,
        playing: playing ?? this.playing,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        volume: volume ?? this.volume,
        speed: speed ?? this.speed,
        loopMode: loopMode ?? this.loopMode,
        error: clearError ? null : (error ?? this.error),
        loading: loading ?? this.loading,
        retryCount: retryCount ?? this.retryCount,
      );
}

/// 顶部音乐播放器控制台的全局状态与播放引擎。
class MusicController extends Notifier<MusicState> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];
  final List<int> _history = [];
  CloudreveApi? _apiOverride;

  /// 每次换曲递增，用来丢弃过期的重试链。
  int _generation = 0;

  @override
  MusicState build() {
    ref.onDispose(() {
      for (final s in _subs) {
        s.cancel();
      }
      _player.dispose();
    });
    _subs.add(_player.positionStream
        .listen((p) => state = state.copyWith(position: p)));
    _subs.add(_player.durationStream
        .listen((d) => state = state.copyWith(duration: d ?? Duration.zero)));
    _subs.add(_player.playingStream.listen((p) {
      // 真正开始播放时立刻停掉加载转圈。
      state = state.copyWith(
        playing: p,
        loading: p ? false : state.loading,
      );
    }));
    // 已经缓冲了开头一部分就停转圈，不必等到整首加载完。
    _subs.add(_player.bufferedPositionStream.listen((buffered) {
      if (state.loading && state.hasSession && buffered > Duration.zero) {
        state = state.copyWith(loading: false, clearError: true);
      }
    }));
    _subs.add(_player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) _onEnded();
      // ready 表示已加载足够可播放，同样结束加载态。
      if (s == ProcessingState.ready && state.loading && state.hasSession) {
        state = state.copyWith(loading: false, clearError: true);
      }
    }));
    // 播放中音源失效：processingState 回到 idle 时自动重连当前曲目。
    _subs.add(_player.processingStateStream.listen((s) {
      if (s == ProcessingState.idle && !state.loading && state.hasSession &&
          state.index >= 0) {
        _attemptPlay(state.index, 0, _generation);
      }
    }));
    return const MusicState();
  }

  CloudreveApi get _api => _apiOverride ?? ref.read(apiProvider);

  set api(CloudreveApi value) => _apiOverride = value;

  /// 开始一段播放会话：先把控制台置于"加载中"，再取直链并播放。
  /// 调用方会先弹出控制台，因此这里不触碰界面。
  Future<void> play(List<FileItem> files, int startIndex) {
    _history.clear();
    _generation++;
    state = state.copyWith(
      playlist: files,
      index: startIndex.clamp(0, max(0, files.length - 1)),
      playing: false,
      loading: true,
      retryCount: 0,
      clearError: true,
    );
    _player.setVolume(state.volume);
    _player.setSpeed(state.speed);
    return _attemptPlay(state.index, 0, _generation);
  }

  /// 取直链 → 加载 → 播放；失败自动重试，最多 [MusicState.maxRetries] 次。
  Future<void> _attemptPlay(int index, int attempt, int generation) async {
    final files = state.playlist;
    if (index < 0 || index >= files.length) return;
    if (generation != _generation) return;
    state = state.copyWith(
      index: index,
      loading: true,
      retryCount: attempt,
      error: attempt == 0 ? null : '连接失败，正在重试（$attempt/${MusicState.maxRetries}）',
      clearError: attempt == 0,
    );
    try {
      final path = files[index].path;
      final cacheKey = path;
      final cached = await MediaCache.file(musicCacheFolder, cacheKey);
      if (await cached.exists() && await cached.length() > 0) {
        if (generation != _generation) return;
        await _player.setFilePath(cached.path);
      } else {
        final url = await _api.getFileEntityUrl(path);
        if (generation != _generation) return;
        await _player.setUrl(url);
        // 后台把整首歌缓存下来，下次打开直接走本地文件。
        unawaited(_cacheSong(url, cacheKey));
      }
      await _player.setVolume(state.volume);
      await _player.setSpeed(state.speed);
      await _player.seek(Duration.zero);
      if (generation != _generation) return;
      await _player.play();
      if (generation != _generation) return;
      state = state.copyWith(loading: false, retryCount: 0, clearError: true);
    } catch (e) {
      if (generation != _generation) return;
      if (attempt + 1 < MusicState.maxRetries) {
        state = state.copyWith(
          loading: true,
          retryCount: attempt + 1,
          error: '连接失败，正在重试（${attempt + 1}/${MusicState.maxRetries}）',
        );
        await Future.delayed(Duration(milliseconds: 800 * (attempt + 1)));
        if (generation == _generation) {
          await _attemptPlay(index, attempt + 1, generation);
        }
      } else {
        state = state.copyWith(
          loading: false,
          playing: false,
          error: '连接失败，已重试 ${MusicState.maxRetries} 次',
        );
      }
    }
  }

  /// 后台缓存整曲（不阻塞当前播放，失败静默）。
  Future<void> _cacheSong(String url, String key) async {
    try {
      final response = await _api.dio.get<List<int>>(
        url,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      if (data != null && data.isNotEmpty) {
        await MediaCache.write(musicCacheFolder, key, data);
      }
    } catch (_) {}
  }

  /// 控制台上的手动重试。
  Future<void> retry() => _attemptPlay(state.index, 0, _generation);

  void toggle() {
    if (state.loading) return;
    if (state.playing) {
      _player.pause();
    } else if (state.error != null) {
      retry();
    } else {
      _player.play();
    }
  }

  void _loopProceed(bool isNext) {
    final n = state.playlist.length;
    if (n == 0) return;
    final i = state.index < 0 ? 0 : state.index;
    switch (state.loopMode) {
      case MusicLoopMode.listRepeat:
      case MusicLoopMode.playOnce:
        _playIndex(isNext ? (i + 1) % n : (i - 1 + n) % n);
        break;
      case MusicLoopMode.singleRepeat:
        _playIndex(i);
        break;
      case MusicLoopMode.shuffle:
        if (isNext) {
          _history.add(i);
          _playIndex(Random().nextInt(n));
        } else {
          final last = _history.isNotEmpty ? _history.removeLast() : i;
          _playIndex(last);
        }
        break;
    }
  }

  Future<void> _playIndex(int index) {
    _generation++;
    state = state.copyWith(playing: false, loading: true, clearError: true);
    return _attemptPlay(index, 0, _generation);
  }

  /// 手动切歌：单曲循环时手动操作仍按列表顺序走。
  void navigate(bool isNext) {
    final n = state.playlist.length;
    if (n == 0) return;
    if (state.loopMode == MusicLoopMode.singleRepeat) {
      final i = state.index < 0 ? 0 : state.index;
      _playIndex(isNext ? (i + 1) % n : (i - 1 + n) % n);
    } else {
      _loopProceed(isNext);
    }
  }

  void _onEnded() {
    if (state.loopMode != MusicLoopMode.playOnce) _loopProceed(true);
  }

  void seek(Duration position) => _player.seek(position);

  void setVolume(double value) {
    _player.setVolume(value);
    state = state.copyWith(volume: value);
  }

  void setSpeed(double value) {
    _player.setSpeed(value);
    state = state.copyWith(speed: value);
  }

  void nextLoopMode() {
    final next = (state.loopMode.index + 1) % MusicLoopMode.values.length;
    state = state.copyWith(loopMode: MusicLoopMode.values[next]);
  }

  void setLoopMode(MusicLoopMode mode) =>
      state = state.copyWith(loopMode: mode);

  void playAt(int index) => _playIndex(index);

  Future<void> stop() async {
    _generation++;
    await _player.stop();
    state = const MusicState();
  }
}

final musicProvider =
    NotifierProvider<MusicController, MusicState>(MusicController.new);
