import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/site.dart';
import '../../models/user.dart';
import '../../providers/api_provider.dart';
import '../../providers/settings_provider.dart';

/// 头像版本号：上传 / 移除头像后自增，强制所有头像重新取图（等效官方
/// `cacheKey` / `?nocache=1&key=...`）。
final ValueNotifier<int> avatarRevision = ValueNotifier<int>(0);

/// 用户头像地址（官方 `ApiPrefix + /user/avatar/{id}`）。
String? userAvatarUrl(Site? site, User? user) {
  final avatar = user?.avatar ?? '';
  if (avatar.isEmpty || site == null || user == null) return null;
  return '${site.apiBase}/user/avatar/${Uri.encodeComponent(user.id)}';
}

/// 昵称首字：用 rune 取完整字符，避免 emoji 开头时 UTF-16 半代理项显示成 ◆?。
String _initial(String name) {
  if (name.isEmpty) return '?';
  final runes = name.runes;
  if (runes.isEmpty) return '?';
  return String.fromCharCode(runes.first).toUpperCase();
}

/// 头像字节缓存（避免每次重建都发请求），key 含站点、用户与版本号。
final Map<String, Uint8List?> _avatarCache = {};

/// 右上角 / 个人设置里的用户头像。
///
/// 头像通过 [CloudreveApi.getUserAvatarBytes] 取字节（鉴权与 TLS 与主请求
/// 一致），成功显示图片，失败或没有头像时回退昵称首字；全程不会出现空白
/// 或坏图占位。
class UserAvatar extends ConsumerStatefulWidget {
  final User? user;
  final VoidCallback? onTap;
  final double radius;

  const UserAvatar({
    super.key,
    required this.user,
    this.onTap,
    this.radius = 16,
  });

  @override
  ConsumerState<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends ConsumerState<UserAvatar> {
  Uint8List? _bytes;
  String _cacheKey = '';

  @override
  void initState() {
    super.initState();
    avatarRevision.addListener(_onRevision);
    _load();
  }

  @override
  void didUpdateWidget(covariant UserAvatar old) {
    super.didUpdateWidget(old);
    if (old.user?.id != widget.user?.id ||
        old.user?.avatar != widget.user?.avatar) {
      _load();
    }
  }

  @override
  void dispose() {
    avatarRevision.removeListener(_onRevision);
    super.dispose();
  }

  void _onRevision() => _load();

  String _key() {
    final site = ref.read(currentSiteProvider);
    return '${site?.normalizedBaseUrl ?? ''}|${widget.user?.id ?? ''}|'
        '${avatarRevision.value}';
  }

  Future<void> _load() async {
    final user = widget.user;
    final avatar = user?.avatar ?? '';
    final key = _key();
    _cacheKey = key;
    if (avatar.isEmpty || user == null) {
      if (mounted) setState(() => _bytes = null);
      return;
    }
    if (_avatarCache.containsKey(key)) {
      if (mounted) setState(() => _bytes = _avatarCache[key]);
      return;
    }
    try {
      final bytes = await ref
          .read(apiProvider)
          .getUserAvatarBytes(user.id, noCache: avatarRevision.value > 0);
      _avatarCache[key] = bytes;
      if (mounted && _cacheKey == key) setState(() => _bytes = bytes);
    } catch (_) {
      _avatarCache[key] = null;
      if (mounted && _cacheKey == key) setState(() => _bytes = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user?.nickname ?? '';
    final bytes = _bytes;
    return InkWell(
      onTap: widget.onTap,
      customBorder: const CircleBorder(),
      child: CircleAvatar(
        radius: widget.radius,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundImage: bytes == null || bytes.isEmpty
            ? null
            : MemoryImage(bytes),
        onForegroundImageError: bytes == null ? null : (_, __) {},
        child: Text(
          _initial(name),
          style: TextStyle(
              fontSize: widget.radius * 0.9,
              fontWeight: FontWeight.bold,
              color: Colors.white),
        ),
      ),
    );
  }
}

/// 头像来源的友好文案（官方 `file` / `gravatar` 两种取值）。
String avatarStatusLabel(String? avatar) {
  switch (avatar) {
    case 'file':
      return '已上传自定义头像';
    case 'gravatar':
      return 'Gravatar 头像';
    default:
      return '未设置头像';
  }
}
