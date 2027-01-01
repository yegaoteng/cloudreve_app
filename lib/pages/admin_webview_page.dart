import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/i18n/app_localizations.dart';
import '../core/network/fixed_site.dart';
import '../core/theme/app_colors.dart';
import '../models/site.dart';
import '../providers/auth_provider.dart';
import '../providers/settings_provider.dart';

/// 管理面板：直接承载官方网页端 `/admin/home`。
///
/// 不再维护一套原生管理面板——网页端的分区、文案、表单、配置项由官方
/// 前端自己渲染，升级服务端时布局天然一致。登录态沿用 WebFileViewer 的
/// 同源注入方案：先在站点域下写 `cloudreve_session` 到 localStorage，
/// 再跳到管理面板地址。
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
      ..setBackgroundColor(Colors.transparent)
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
    return Scaffold(
      backgroundColor: context.appColors.contentBg,
      appBar: AppBar(
        backgroundColor: context.appColors.headerBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(l10n.t('管理面板'),
            style: TextStyle(color: context.appColors.textPrimary)),
        actions: [
          IconButton(
            tooltip: l10n.t('刷新'),
            icon: Icon(Icons.refresh, color: context.appColors.textPrimary),
            onPressed: _reload,
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null && !_loading)
            Positioned.fill(
              child: Container(
                color: context.appColors.contentBg,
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
        ],
      ),
    );
  }
}
