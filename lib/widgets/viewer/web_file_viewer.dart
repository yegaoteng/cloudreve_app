import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/i18n/app_localizations.dart';
import '../../core/network/cloudreve_api.dart';
import '../../core/network/fixed_site.dart';
import '../../models/file_item.dart';
import '../../models/user.dart';
import '../../models/viewer.dart';
import '../../providers/api_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';
import '../../core/theme/app_colors.dart';

/// 通用文件应用预览页：承载 Cloudreve 原版能打开的各类文件。
///
/// 官方前端 `src/redux/thunks/filemanager.ts` 的 `checkOpenViewerQuery` 支持
/// 通过 `?viewer=&open=&size=&path=` 直接进入某个 viewer；登录态保存在
/// localStorage 的 `cloudreve_session`（src/session/index.ts）。这里先用与
/// 站点同源的 HTML 注入会话，再跳到该地址，等于让官方前端自己渲染 viewer。
///
/// custom / wopi 类型不走官方前端：按官方 `openCustomViewer` / `openWopiViewer`
/// 的逻辑取实体直链或 WOPI src 后直接加载。
class WebFileViewer extends ConsumerStatefulWidget {
  final SiteViewer viewer;
  final FileItem file;
  final CloudreveApi? api;

  const WebFileViewer({
    super.key,
    required this.viewer,
    required this.file,
    this.api,
  });

  @override
  ConsumerState<WebFileViewer> createState() => _WebFileViewerState();
}

class _WebFileViewerState extends ConsumerState<WebFileViewer> {
  late final WebViewController _controller;
  String? _error;
  bool _loading = true;
  bool _started = false;
  String? _targetUrl;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame != true) return;
            if (mounted) {
              setState(() {
                _error = '${error.errorCode} ${error.description}';
                _loading = false;
              });
            }
          },
        ),
      );
    _start();
  }

  CloudreveApi get _api => widget.api ?? ref.read(apiProvider);

  String get _displayName {
    final name = widget.viewer.displayName;
    if (name.isEmpty || name.startsWith('fileManager.')) return widget.viewer.id;
    return name;
  }

  /// 官方 custom viewer 的变量替换（src/redux/thunks/viewer.ts）。
  String _expandVars(String template, String src, User? user) {
    final vars = <String, String>{
      'src': Uri.encodeComponent(src),
      'src_raw': src,
      'src_raw_base64': base64Encode(utf8.encode(src)),
      'name': Uri.encodeComponent(widget.file.name),
      'version': '',
      'id': widget.file.id,
      'user_id': user?.id ?? '',
      'user_display_name': Uri.encodeComponent(user?.nickname ?? ''),
      'theme': Theme.of(context).brightness == Brightness.dark ? 'dark' : 'light',
      'dark': Theme.of(context).brightness == Brightness.dark ? '1' : '0',
    };
    var result = template;
    vars.forEach((key, value) {
      result = result.replaceAll('{\$$key}', value);
    });
    return result;
  }

  /// 构造官方前端 viewer 页面地址。
  String _officialViewerUrl(User? user) {
    final parent = _parentUri(widget.file.path);
    final query = <String, String>{
      'path': parent,
      'viewer': widget.viewer.id,
      'open': widget.file.id,
      'size': '${widget.file.size}',
      if (user != null) 'user_hint': user.id,
    };
    return Uri.parse(ref.read(currentSiteProvider)?.baseUrl ?? fixedSiteUrl)
        .replace(
      path: '/',
      queryParameters: query,
    ).toString();
  }

  /// 取文件所在目录 URI（官方 CrUri.parent()）。
  String _parentUri(String path) {
    var uri = path;
    final idx = uri.lastIndexOf('/');
    if (idx > 0) uri = uri.substring(0, idx);
    // cloudreve://my 这类根 URI 没有尾斜杠时保留原样。
    if (uri.startsWith('cloudreve://') && !uri.contains('/', 12)) {
      return uri;
    }
    return uri.isEmpty ? 'cloudreve://my' : uri;
  }

  /// 官方 session 状态：{current, sessions, anonymousSettings}。
  String _sessionJson(AuthState auth) {
    final token = auth.token;
    final user = auth.user;
    if (token == null) return '';
    final state = {
      'current': user?.id ?? '',
      'sessions': {
        user?.id ?? '': {
          if (user != null) 'user': user.toJson(),
          'token': {
            'access_token': token.accessToken,
            'refresh_token': token.refreshToken,
            if (token.accessExpires != null) 'access_expires': token.accessExpires,
            if (token.refreshExpires != null)
              'refresh_expires': token.refreshExpires,
          },
          'settings': <String, dynamic>{},
        },
      },
      'anonymousSettings': <String, dynamic>{},
    };
    return jsonEncode(state);
  }

  /// 用与站点同源的空白页写入 localStorage 再跳转，确保官方前端启动即已登录。
  String _bootstrapHtml(String target, String sessionJson) {
    final targetJson = jsonEncode(target);
    final session = jsonEncode(sessionJson);
    return '''
<!DOCTYPE html><html><head><meta charset="utf-8"></head><body>
<script>
  try { localStorage.setItem('cloudreve_session', $session); } catch (e) {}
  window.location.replace($targetJson);
</script>
</body></html>
''';
  }

  Future<void> _start() async {
    final l10n = AppLocalizations.of(context);
    try {
      String target;
      if (widget.viewer.isCustom) {
        final src = await _api.getFileEntityUrl(widget.file.path);
        target = _expandVars(
            widget.viewer.url ?? '', src, ref.read(authProvider).user);
        if (target.isEmpty) throw l10n.t('该应用未配置打开地址');
      } else if (widget.viewer.isWopi) {
        final src = await _api.createViewerSession(
            uri: widget.file.path, viewerId: widget.viewer.id);
        if (src == null) throw l10n.t('无法创建预览会话');
        target = src;
      } else {
        final auth = ref.read(authProvider);
        target = _officialViewerUrl(auth.user);
        _targetUrl = target;
        final session = _sessionJson(auth);
        if (session.isNotEmpty) {
          await _controller.loadHtmlString(
            _bootstrapHtml(target, session),
            baseUrl: '${ref.read(currentSiteProvider)?.baseUrl ?? fixedSiteUrl}/',
          );
          _started = true;
          return;
        }
      }
      _targetUrl = target;
      await _controller.loadRequest(Uri.parse(target));
      _started = true;
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  void _reload() {
    setState(() {
      _error = null;
      _loading = true;
    });
    if (_started && _targetUrl != null) {
      if (widget.viewer.isBuiltin) {
        final session = _sessionJson(ref.read(authProvider));
        _controller.loadHtmlString(_bootstrapHtml(_targetUrl!, session),
            baseUrl: '${ref.read(currentSiteProvider)?.baseUrl ?? fixedSiteUrl}/');
      } else {
        _controller.reload();
      }
    } else {
      _start();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.file.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15)),
            Text(_displayName,
                style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.t('刷新'),
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: _reload,
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            const Center(child: CircularProgressIndicator()),
          if (_error != null && !_loading)
            Positioned.fill(
              child: Container(
                color: Theme.of(context).colorScheme.surface,
                alignment: Alignment.center,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.error_outline,
                          size: 36, color: Theme.of(context).colorScheme.error),
                      const SizedBox(height: 12),
                      Text(l10n.t('预览加载失败：{error}',
                          args: {'error': _error!}),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _reload,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: Text(l10n.t('重新加载')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
