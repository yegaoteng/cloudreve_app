import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../core/network/cloudreve_api.dart';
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
  });

  FileItem? get current =>
      index >= 0 && index < playlist.length ? playlist[index] : null;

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
      );
}

/// 顶部音乐播放器控制台的全局状态与播放引擎。
class MusicController extends Notifier<MusicState> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];
  final List<int> _history = [];
  CloudreveApi? _apiOverride;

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
    _subs.add(_player.playingStream
        .listen((p) => state = state.copyWith(playing: p)));
    _player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed) _onEnded();
    });
    return const MusicState();
  }

  CloudreveApi get _api => _apiOverride ?? ref.read(apiProvider);

  set api(CloudreveApi value) => _apiOverride = value;

  /// 官方 MusicPlayer：打开时自动播放并弹出控制台。
  Future<void> play(List<FileItem> files, int startIndex) async {
    _history.clear();
    state = state.copyWith(playlist: files, clearError: true);
    await _player.setVolume(state.volume);
    await _player.setSpeed(state.speed);
    await _playIndex(startIndex);
  }

  Future<void> _playIndex(int index) async {
    final files = state.playlist;
    if (index < 0 || index >= files.length) return;
    state = state.copyWith(index: index, loading: true, clearError: true);
    try {
      final url = await _api.getFileEntityUrl(files[index].path);
      await _player.setUrl(url);
      await _player.setVolume(state.volume);
      await _player.setSpeed(state.speed);
      await _player.seek(Duration.zero);
      await _player.play();
      state = state.copyWith(loading: false);
    } catch (e) {
      state = state.copyWith(loading: false, error: '$e');
    }
  }

  void toggle() {
    if (state.playing) {
      _player.pause();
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
    await _player.stop();
    state = const MusicState();
  }
}

final musicProvider =
    NotifierProvider<MusicController, MusicState>(MusicController.new);
