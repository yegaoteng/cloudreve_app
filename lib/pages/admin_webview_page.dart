import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/fixed_site.dart';
import '../models/site.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';

/// 管理面板：直接承载官方网页端 `/admin/home`。
///
/// 这里不加任何原生标题栏、按钮或配色层，整屏交给官方前端自己绘制，
/// UI、颜色、布局与在浏览器打开原版 Cloudreve 后台完全一致；App 的
/// 自定义背景图也不会透进来。登录态沿用 WebFileViewer 的同源注入方案：
/// 先在站点域下写 `cloudreve_session` 到 localStorage，再跳到后台地址。
class AdminWebViewPage extends ConsumerStatefulWidget {
  const AdminWebViewPage({super.key});

  @override
  ConsumerState<AdminWebViewPage> createState() => _AdminWebViewPageState();
}

class _AdminWebViewPageState extends ConsumerState<AdminWebViewPage> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;
  bool _started = false;
  String? _targetUrl;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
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

  Site? get _site => ref.read(currentSiteProvider);

  String get _baseUrl => _site?.baseUrl ?? fixedSiteUrl;

  String get _adminUrl =>
      Uri.parse(_baseUrl).replace(path: '/admin/home').toString();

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
            if (token.accessExpires != null)
              'access_expires': token.accessExpires,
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
    try {
      final target = _adminUrl;
      _targetUrl = target;
      final session = _sessionJson(ref.read(authProvider));
      if (session.isNotEmpty) {
        await _controller.loadHtmlString(
          _bootstrapHtml(target, session),
          baseUrl: '$_baseUrl/',
        );
      } else {
        await _controller.loadRequest(Uri.parse(target));
      }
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
    if (_started) {
      final session = _sessionJson(ref.read(authProvider));
      if (session.isNotEmpty && _targetUrl != null) {
        _controller.loadHtmlString(
          _bootstrapHtml(_targetUrl!, session),
          baseUrl: '$_baseUrl/',
        );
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
    // 只用 App 当前的亮/暗底色垫在加载瞬间，页面内容完全由官方前端绘制。
    final base = Theme.of(context).colorScheme.surface;
    return Scaffold(
      backgroundColor: base,
      body: SafeArea(
        child: ColoredBox(
          color: base,
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_loading) const Center(child: CircularProgressIndicator()),
              if (_error != null && !_loading)
                Positioned.fill(
                  child: ColoredBox(
                    color: base,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(l10n.t('加载失败：{error}',
                                args: {'error': _error!})),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _reload,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: Text(l10n.t('重新加载')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
