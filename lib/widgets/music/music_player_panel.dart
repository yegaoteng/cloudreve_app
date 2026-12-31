import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_localizations.dart';
import '../../models/file_item.dart';
import '../../providers/music_provider.dart';
import '../file/file_thumbnail.dart';

/// 同一时间只允许一个控制台，避免播放时重复弹出叠加两层。
bool _panelOpen = false;

/// 从顶部展开的音乐播放器控制台（幂等）。
///
/// 布局对齐官方 PlayerPopup.tsx：封面 + 曲目/艺术家/专辑、进度条、
/// 循环模式 / 上一首 / 播放暂停 / 下一首 / 播放列表、音量与倍速。
Future<void> showMusicPlayerPanel(BuildContext context) {
  if (_panelOpen) return Future.value();
  _panelOpen = true;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Music player',
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, _) => Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, -0.4),
              end: Offset.zero,
            ).animate(CurvedAnimation(
                parent: animation, curve: Curves.easeOutCubic)),
            child: const Material(
              color: Colors.transparent,
              child: _MusicPanel(),
            ),
          ),
        ),
      ),
    ),
  ).whenComplete(() => _panelOpen = false);
}

class _MusicPanel extends ConsumerWidget {
  const _MusicPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(musicProvider);
    final ctrl = ref.read(musicProvider.notifier);
    final file = state.current;
    final meta = file?.metadata ?? const {};
    final title = '${meta['music:title'] ?? file?.name ?? ''}';
    final artist = '${meta['music:artist'] ?? ''}';
    final album = '${meta['music:album'] ?? ''}';
    final total = state.duration.inSeconds;
    final current = state.position.inSeconds.clamp(0, total > 0 ? total : 0);

    return Container(
      width: 343,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF268E), Color(0xFFFF694F)],
        ),
        boxShadow: const [BoxShadow(blurRadius: 16, color: Colors.black26)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.black54
              : Colors.white38,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    color: Colors.black12,
                    alignment: Alignment.center,
                    child: file == null
                        ? const Icon(Icons.music_note, size: 34)
                        : FileThumbnail(file: file, size: 76, fill: true),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (artist.isNotEmpty)
                          Text(artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11)),
                        Text(title.isEmpty ? '--' : title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.bold)),
                        if (album.isNotEmpty)
                          Text(album,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12)),
                        if (state.error != null)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (state.loading)
                                const SizedBox(
                                    width: 10,
                                    height: 10,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 1.5)),
                              if (state.loading) const SizedBox(width: 5),
                              Flexible(
                                child: Text(state.error!,
                                    maxLines: 2,
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error)),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.t('关闭'),
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Slider(
                value: current.toDouble(),
                min: 0,
                max: (total > 0 ? total : 1).toDouble(),
                onChanged: (v) => ctrl.seek(Duration(seconds: v.toInt())),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_fmt(current), style: const TextStyle(fontSize: 10)),
                  Text('- ${_fmt((total - current).clamp(0, total))}',
                      style: const TextStyle(fontSize: 10)),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: l10n.t('循环模式'),
                    icon: Icon(_loopIcon(state.loopMode)),
                    onPressed: ctrl.nextLoopMode,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.t('上一首'),
                        icon: const Icon(Icons.fast_rewind),
                        onPressed: () => ctrl.navigate(false),
                      ),
                      // 加载中：暂停按钮位置显示转圈动画，加载好再播放。
                      state.loading
                          ? SizedBox(
                              width: 44,
                              height: 44,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  const CircularProgressIndicator(
                                      strokeWidth: 3),
                                  Icon(Icons.pause,
                                      size: 16,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withAlpha(140)),
                                ],
                              ),
                            )
                          : IconButton(
                              tooltip: state.error != null
                                  ? l10n.t('重新连接')
                                  : (state.playing
                                      ? l10n.t('暂停')
                                      : l10n.t('播放')),
                              icon: Icon(
                                state.error != null
                                    ? Icons.refresh
                                    : (state.playing
                                        ? Icons.pause_circle_filled
                                        : Icons.play_circle_filled),
                                size: 44,
                              ),
                              onPressed: ctrl.toggle,
                            ),
                      IconButton(
                        tooltip: l10n.t('下一首'),
                        icon: const Icon(Icons.fast_forward),
                        onPressed: () => ctrl.navigate(true),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: l10n.t('播放列表'),
                    icon: const Icon(Icons.playlist_play),
                    onPressed: () => _showPlaylist(context, ref),
                  ),
                ],
              ),
              Row(
                children: [
                  const Icon(Icons.volume_down, size: 16),
                  Expanded(
                    child: Slider(
                      value: state.volume,
                      onChanged: ctrl.setVolume,
                    ),
                  ),
                  const Icon(Icons.volume_up, size: 16),
                  const SizedBox(width: 8),
                  DropdownButton<double>(
                    value: state.speed,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: 0.75, child: Text('0.75x')),
                      DropdownMenuItem(value: 1.0, child: Text('1x')),
                      DropdownMenuItem(value: 1.25, child: Text('1.25x')),
                      DropdownMenuItem(value: 1.5, child: Text('1.5x')),
                      DropdownMenuItem(value: 2.0, child: Text('2x')),
                    ],
                    onChanged: (v) => ctrl.setSpeed(v ?? 1.0),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _loopIcon(MusicLoopMode mode) {
    switch (mode) {
      case MusicLoopMode.listRepeat:
        return Icons.repeat;
      case MusicLoopMode.singleRepeat:
        return Icons.repeat_one;
      case MusicLoopMode.shuffle:
        return Icons.shuffle;
      case MusicLoopMode.playOnce:
        return Icons.repeat_on_outlined;
    }
  }

  String _fmt(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  void _showPlaylist(BuildContext context, WidgetRef ref) {
    final state = ref.read(musicProvider);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(AppLocalizations.of(sheet).t('播放列表'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            ...List.generate(state.playlist.length, (i) {
              final FileItem f = state.playlist[i];
              return ListTile(
                dense: true,
                selected: i == state.index,
                leading: Icon(i == state.index
                    ? Icons.music_note
                    : Icons.music_note_outlined),
                title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () {
                  ref.read(musicProvider.notifier).playAt(i);
                  Navigator.of(sheet).pop();
                },
              );
            }),
          ],
        ),
      ),
    );
  }
}
